import Testing
import Foundation

struct TrackTitleTests {
    @Test(arguments: [
        ("Japanese BD DTS:HD MA 5.1 @ 4154 Kbps", "jpn"),
        ("DTS-HD Master Audio / 5.1 / 48 kHz / 3434 kbps / 24-bit", "eng"),
        ("DTS-HD Master Audio / English / 2956 kbps / 4.0 / 48 kHz / 2956 kbps / 24-bit (DTS Core: 4.0 / 48 kHz / 1509 kbps / 24-bit)", "eng"),
        ("Dolby Digital Plus / 5.1 / 48 kHz / 640 kbps", "eng"),
        ("English [Dolby Digital Plus with Dolby Atmos 5.1]", "eng"),
        ("English DDP 5.1", "eng"),
        ("Surround AC3 5.1", "eng"),
        ("E-AC-3 5.1", "eng"),
        ("E-AC3 DD+5.1 1024kbs", "eng"),
        ("eng eac3 5.1 512k", "eng"),
        ("jap eac3 6ch 512k", "jpn"),
        ("Dolby Atmos 5.1 / Compatibility", "eng"),
        ("German core: DTS, 5.1 channels, 768kbps", "ger"),
        ("Main Audio", "eng"),
        ("Surround Sound", "eng"),
        ("English", "eng"),
        ("ENG", "eng"),
        ("Deutsch", "ger"),
        ("Français AC3 2.0", "fre"),
        ("Inglês DTS", "eng"),
        ("英语", "eng"),
        ("Multiple languages", "mul"),
        ("GalaxyRG - Code.8.2019.1080p.WEBRip.1400MB.DD5.1.x264-GalaxyRG", "eng"),
    ])
    func hidesRedundantTitles(_ track: (title: String, language: String)) {
        #expect(cleanTrackTitle(track.title, language: track.language) == nil)
    }

    @Test(arguments: [
        ("Commentary by Roger Ebert", "eng", "Commentary by Roger Ebert"),
        (
            "Commentary with director Wes Anderson, filmmaker Roman Coppola, critic Kent Jones, and actor Jeff Goldblum / Dolby Digital Audio / 2.0 / 48 kHz / 192 kbps",
            "eng",
            "Commentary with director Wes Anderson, filmmaker Roman Coppola, critic Kent Jones, and actor Jeff Goldblum"
        ),
        ("Stereo commentary by director Robert Wise", "eng", "Commentary by director Robert Wise"),
        ("English commentary", "eng", "Commentary"),
        ("Commentary 2", "eng", "Commentary 2"),
        ("National.Lampoons.Christmas.Vacation.1989.HEVC.1080p.BluRay.DTS2.0.x265-LEGi0N  commentary audio", "eng", "Commentary"),
        ("English (VO) Dolby Digital Plus 5.1 with Dolby Atmos @ 768 Kbps", "eng", "VO"),
        ("VFF AC3 2.0 @192kbps", "fre", "VFF"),
        ("French (France) AD", "fre", "France, AD"),
        ("Dolby Digital Plus 5.1 (Brazilian) @ 640 kb/s", "por", "Brazilian"),
        ("Portuguese (Brazil)", "por", "Brazil"),
        ("Latin American Spanish", "spa", "Latin American"),
        ("Mandarin Dolby TrueHD Audio 5.1 @ 1911 kbps", "chi", "Mandarin"),
        ("English narration by Roy Scheider", "eng", "Narration by Roy Scheider"),
        ("Audio Description", "eng", "Audio Description"),
        ("Ger AC3 Dubbed 224 kbps", "ger", "Dubbed"),
        ("Original", "eng", "Original"),
    ])
    func keepsMeaningfulParts(_ track: (title: String, language: String, expected: String)) {
        #expect(cleanTrackTitle(track.title, language: track.language) == track.expected)
    }
}
