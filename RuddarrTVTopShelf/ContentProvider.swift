import TVServices

// Reads the snapshot RuddarrTV writes into the app group, it never talks to instances itself.
final class ContentProvider: TVTopShelfContentProvider {
    // the async variant can't return the non-Sendable content under strict concurrency
    override func loadTopShelfContent(completionHandler: @escaping ((any TVTopShelfContent)?) -> Void) {
        completionHandler(content())
    }

    private func content() -> (any TVTopShelfContent)? {
        guard let snapshot = TopShelfSnapshot.load(), !snapshot.isEmpty else {
            return nil // falls back to the static Top Shelf image
        }

        let sections = snapshot.sections.filter { !$0.items.isEmpty }.map { section in
            let collection = TVTopShelfItemCollection(items: section.items.map(item))
            collection.title = section.title

            return collection
        }

        return TVTopShelfSectionedContent(sections: sections)
    }

    private func item(_ item: TopShelfSnapshot.Item) -> TVTopShelfSectionedItem {
        let shelfItem = TVTopShelfSectionedItem(identifier: item.id)
        shelfItem.title = item.title
        shelfItem.imageShape = .poster
        shelfItem.setImageURL(item.poster, for: [.screenScale1x, .screenScale2x])
        shelfItem.displayAction = TVTopShelfAction(url: item.url)

        return shelfItem
    }
}
