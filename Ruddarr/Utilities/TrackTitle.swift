import Foundation

func cleanTrackTitle(_ title: String, language code: String) -> String? {
    var redundant = trackLanguageWords(code)

    let segments = title
        .split(separator: /\s+[\/\-–—|~]\s+|[\[\]()]|\s{2,}/)
        .map { $0.trimmingCharacters(in: .whitespaces) }

    for segment in segments where isReleaseName(segment) {
        if let group = segment.split(separator: "-").last {
            redundant.insert(group.lowercased())
        }
    }

    let kept: [String] = segments.compactMap { segment in
        if segment.isEmpty || isReleaseName(segment) {
            return nil
        }

        let words = trackTitleWords(segment)
        let isTechnical = { (word: String) in isTechnicalWord(word, redundant) }

        if words.allSatisfy({ isTechnical($0.text) || trackFillerWords.contains($0.text) }) {
            return nil
        }

        guard let first = words.firstIndex(where: { !isTechnical($0.text) }),
              let last = words.lastIndex(where: { !isTechnical($0.text) && !trackFillerWords.contains($0.text) })
        else {
            return nil
        }

        return String(segment[words[first].range.lowerBound..<words[last].range.upperBound])
    }

    guard !kept.isEmpty else {
        return nil
    }

    let cleaned = kept.joined(separator: ", ")

    return cleaned.prefix(1).uppercased() + cleaned.dropFirst()
}

private let trackTechnicalWords: Set<String> = [
    "dts", "hd", "ma", "hdma", "hra", "master", "es", "x", "dtsx", "core", "truehd", "true", "atmos",
    "dolby", "digital", "plus", "dd", "ddp", "ac", "ac3", "ac-3", "eac3", "e", "aac", "flac", "pcm", "lpcm",
    "dual", "opus", "mp3", "mp2", "vorbis", "ex", "tvbr", "q109",
    "stereo", "mono", "surround", "ch", "channel", "channels",
    "kbps", "kb", "s", "kbs", "kpbs", "mbps", "khz", "bit", "bits", "k",
    "bd", "bluray", "blu", "ray", "dvd", "pal", "ntsc", "web", "amzn", "nf", "remux", "hdtv", "uhd",
]

private let trackFillerWords: Set<String> = [
    "from", "with", "and", "audio", "sound", "track", "main", "movie", "compatibility",
]

private let trackCodecPrefixes: Set<String> = ["ac", "dd", "ddp", "dts", "aac", "eac", "truehd"]

private let trackUnits: Set<String> = ["k", "kb", "kbs", "kbps", "kpbs", "ch", "bit", "khz", "mb"]

private let trackNameLocales: [Locale] = [
    "en", "de", "fr", "es", "it", "pt", "nl", "sv", "pl", "ru", "zh-Hans", "zh-Hant", "ja", "ko",
].map { Locale(identifier: $0) }

private struct TrackTitleWord {
    let text: String
    let range: Range<String.Index>
}

private func trackTitleWords(_ string: String) -> [TrackTitleWord] {
    var words: [TrackTitleWord] = []
    var index = string.startIndex

    func advance(while predicate: (Character) -> Bool) {
        while index < string.endIndex, predicate(string[index]) {
            index = string.index(after: index)
        }
    }

    while index < string.endIndex {
        let start = index
        advance { $0.isLetter || $0.isNumber }

        guard start < index else {
            index = string.index(after: index)
            continue
        }

        if index < string.endIndex, string[index] == "." || string[index] == "-" {
            let next = string.index(after: index)

            if next < string.endIndex, string[next].isNumber {
                index = next
                advance { $0.isNumber }
            }
        }

        words.append(TrackTitleWord(text: string[start..<index].lowercased(), range: start..<index))
    }

    return words
}

private func trackLanguageWords(_ code: String) -> Set<String> {
    var names: [String] = [code]

    for locale in trackNameLocales + [Locale(identifier: code), .current] {
        if let name = locale.localizedString(forLanguageCode: code) {
            names.append(name)
        }
    }

    if let english = trackNameLocales[0].localizedString(forLanguageCode: code) {
        names.append(String(english.prefix(3)))
    }

    return Set(names.flatMap { trackTitleWords($0).map(\.text) })
}

private func isTechnicalWord(_ word: String, _ redundant: Set<String>) -> Bool {
    if trackTechnicalWords.contains(word) || redundant.contains(word) {
        return true
    }

    let prefix = word.prefix { $0.isLetter }
    let number = word.dropFirst(prefix.count).prefix { $0.isNumber || $0 == "." }
    let unit = word.dropFirst(prefix.count + number.count)

    guard number.first?.isNumber == true else {
        return false
    }

    if !prefix.isEmpty {
        return unit.isEmpty && trackCodecPrefixes.contains(String(prefix))
    }

    return unit.isEmpty ? number.count > 1 : trackUnits.contains(String(unit))
}

private func isReleaseName(_ segment: String) -> Bool {
    !segment.contains(" ") && segment.filter { $0 == "." }.count >= 3
}
