import SwiftUI

struct TVContentView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance

    @State private var tab: TVTab = .movies

    var body: some View {
        Group {
            if settings.configuredInstances.isEmpty {
                TVNoInstancesView()
            } else {
                TabView(selection: $tab) {
                    Tab(value: .search, role: .search) {
                        TVSearchView()
                    }

                    Tab(TabItem.movies.label, image: TabItem.movies.icon, value: .movies) {
                        TVMoviesView()
                    }

                    Tab(TabItem.series.label, image: TabItem.series.icon, value: .series) {
                        TVSeriesView()
                    }

                    Tab(TabItem.calendar.label, systemImage: TabItem.calendar.icon, value: .calendar) {
                        TVCalendarView()
                    }

                    Tab(TabItem.activity.label, systemImage: TabItem.activity.icon, value: .activity) {
                        TVActivityView()
                    }

                    Tab(TabItem.settings.label, systemImage: TabItem.settings.icon, value: .settings) {
                        TVSettingsView()
                    }
                }
            }
        }
        #if DEBUG
            .onAppear {
                if let value = TVLaunchArgument.value("tvTab"), let launchTab = TVTab(rawValue: value) {
                    tab = launchTab
                }
            }
        #endif
        .onChange(of: settings.instances, initial: true) {
            selectInstances()
            // the queue polls these in the background, for download states on posters and detail pages
            Queue.shared.instances = settings.instances
        }
        .tvDeepLinks(selection: $tab)
        .tvTopShelfSnapshot()
    }

    // Instances are configured on iPhone, iPad or Mac and arrive through iCloud,
    // so fall back to the first instance of each type when none is selected yet.
    private func selectInstances() {
        if let target = settings.radarrInstance ?? settings.radarrInstances.first {
            if radarrInstance.isVoid || radarrInstance.id != target.id {
                settings.radarrInstanceId = target.id
                radarrInstance.switchTo(target)
            }
        } else if !radarrInstance.isVoid {
            radarrInstance.switchTo(.radarrVoid)
        }

        if let target = settings.sonarrInstance ?? settings.sonarrInstances.first {
            if sonarrInstance.isVoid || sonarrInstance.id != target.id {
                settings.sonarrInstanceId = target.id
                sonarrInstance.switchTo(target)
            }
        } else if !sonarrInstance.isVoid {
            sonarrInstance.switchTo(.sonarrVoid)
        }
    }
}

enum TVTab: String, Hashable {
    case movies
    case series
    case calendar
    case activity
    case settings
    case search
}

struct TVNoInstancesView: View {
    var body: some View {
        ContentUnavailableView(
            "No Instances",
            systemImage: "icloud",
            description: Text(
                "Add a Radarr or Sonarr instance in Ruddarr on your iPhone, iPad or Mac. It will appear here through iCloud."
            )
        )
    }
}
