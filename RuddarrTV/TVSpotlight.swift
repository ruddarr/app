import Foundation

/// Core Spotlight is unavailable on tvOS, stands in for `Services/Spotlight.swift`.
actor Spotlight {
    init(_ instanceId: Instance.ID) {}

    func index<M: Media>(_ entities: [M], delay: Duration? = nil) {}

    func deleteInstanceIndex() async {}
}
