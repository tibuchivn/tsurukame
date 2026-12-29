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

import XCTest

class MaziiClientTest: XCTestCase {
  func testExactMatch() {
    let payload: [String: Any] = ["data": [
      ["word": "破壊", "han": " PHÁ HOẠI ", "short_mean": "sự phá hoại",
       "pronunciation": [["kana": "はかい"]]],
    ]]
    XCTAssertEqual(MaziiClient.parseHanViet(word: "破壊", payload: payload,
                                            expectedReading: "はかい"),
                   MaziiEntry(han: "PHÁ HOẠI", reading: "はかい", mean: "sự phá hoại"))
  }

  func testPrefersExactWordOverEarlierFuzzyHit() {
    let payload: [String: Any] = ["data": [
      ["word": "頁", "han": "HIỆT", "pronunciation": []],
      ["word": "ページ", "han": "HIỆT", "pronunciation": [["kana": "ページ"]]],
    ]]
    XCTAssertEqual(MaziiClient.parseHanViet(word: "ページ", payload: payload,
                                            expectedReading: nil),
                   MaziiEntry(han: "HIỆT", reading: "ページ", mean: ""))
  }

  func testNoHanOrNoData() {
    XCTAssertNil(MaziiClient.parseHanViet(word: "破壊",
                                          payload: ["data": [["word": "破壊", "han": ""]]],
                                          expectedReading: nil))
    XCTAssertNil(MaziiClient.parseHanViet(word: "破壊", payload: ["data": []],
                                          expectedReading: nil))
    XCTAssertNil(MaziiClient.parseHanViet(word: "破壊", payload: [:], expectedReading: nil))
    XCTAssertNil(MaziiClient.parseHanViet(word: "破壊", payload: nil, expectedReading: nil))
  }

  func testRejectsFuzzyHitForAnotherWord() {
    let payload: [String: Any] = ["data": [
      ["word": "万万", "han": "VẠN VẠN", "pronunciation": [["kana": "ばんばん"]]],
      ["word": "万", "han": "VẠN", "pronunciation": [["kana": "まん"]]],
    ]]
    XCTAssertNil(MaziiClient.parseHanViet(word: "二万", payload: payload, expectedReading: nil))
    XCTAssertNil(MaziiClient.parseHanViet(word: "二万", payload: payload,
                                          expectedReading: "にまん"))
  }

  func testAcceptsStemOfSuruVerb() {
    let payload: [String: Any] = ["data": [
      ["word": "算定", "han": "TOÁN ĐỊNH", "pronunciation": [["kana": "さんてい"]]],
    ]]
    XCTAssertEqual(MaziiClient.parseHanViet(word: "算定する", payload: payload,
                                            expectedReading: "さんていする"),
                   MaziiEntry(han: "TOÁN ĐỊNH", reading: "さんてい", mean: ""))
    XCTAssertNil(MaziiClient.parseHanViet(word: "算定する", payload: payload,
                                          expectedReading: nil))
    XCTAssertNil(MaziiClient.parseHanViet(word: "算定する", payload: payload,
                                          expectedReading: "けいさん"))
  }

  func testAcceptsKanjiFormWithSameReading() {
    let payload: [String: Any] = ["data": [
      ["word": "朝ご飯", "han": "TRIÊU PHẠN", "pronunciation": [["kana": "あさごはん"]]],
    ]]
    XCTAssertEqual(MaziiClient.parseHanViet(word: "朝ごはん", payload: payload,
                                            expectedReading: "あさごはん"),
                   MaziiEntry(han: "TRIÊU PHẠN", reading: "あさごはん", mean: ""))
    XCTAssertNil(MaziiClient.parseHanViet(word: "朝ごはん", payload: payload,
                                          expectedReading: "ちょうはん"))
  }

  func testKanaOnlyWordsAreNotAsked() {
    XCTAssertFalse(MaziiClient.hasKanji("ページ"))
    XCTAssertFalse(MaziiClient.hasKanji("する"))
    XCTAssertTrue(MaziiClient.hasKanji("破壊"))
    XCTAssertTrue(MaziiClient.hasKanji("算定する"))
  }

  func testRequest() throws {
    let request = MaziiClient.request(word: "破壊")
    XCTAssertEqual(request.url, MaziiClient.searchURL)
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Origin"), "https://mazii.net")
    let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
    XCTAssertEqual(body["dict"] as? String, "javi")
    XCTAssertEqual(body["query"] as? String, "破壊")
  }

  func testImportKeepsCatalogueWordsAndVotesKanji() {
    let tsv = [
      "破壊\tはかい\tPHÁ HOẠI\tsự phá hoại",
      "破産\tはさん\tPHÁ SẢN\tphá sản",
      "崩壊\tほうかい\tBĂNG HOẠI",
      "壊血病\tかいけつびょう\tHOẠI HUYẾT BỆNH\tbệnh scorbut",
      // Disagrees with the majority, and its syllables don't line up with its kanji.
      "壊す\tこわす\tKHOẢI\t",
      "大破壊\tだいはかい\tĐẠI PHÁ\t",
      "ページ\tぺーじ\tHIỆT\ttrang",
      "",
      "malformed",
    ].joined(separator: "\n")
    let (words, kanji) = MaziiClient.importDictionary(tsv.data(using: .utf8)!,
                                                      catalogue: ["破壊", "崩壊", "破", "ページ"])

    XCTAssertEqual(words, [
      "破壊": MaziiEntry(han: "PHÁ HOẠI", reading: "はかい", mean: "sự phá hoại"),
      "崩壊": MaziiEntry(han: "BĂNG HOẠI", reading: "ほうかい", mean: ""),
      "ページ": MaziiEntry(han: "HIỆT", reading: "ぺーじ", mean: "trang"),
    ])
    XCTAssertEqual(kanji["破"], "PHÁ")
    XCTAssertEqual(kanji["壊"], "HOẠI")
    XCTAssertEqual(kanji["病"], "BỆNH")
    XCTAssertNil(kanji["大"])
  }

  func testImportTieGoesToFirstSyllable() {
    let tsv = "行列\tぎょうれつ\tHÀNH LIỆT\n銀行\tぎんこう\tNGÂN HÀNG\n"
    let (_, kanji) = MaziiClient.importDictionary(tsv.data(using: .utf8)!, catalogue: [])
    XCTAssertEqual(kanji["行"], "HÀNH")
  }

  func testKanjiBreakdown() {
    func breakdown(_ word: String, _ han: String?, _ table: [String: String]) -> [String] {
      MaziiClient.kanjiBreakdown(word: word, han: han, kanjiTable: table)
        .map { "\($0.kanji) - \($0.han)" }
    }
    // Syllable split when there is no table.
    XCTAssertEqual(breakdown("破壊", "PHÁ HOẠI", [:]), ["破 - PHÁ", "壊 - HOẠI"])
    // The voted table wins over the word's own syllables.
    XCTAssertEqual(breakdown("破壊", "PHÁ HOẠI", ["壊": "HOẠI", "破": "PHA"]),
                   ["破 - PHA", "壊 - HOẠI"])
    // Syllables that don't line up with the kanji are not split.
    XCTAssertEqual(breakdown("壊す", "KHOẢI HAI", [:]), [])
    XCTAssertEqual(breakdown("壊す", "HOẠI", [:]), ["壊 - HOẠI"])
    XCTAssertEqual(breakdown("一人一人", "NHẤT NHÂN NHẤT NHÂN", [:]), ["一 - NHẤT", "人 - NHÂN"])
    XCTAssertEqual(breakdown("ページ", "HIỆT", ["頁": "HIỆT"]), [])
  }
}
