import SwiftUI

struct TVContentView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(RadarrInstance.self) private var radarrInstance
    @Environment(SonarrInstance.self) private var sonarrInstance
    @Environment(\.scenePhase) private var scenePhase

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

                    Tab(value: .series) {
                        TVSeriesView()
                    } label: {
                        // the shared symbol renders hierarchically, which tvOS doesn't invert on the selected tab
                        Label {
                            Text(TabItem.series.label)
                        } icon: {
                            Image(TabItem.series.icon)
                                .symbolRenderingMode(.monochrome)
                        }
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
                .onAppear {
                    // without Radarr, don't open on an empty movies tab
                    if tab == .movies, settings.radarrInstances.isEmpty { tab = .series }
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
        }
        // not on the `App` like iOS: its phase starts in the background on tvOS, a launch would count as a return
        .onChange(of: scenePhase, initial: true, Lifecycle.shared.phaseChanged)
        .onBecomeActive(perform: refreshLibraries)
        .tvDeepLinks(selection: $tab)
        .tvTopShelfSnapshot()
    }

    // The app can stay suspended for days. Every tab, detail page and the Top Shelf read these
    // libraries, so they're refreshed here once rather than by each of them.
    private func refreshLibraries() async {
        async let movies = radarrInstance.isVoid ? true : radarrInstance.movies.fetch()
        async let series = sonarrInstance.isVoid ? true : sonarrInstance.series.fetch()

        _ = await (movies, series)
    }

    // Instances are configured on iPhone, iPad or Mac and arrive through iCloud,
    // so fall back to the first instance of each type when none is selected yet,
    // and reload when the URL, API key or headers of the selected one changed.
    private func selectInstances() {
        if let target = settings.radarrInstance ?? settings.radarrInstances.first {
            if radarrInstance.movies.instance.configuration != target.configuration {
                settings.radarrInstanceId = target.id
                radarrInstance.switchTo(target)
            }
        } else if !radarrInstance.isVoid {
            radarrInstance.switchTo(.radarrVoid)
        }

        if let target = settings.sonarrInstance ?? settings.sonarrInstances.first {
            if sonarrInstance.series.instance.configuration != target.configuration {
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
            "No Instance",
            systemImage: "icloud",
            description: Text(
                "Add a Radarr or Sonarr instance in Ruddarr on your iPhone, iPad or Mac. It will appear here through iCloud."
            )
        )
    }
}
