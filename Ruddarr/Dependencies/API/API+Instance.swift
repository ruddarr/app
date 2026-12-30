import Foundation

/// Endpoints both Radarr and Sonarr serve identically, callable with any `Instance`.
///
/// `command` and `downloadRelease` share a route across both apps and discriminate
/// on their payload (see `InstanceCommand.payload` and `DownloadReleaseCommand`).
struct InstanceAPI: Sendable {
    var command: @Sendable (InstanceCommand, Instance) async throws -> API.Empty
    var downloadRelease: @Sendable (DownloadReleaseCommand, Instance) async throws -> API.Empty

    var status: @Sendable (Instance) async throws -> InstanceStatus
    var rootFolders: @Sendable (Instance) async throws -> [InstanceRootFolder]
    var qualityProfiles: @Sendable (Instance) async throws -> [InstanceQualityProfile]
    var diskSpace: @Sendable (Instance) async throws -> [InstanceDiskSpace]
    var tags: @Sendable (Instance) async throws -> [Tag]
    var customFilters: @Sendable (Instance) async throws -> [CustomFilter]

    var queue: @Sendable (Instance) async throws -> QueueItems
    var deleteQueueTask: @Sendable (QueueItem.ID, Bool, Bool, Bool, Instance) async throws -> API.Empty

    var importableFiles: @Sendable (String, Instance) async throws -> [ImportableFile]

    var history: @Sendable (Int?, Int, Int, Instance) async throws -> MediaHistory

    var notifications: @Sendable (Instance) async throws -> [InstanceNotification]
    var createNotification: @Sendable (InstanceNotification, Instance) async throws -> InstanceNotification
    var updateNotification: @Sendable (InstanceNotification, Instance) async throws -> InstanceNotification
    var deleteNotification: @Sendable (InstanceNotification, Instance) async throws -> API.Empty
}

extension InstanceAPI {
    static var live: Self {
        .init(command: { command, instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/command")

            return try await API.request(method: .post, url: url, body: command.payload, instance: instance)
        }, downloadRelease: { payload, instance in
            try await instance.withAPIVersion { version in
                let url = try await instance.baseURL()
                    .appending(path: "/api/\(version)/release")

                return try await API.request(method: .post, url: url, body: payload, instance: instance, timeout: .sluggish)
            }
        }, status: { instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/system/status")

            return try await API.request(url: url, instance: instance)
        }, rootFolders: { instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/rootfolder")

            return try await API.request(url: url, instance: instance, timeout: .slow)
        }, qualityProfiles: { instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/qualityprofile")
            return try await API.request(url: url, instance: instance)
        }, diskSpace: { instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/diskspace")

            return try await API.request(url: url, instance: instance)
        }, tags: { instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/tag")

            return try await API.request(url: url, instance: instance)
        }, customFilters: { instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/customfilter")

            let filters: [LossyDecoded<CustomFilter>] = try await API.request(url: url, instance: instance)
            return filters.compactMap(\.wrappedValue)
                .sorted { $0.sortLabel.localizedStandardCompare($1.sortLabel) == .orderedAscending }
        }, queue: { instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/queue")
                .appending(queryItems: [
                    .init(name: "includeMovie", value: "true"),
                    .init(name: "includeSeries", value: "true"),
                    .init(name: "includeEpisode", value: "true"),
                    .init(name: "pageSize", value: "250"),
                ])

            var items: QueueItems = try await API.request(url: url, instance: instance)
            items.records.stamp(instance.id)
            return items
        }, deleteQueueTask: { task, remove, block, search, instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/queue")
                .appending(path: String(task))
                .appending(queryItems: [
                    .init(name: "removeFromClient", value: remove ? "true" : "false"),
                    .init(name: "blocklist", value: block ? "true" : "false"),
                    .init(name: "skipRedownload", value: search ? "false" : "true"),
                ])

            return try await API.request(method: .delete, url: url, instance: instance)
        }, importableFiles: { downloadId, instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/manualimport")
                .appending(queryItems: [
                    .init(name: "downloadId", value: downloadId),
                    .init(name: "filterExistingFiles", value: "false"),
                ])

            return try await API.request(url: url, instance: instance, timeout: .sluggish)
        }, history: { type, page, limit, instance in
            var url = try await instance.baseURL()
                .appending(path: "/api/v3/history")
                .appending(queryItems: [
                    .init(name: "page", value: String(page)),
                    .init(name: "pageSize", value: String(limit)),
                ])

            if let type {
                url = url.appending(queryItems: [.init(name: "eventType", value: String(type))])
            }

            var history: MediaHistory = try await API.request(url: url, instance: instance)
            history.records.stamp(instance.id)
            return history
        }, notifications: { instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/notification")

            return try await API.request(url: url, instance: instance)
        }, createNotification: { model, instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/notification")

            return try await API.request(method: .post, url: url, body: model, instance: instance)
        }, updateNotification: { model, instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/notification")
                .appending(path: String(model.id ?? 0))

            return try await API.request(method: .put, url: url, body: model, instance: instance)
        }, deleteNotification: { model, instance in
            let url = try await instance.baseURL()
                .appending(path: "/api/v3/notification")
                .appending(path: String(model.id ?? 0))

            return try await API.request(method: .delete, url: url, instance: instance)
        })
    }
}

extension Instance {
    /// Calls `request` with `v5` on Sonarr v5 and later, otherwise with `v3`.
    /// Runs `request` again with `v3` on the empty 404 a Sonarr without v5 returns, in case the stored version is stale.
    func withAPIVersion<Response>(_ request: (_ version: String) async throws -> Response) async throws -> Response {
        if type == .sonarr, let major = version?.split(separator: ".").first.flatMap({ Int($0) }), major >= 5 {
            do {
                return try await request("v5")
            } catch API.Error.badStatusCode(code: 404) {
                return try await request("v3")
            }
        }

        return try await request("v3")
    }
}
