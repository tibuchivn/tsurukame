// Copyright David Sansome
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import Foundation

/// The Hán Việt (Sino-Vietnamese reading) of a Japanese word, from Mazii's Japanese-Vietnamese
/// dictionary.
struct MaziiEntry: Codable, Equatable {
  let han: String
  let reading: String
  /// Vietnamese senses ("sự phá hoại; sự phá hủy"), empty when unknown.
  let mean: String
}

enum MaziiLookup: Equatable {
  case found(MaziiEntry)
  case notFound
  /// The dictionary is still loading or Mazii is being asked; the completion runs when done.
  case pending
}

/// Hán Việt for the subject details pages. A word is looked up in the bundled dictionary
/// (scripts/build-hanviet.mjs) first, then in earlier answers from Mazii's API, and only then on
/// the API itself (the JSON endpoint mazii.net's own web app calls). Mazii answers are cached:
/// hits forever, misses for 30 days, failed requests not at all.
///
/// Used from the main thread only; disk and network work happens in the background.
final class MaziiClient {
  static let shared = MaziiClient()

  static let searchURL = URL(string: "https://mazii.net/api/search")!
  static let timeout: TimeInterval = 4
  static let missTTL: TimeInterval = 30 * 24 * 60 * 60

  /// A Mazii API answer; a nil entry records that Mazii has no Hán Việt for the word.
  private struct Answer: Codable {
    let entry: MaziiEntry?
    let fetchedAt: Date
  }

  /// The catalogue's slice of the bundled dictionary. The 175k-word file is only read again when
  /// it or the catalogue changes.
  private struct ImportedDictionary: Codable {
    let source: String
    let catalogueSize: Int
    let words: [String: MaziiEntry]
    let kanji: [String: String]
  }

  private let ioQueue = DispatchQueue(label: "MaziiClient", qos: .utility)
  private let importURL: URL
  private let answersURL: URL

  private var loaded = false
  private var loadWaiters: [() -> Void]?
  private var words = [String: MaziiEntry]()
  private var kanji = [String: String]()
  private var answers = [String: Answer]()
  /// Words whose request failed in this session. Never persisted, so being offline once does not
  /// hide a word for good, but not asked again until the next launch either.
  private var failed = Set<String>()
  private var inFlight = [String: [() -> Void]]()

  private init() {
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    importURL = caches.appendingPathComponent("hanviet-import.json")
    answersURL = caches.appendingPathComponent("mazii-answers.json")
  }

  /// Hán Việt of `word`; `isKanjiSubject` puts the per-kanji table first. `reading` is checked
  /// against Mazii's fuzzy answers. On `.pending`, `completion` runs on the main thread once the
  /// answer is known, and calling again then answers without waiting.
  func lookup(word: String, reading: String, isKanjiSubject: Bool, online: Bool,
              catalogue: @escaping () -> [String],
              completion: @escaping () -> Void) -> MaziiLookup {
    if !loaded {
      load(catalogue: catalogue, completion: completion)
      return .pending
    }
    let fromKanjiTable = kanji[word].map { MaziiEntry(han: $0, reading: "", mean: "") }
    if isKanjiSubject, let entry = fromKanjiTable {
      return .found(entry)
    }
    if let entry = words[word] ?? fromKanjiTable {
      return .found(entry)
    }
    if let answer = answers[word] {
      if let entry = answer.entry {
        return .found(entry)
      }
      if Date().timeIntervalSince(answer.fetchedAt) < MaziiClient.missTTL {
        return .notFound
      }
    }
    if !online || !MaziiClient.hasKanji(word) || failed.contains(word) {
      return .notFound
    }
    if inFlight[word] != nil {
      inFlight[word]!.append(completion)
      return .pending
    }
    inFlight[word] = [completion]
    fetch(word: word, reading: reading)
    return .pending
  }

  /// Each kanji of `word` with its Hán Việt. Only valid once `lookup` has stopped returning
  /// `.pending`.
  func kanjiBreakdown(word: String, han: String?) -> [(kanji: String, han: String)] {
    MaziiClient.kanjiBreakdown(word: word, han: han, kanjiTable: kanji)
  }

  private func load(catalogue: @escaping () -> [String], completion: @escaping () -> Void) {
    if loadWaiters != nil {
      loadWaiters!.append(completion)
      return
    }
    loadWaiters = [completion]
    let dictionaryURL = Bundle.main.url(forResource: "hanviet.tsv", withExtension: "deflate")
    let importURL = self.importURL, answersURL = self.answersURL
    ioQueue.async {
      let dictionary = MaziiClient.loadDictionary(dictionaryURL, catalogue: catalogue,
                                                  importURL: importURL)
      let answers = (try? Data(contentsOf: answersURL))
        .flatMap { try? JSONDecoder().decode([String: Answer].self, from: $0) } ?? [:]
      DispatchQueue.main.async {
        self.words = dictionary?.words ?? [:]
        self.kanji = dictionary?.kanji ?? [:]
        self.answers = answers
        self.loaded = true
        let waiters = self.loadWaiters ?? []
        self.loadWaiters = nil
        waiters.forEach { $0() }
      }
    }
  }

  /// Runs on ioQueue. Nil when the app was built without the dictionary, or before the
  /// catalogue has been downloaded.
  private static func loadDictionary(_ url: URL?, catalogue: () -> [String],
                                     importURL: URL) -> ImportedDictionary? {
    guard let url = url,
          let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
      return nil
    }
    let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
    let source = "\(attributes[.size] ?? 0):\(Int(modified))"
    let wanted = Set(catalogue())
    if wanted.isEmpty {
      return nil
    }
    if let data = try? Data(contentsOf: importURL),
       let saved = try? JSONDecoder().decode(ImportedDictionary.self, from: data),
       saved.source == source, saved.catalogueSize == wanted.count {
      return saved
    }
    guard let compressed = try? Data(contentsOf: url),
          let tsv = try? (compressed as NSData).decompressed(using: .zlib) as Data else {
      return nil
    }
    let (words, kanji) = importDictionary(tsv, catalogue: wanted)
    let imported = ImportedDictionary(source: source, catalogueSize: wanted.count, words: words,
                                      kanji: kanji)
    if let data = try? JSONEncoder().encode(imported) {
      try? data.write(to: importURL, options: .atomic)
    }
    return imported
  }

  private func fetch(word: String, reading: String) {
    URLSession.shared.dataTask(with: MaziiClient.request(word: word)) { data, response, error in
      var answer: Answer?
      if error == nil, let status = (response as? HTTPURLResponse)?.statusCode,
         (200 ..< 300).contains(status), let data = data,
         let payload = try? JSONSerialization.jsonObject(with: data) {
        answer = Answer(entry: MaziiClient.parseHanViet(word: word, payload: payload,
                                                        expectedReading: reading),
                        fetchedAt: Date())
      }
      DispatchQueue.main.async {
        if let answer = answer {
          self.answers[word] = answer
          self.saveAnswers()
        } else {
          self.failed.insert(word)
        }
        let waiters = self.inFlight.removeValue(forKey: word) ?? []
        waiters.forEach { $0() }
      }
    }.resume()
  }

  private func saveAnswers() {
    guard let data = try? JSONEncoder().encode(answers) else {
      return
    }
    let url = answersURL
    ioQueue.async {
      try? data.write(to: url, options: .atomic)
    }
  }

  // MARK: - Pure functions

  static func request(word: String) -> URLRequest {
    var request = URLRequest(url: searchURL, timeoutInterval: timeout)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("https://mazii.net", forHTTPHeaderField: "Origin")
    request.setValue("https://mazii.net/", forHTTPHeaderField: "Referer")
    let body: [String: Any] = ["dict": "javi", "type": "word", "query": word, "page": 1,
                               "limit": 5]
    request.httpBody = try? JSONSerialization.data(withJSONObject: body)
    return request
  }

  private static func isKanji(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x3400 ... 0x4DBF, 0x4E00 ... 0x9FFF, 0xF900 ... 0xFAFF: return true
    default: return false
    }
  }

  /// Hán Việt is the Sino-Vietnamese reading of kanji, so a kana-only word (ページ) has none and
  /// Mazii's fuzzy search would only return some unrelated kanji entry for it.
  static func hasKanji(_ word: String) -> Bool {
    word.unicodeScalars.contains(where: isKanji)
  }

  /// Pulls the Hán Việt out of a search response, which looks like
  /// `{ found, data: [{ word, han, short_mean, pronunciation: [{ kana }] }] }`.
  ///
  /// Mazii's search is fuzzy (asking for 二万 returns 万万, VẠN VẠN), so an entry is only trusted
  /// when it really is the word:
  ///   1. the entry's word equals the query;
  ///   2. the entry's kana equals the expected reading, which is how a word written with kana
  ///      (朝ごはん) matches Mazii's kanji form (朝ご飯, あさごはん);
  ///   3. the entry is the kanji part of a する-verb (算定する -> 算定, さんてい): a prefix of the
  ///      query followed by kana, whose own kana starts the expected reading.
  /// Anything else means "no Hán Việt" rather than a wrong one.
  static func parseHanViet(word: String, payload: Any?, expectedReading: String?) -> MaziiEntry? {
    guard let data = (payload as? [String: Any])?["data"] as? [Any] else {
      return nil
    }
    let entries = data.compactMap { $0 as? [String: Any] }.filter {
      !(($0["han"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    func kana(_ entry: [String: Any]) -> String {
      ((entry["pronunciation"] as? [Any])?.first as? [String: Any])?["kana"] as? String ?? ""
    }
    let reading = expectedReading ?? ""
    let exact = entries.first { $0["word"] as? String == word }
    let sameReading = reading.isEmpty ? nil : entries.first { kana($0) == reading }
    let verbStem = reading.isEmpty ? nil : entries.first { entry in
      guard let stem = entry["word"] as? String, !stem.isEmpty, word.hasPrefix(stem) else {
        return false
      }
      let rest = word.dropFirst(stem.count).unicodeScalars
      let stemKana = kana(entry)
      return !rest.isEmpty && rest.allSatisfy { (0x3040 ... 0x30FF).contains($0.value) } &&
        !stemKana.isEmpty && reading.hasPrefix(stemKana)
    }
    guard let chosen = exact ?? sameReading ?? verbStem, let han = chosen["han"] as? String else {
      return nil
    }
    let mean = (chosen["short_mean"] as? String) ?? ""
    return MaziiEntry(han: han.trimmingCharacters(in: .whitespacesAndNewlines),
                      reading: kana(chosen),
                      mean: mean.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  /// Reads the bundled dictionary (`word \t reading \t han \t mean` lines). Keeps the catalogue's
  /// words, and votes each kanji's Hán Việt from every word whose syllables line up with its kanji
  /// (破壊 = PHÁ HOẠI votes 破 PHÁ, 壊 HOẠI): the dictionary has no entry of its own for some
  /// kanji (壊). Ties go to the syllable seen first.
  static func importDictionary(_ tsv: Data, catalogue: Set<String>)
    -> (words: [String: MaziiEntry], kanji: [String: String]) {
    var words = [String: MaziiEntry]()
    var votes = [String: [(syllable: String, count: Int)]]()
    let bytes = [UInt8](tsv)
    for line in bytes.split(separator: UInt8(ascii: "\n")) {
      let fields = line.split(separator: UInt8(ascii: "\t"), maxSplits: 3,
                              omittingEmptySubsequences: false)
      guard fields.count >= 3 else {
        continue
      }
      let word = String(decoding: fields[0], as: UTF8.self)
      let han = String(decoding: fields[2], as: UTF8.self)
      if catalogue.contains(word) {
        let reading = String(decoding: fields[1], as: UTF8.self)
        let mean = fields.count > 3 ? String(decoding: fields[3], as: UTF8.self) : ""
        words[word] = MaziiEntry(han: han, reading: reading, mean: mean)
      }
      let chars = word.unicodeScalars.filter(isKanji)
      let syllables = han.split(whereSeparator: \.isWhitespace)
      guard !chars.isEmpty, chars.count == syllables.count else {
        continue
      }
      for (char, syllable) in zip(chars, syllables) {
        let key = String(char), syllable = String(syllable)
        if let index = votes[key]?.firstIndex(where: { $0.syllable == syllable }) {
          votes[key]![index].count += 1
        } else {
          votes[key, default: []].append((syllable, 1))
        }
      }
    }
    let kanji = votes.mapValues { counts in
      counts.reduce(counts[0]) { best, next in next.count > best.count ? next : best }.syllable
    }
    return (words, kanji)
  }

  /// Each kanji of `word` with its Hán Việt: the voted per-kanji table first, otherwise the
  /// matching syllable of the word's own Hán Việt when its syllables line up with the kanji.
  static func kanjiBreakdown(word: String, han: String?,
                             kanjiTable: [String: String]) -> [(kanji: String, han: String)] {
    let chars = word.unicodeScalars.filter(isKanji).map { String($0) }
    let syllables = (han ?? "").split(whereSeparator: \.isWhitespace).map { String($0) }
    var seen = Set<String>()
    var result = [(kanji: String, han: String)]()
    for (index, char) in chars.enumerated() where seen.insert(char).inserted {
      if let han = kanjiTable[char] ?? (syllables.count == chars.count ? syllables[index] : nil) {
        result.append((char, han))
      }
    }
    return result
  }
}
