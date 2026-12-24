import Foundation
import Combine
import Sentry

enum QueueKey: Hashable {
    case movie(instanceId: UUID, id: Int)
    case series(instanceId: UUID, id: Int)
}

@MainActor
@Observable
class Queue {
    static let shared = Queue()

    private var pollingTask: Task<Void, Never>?

    var error: API.Error?

    var isLoading: Bool = false
    var performRefresh: Bool = false

    var instances: [Instance] = []
    var items: [Instance.ID: [QueueItem]] = [:]
    var itemsWithIssues: Int = 0

    private var revision: Int = 0
    private var localChanges: [Instance.ID: LocalChanges] = [:]

    let statuses = CurrentValueSubject<[QueueKey: QueueItemStatus], Never>([:])
    private(set) var active: [QueueItem] = []

    private init() {
        let interval: TimeInterval = isRunningIn(.preview) ? 30 : 5

        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))

                guard let self else { return }

                await self.fetchTasks()

                if self.performRefresh {
                    await self.refreshDownloadClients()
                }
            }
        }
    }

    func fetchTasks() async {
        guard !isLoading else { return }

        error = nil
        isLoading = true

        let fetchRevision = revision

        await withThrowingTaskGroup(of: (Instance.ID, QueueItems).self) { group in
            for instance in instances {
                group.addTask {
                    (instance.id, try await dependencies.api.instance.queue(instance))
                }
            }

            while let result = await group.nextResult() {
                switch result {
                case .success(let (instanceId, queue)):
                    if fetchRevision == revision {
                        if queue.totalRecords <= queue.records.count {
                            localChanges[instanceId]?.prune(queue.records)
                        }

                        items[instanceId] = localChanges[instanceId]?.apply(to: queue.records) ?? queue.records
                    }
                case .failure(is CancellationError):
                    break
                case .failure(let apiError as API.Error):
                    error = apiError
                    // leaveBreadcrumb(.error, category: "queue", message: "Fetch failed", data: ["error": apiError])
                case .failure(let otherError):
                    error = API.Error(from: otherError)
                }
            }
        }

        recomputeDerivedState()

        isLoading = false
    }

    private func recomputeDerivedState() {
        let active = items.values.flatMap { $0 }.filter { $0.trackedDownloadState != .imported }
        if active != self.active { self.active = active }

        let issues = items.flatMap { $0.value }.filter(\.hasIssue)
        let uniqueIssues = Set(issues.map(\.taskGroup)).count

        if itemsWithIssues != uniqueIssues {
            itemsWithIssues = uniqueIssues
        }

        let statuses = activeStatuses()

        if self.statuses.value != statuses {
            self.statuses.send(statuses)
        }
    }

    private func activeStatuses() -> [QueueKey: QueueItemStatus] {
        var statuses: [QueueKey: QueueItemStatus] = [:]

        for item in active {
            guard let instanceId = item.instanceId else { continue }

            var keys: [QueueKey] = []
            if let movieId = item.movieId { keys.append(.movie(instanceId: instanceId, id: movieId)) }
            if let seriesId = item.seriesId { keys.append(.series(instanceId: instanceId, id: seriesId)) }

            let status = item.queueStatus

            // Keep the highest-precedence status when a key has multiple active items
            for key in keys {
                statuses[key] = max(statuses[key] ?? status, status)
            }
        }

        return statuses
    }

    func markImporting(_ item: QueueItem) {
        guard let instanceId = item.instanceId else { return }

        localChanges[instanceId, default: LocalChanges()].markImporting(item)

        applyLocalChanges(instanceId)
    }

    func markDeleted(_ item: QueueItem) {
        guard let instanceId = item.instanceId else { return }

        revision += 1
        localChanges[instanceId, default: LocalChanges()].markDeleted(item)

        applyLocalChanges(instanceId)
    }

    private func applyLocalChanges(_ instanceId: Instance.ID) {
        if let records = items[instanceId], let changes = localChanges[instanceId] {
            items[instanceId] = changes.apply(to: records)
        }

        recomputeDerivedState()
    }

    func refreshDownloadClients() async {
        for instance in instances {
            do {
                _ = try await dependencies.api.instance.command(.refreshDownloads, instance)
            } catch is CancellationError {
                // do nothing
            } catch {
                leaveBreadcrumb(.error, category: "queue", message: "Refresh failed", data: ["error": error])
            }
        }
    }

    func queueStatus(_ movie: Movie, instanceId: Instance.ID) -> QueueItemStatus? {
        active.highestStatus { $0.movieId == movie.id && $0.instanceId == instanceId }
    }

    func queueStatus(_ series: Series, instanceId: Instance.ID) -> QueueItemStatus? {
        active.highestStatus { $0.seriesId == series.id && $0.instanceId == instanceId }
    }

    func queueStatus(_ episode: Episode, instanceId: Instance.ID) -> QueueItemStatus? {
        active.highestStatus { $0.episodeId == episode.id && $0.instanceId == instanceId }
    }

    func queueStatus(season seasonNumber: Int, of series: Series, instanceId: Instance.ID) -> QueueItemStatus? {
        active.highestStatus {
            $0.seriesId == series.id && $0.seasonNumber == seasonNumber && $0.instanceId == instanceId
        }
    }
}

private extension Queue {
    struct LocalChanges {
        private var deletedItems: Set<QueueItem.ID> = []
        private var deletedDownloads: Set<String> = []
        private var importingDownloads: Set<String> = []

        mutating func markDeleted(_ item: QueueItem) {
            deletedItems.insert(item.id)

            if let downloadId = item.downloadId {
                deletedDownloads.insert(downloadId)
            }
        }

        mutating func markImporting(_ item: QueueItem) {
            if let downloadId = item.downloadId {
                importingDownloads.insert(downloadId)
            }
        }

        mutating func prune(_ records: [QueueItem]) {
            let downloadIds = Set(records.compactMap(\.downloadId))

            deletedItems.formIntersection(records.map(\.id))
            deletedDownloads.formIntersection(downloadIds)
            importingDownloads.formIntersection(downloadIds)
        }

        func apply(to records: [QueueItem]) -> [QueueItem] {
            records.filter { !isDeleted($0) }.map { record in
                guard isImporting(record) else { return record }

                var record = record
                record.markImporting()

                return record
            }
        }

        private func isDeleted(_ item: QueueItem) -> Bool {
            if deletedItems.contains(item.id) { return true }
            guard let downloadId = item.downloadId else { return false }
            return deletedDownloads.contains(downloadId)
        }

        private func isImporting(_ item: QueueItem) -> Bool {
            guard let downloadId = item.downloadId, item.trackedDownloadState != .imported else { return false }
            return importingDownloads.contains(downloadId)
        }
    }
}

extension Sequence where Element == QueueItem {
    /// One item per download, as season packs have a task for each of their episodes.
    func groupedByTask() -> [QueueItem] {
        let groups = Dictionary(grouping: self, by: \.taskGroup)
        var seen: Set<String> = []

        return compactMap { item in
            guard seen.insert(item.taskGroup).inserted else { return nil }
            guard let count = groups[item.taskGroup]?.count, count > 1 else { return item }

            var group = item
            group.groupTasks(count)
            return group
        }
    }
}
