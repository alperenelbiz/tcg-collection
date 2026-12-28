import Testing
import Foundation
@testable import TCGCollection2

struct GameUserFileTests {
    @Test func unknownKeysSurviveARewrite() throws {
        let json = #"{"version":1,"collection":[{"productID":721334,"finish":"Foil","count":2,"condition":"Near Mint","name":"Dockside Lock-Up"}],"wanted":[{"card":"x"}],"future":{"a":1}}"#
        var file = try GameUserFile(data: Data(json.utf8))
        file.collection = CollectionRules.setting(file.collection, count: 3, for: .init(productID: 721334, finish: "Foil"), name: "")
        let object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        #expect((object["wanted"] as? [[String: String]])?.first?["card"] == "x")
        #expect((object["future"] as? [String: Int])?["a"] == 1)
        #expect(try GameUserFile(data: try file.data()).collection == [.init(productID: 721334, finish: "Foil", count: 3, condition: "Near Mint", name: "Dockside Lock-Up")])
    }

    @Test func aNewerFileIsRefused() {
        #expect(throws: GameUserFileError.newerVersion(2)) { try GameUserFile(data: Data(#"{"version":2,"collection":[]}"#.utf8)) }
    }

    @Test func badRowsAreCleanedOnRead() throws {
        let json = #"{"version":1,"collection":[{"productID":1,"finish":"Normal","count":2},{"productID":1,"finish":"Normal","count":1},{"productID":2,"finish":"Foil","count":0},{"productID":3,"finish":"Foil","count":-4}]}"#
        #expect(try GameUserFile(data: Data(json.utf8)).collection == [.init(productID: 1, finish: "Normal", count: 3, condition: "", name: "")])
    }

    @Test func anEmptyFileAndGarbage() throws {
        #expect(try GameUserFile(data: try GameUserFile().data()).collection.isEmpty)
        #expect(throws: (any Error).self) { try GameUserFile(data: Data("not json".utf8)) }
        #expect(throws: GameUserFileError.notAnObject) { try GameUserFile(data: Data("[1,2]".utf8)) }
    }

    @Test func missingKeysAndMalformedRowsAreTolerated() throws {
        #expect(try GameUserFile(data: Data("{}".utf8)).collection.isEmpty)
        let json = #"{"collection":[{"finish":"Foil","count":1},{"productID":1,"count":1},{"productID":1,"finish":"Foil"},{"productID":"1","finish":"Foil","count":1},{"productID":1,"finish":"Foil","count":true},{"productID":4,"finish":"Foil","count":1.5},"x",7,{"productID":5,"finish":"Normal","count":1}]}"#
        #expect(try GameUserFile(data: Data(json.utf8)).collection == [.init(productID: 5, finish: "Normal", count: 1, condition: "", name: "")])
    }

    @Test func mergeKeepsTheFirstRowsPositionAndFillsEmptyFields() throws {
        let json = #"{"version":1,"collection":[{"productID":1,"finish":"A","count":1},{"productID":2,"finish":"A","count":1,"condition":"NM","name":"Two"},{"productID":1,"finish":"A","count":2,"condition":"LP","name":"One"},{"productID":2,"finish":"A","count":1,"condition":"DMG","name":"Other"}]}"#
        #expect(try GameUserFile(data: Data(json.utf8)).collection == [
            .init(productID: 1, finish: "A", count: 3, condition: "LP", name: "One"),
            .init(productID: 2, finish: "A", count: 2, condition: "NM", name: "Two")])
    }

    @Test func outputIsCanonical() throws {
        var file = GameUserFile()
        file.collection = [.init(productID: 1, finish: "Foil", count: 1, condition: "", name: "A/B")]
        let data = try file.data()
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.hasSuffix("}\n"))
        #expect(text.contains("\n  \"collection\""))
        #expect(text.range(of: "\"collection\"")!.lowerBound < text.range(of: "\"version\"")!.lowerBound)
        #expect(text.contains("\"A/B\""))
        #expect(try GameUserFile(data: data) == file)
        #expect(try GameUserFile(data: data).data() == data)
    }

    @Test func versionIsWrittenAsCurrentAndMissingCountsAsOne() throws {
        let file = try GameUserFile(data: Data(#"{"collection":[]}"#.utf8))
        let object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        #expect(object["version"] as? Int == GameUserFile.currentVersion)
    }

    @Test func equalityComparesCollectionAndUnknownKeys() throws {
        let a = try GameUserFile(data: Data(#"{"future":1}"#.utf8))
        let b = try GameUserFile(data: Data(#"{"future":2}"#.utf8))
        #expect(a != b)
        #expect(a == (try GameUserFile(data: Data(#"{"future":1,"version":1}"#.utf8))))
    }

    // MARK: Fix round 1

    @Test func aBadCollectionOrVersionRefusesTheFile() {
        #expect(throws: GameUserFileError.malformedCollection) { try GameUserFile(data: Data(#"{"collection":"x"}"#.utf8)) }
        #expect(throws: GameUserFileError.malformedCollection) { try GameUserFile(data: Data(#"{"collection":{"a":1}}"#.utf8)) }
        for v in [#""2""#, "2.5", "true", "null", "0", "-1"] {
            #expect(throws: GameUserFileError.malformedVersion) { try GameUserFile(data: Data("{\"version\":\(v),\"collection\":[]}".utf8)) }
        }
        #expect(throws: GameUserFileError.newerVersion(3)) { try GameUserFile(data: Data(#"{"version":3.0}"#.utf8)) }
        #expect(throws: Never.self) { try GameUserFile(data: Data(#"{"version":1,"collection":null}"#.utf8)) }
    }

    @Test func anUnknownRowKeySurvivesACountChange() throws {
        let json = #"{"collection":[{"productID":1,"finish":"Foil","count":2,"addedAt":"2026-01-01"}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        file.collection = CollectionRules.setting(file.collection, count: 5, for: .init(productID: 1, finish: "Foil"), name: "")
        let object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        let row = (object["collection"] as! [[String: Any]])[0]
        #expect(row["addedAt"] as? String == "2026-01-01"); #expect(row["count"] as? Int == 5)
    }

    @Test func unparseableRowsAndNonObjectsSurviveAtTheEnd() throws {
        let json = #"{"collection":[{"productID":"x","finish":"Foil","count":1,"keep":true},7,{"productID":1,"finish":"Normal","count":1}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.collection.count == 1)
        file.collection = CollectionRules.setting(file.collection, count: 2, for: .init(productID: 1, finish: "Normal"), name: "")
        let rows = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["collection"] as! [Any]
        #expect(rows.count == 3)
        #expect((rows[0] as! [String: Any])["productID"] as? Int == 1)
        #expect((rows[1] as! [String: Any])["keep"] as? Bool == true)
        #expect(rows[2] as? Int == 7)
        #expect(try GameUserFile(data: try file.data()) == file)
    }

    @Test func aRemovedRowIsGoneWithItsUnknownKeys() throws {
        let json = #"{"collection":[{"productID":1,"finish":"Normal","count":1,"extra":1},{"productID":2,"finish":"Normal","count":0,"extra":2}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        file.collection = CollectionRules.setting(file.collection, count: 0, for: .init(productID: 1, finish: "Normal"), name: "")
        let rows = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["collection"] as! [Any]
        #expect(rows.isEmpty)
    }

    @Test func mergeKeepsTheFirstRowsUnknownKeys() throws {
        let json = #"{"collection":[{"productID":1,"finish":"A","count":1,"k":"first"},{"productID":1,"finish":"A","count":1,"k":"second","j":1}]}"#
        let file = try GameUserFile(data: Data(json.utf8))
        let row = ((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["collection"] as! [[String: Any]])[0]
        #expect(row["k"] as? String == "first"); #expect(row["j"] == nil); #expect(row["count"] as? Int == 2)
    }

    @Test func finishIsTrimmedAndEmptyReadsAsNormal() throws {
        let json = #"{"collection":[{"productID":1,"finish":" Foil\n","count":1},{"productID":2,"finish":"  ","count":1},{"productID":3,"finish":"foil","count":1}]}"#
        let c = try GameUserFile(data: Data(json.utf8)).collection
        #expect(c.map(\.finish) == ["Foil", "Normal", "foil"])
    }

    // MARK: Phase 2C task 2: wanted, forSale, sold

    /// The exact text a phase 2B build writes for one row (pretty-printed, sorted keys, a final newline).
    private let phase2BText = """
        {
          "collection" : [
            {
              "condition" : "Near Mint",
              "count" : 2,
              "finish" : "Foil",
              "name" : "Dockside Lock-Up",
              "productID" : 721334
            }
          ],
          "version" : 1
        }

        """

    /// Review Focus 1: a phase 2B file opens with three empty lists, and a read and a rewrite keep its bytes: no key is
    /// added for an empty list, also after a change of the collection.
    @Test func aPhase2BFileReadsWithEmptyListsAndKeepsItsBytes() throws {
        var file = try GameUserFile(data: Data(phase2BText.utf8))
        #expect(file.wanted.isEmpty && file.forSale.isEmpty && file.sold.isEmpty)
        #expect(try file.data() == Data(phase2BText.utf8))
        file.collection[0].count = 3
        let object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        #expect(Set(object.keys) == ["collection", "version"])
        #expect(Set((try JSONSerialization.jsonObject(with: try GameUserFile().data()) as! [String: Any]).keys) == ["collection", "version"])
    }

    /// The three lists are read, written and read again unchanged; a nil pin and a nil price write no key.
    @Test func theThreeListsRoundTrip() throws {
        let json = #"{"version":1,"collection":[{"productID":1,"finish":"Foil","count":3,"condition":"","name":"A"}],"wanted":[{"cardKey":"bolt","name":"Lightning Bolt","count":4},{"cardKey":"ring","name":"Sol Ring","count":1,"pinProductID":9,"pinFinish":"Foil"}],"forSale":[{"productID":1,"finish":"Foil","count":2,"name":"A"}],"sold":[{"productID":1,"finish":"Foil","count":1,"name":"A","day":"2026-11-13","price":2.5,"priceIsLow":false},{"productID":2,"finish":"Normal","count":1,"name":"B","day":"2026-11-14","priceIsLow":true}]}"#
        let file = try GameUserFile(data: Data(json.utf8))
        #expect(file.wanted == [WantedEntry(cardKey: "bolt", name: "Lightning Bolt", count: 4, pinProductID: nil, pinFinish: nil),
                                WantedEntry(cardKey: "ring", name: "Sol Ring", count: 1, pinProductID: 9, pinFinish: "Foil")])
        #expect(file.wanted[0].pin == nil); #expect(file.wanted[1].pin == PrintingKey(productID: 9, finish: "Foil"))
        #expect(file.wanted.map(\.id) == ["bolt", "ring"])
        #expect(file.forSale == [SaleEntry(productID: 1, finish: "Foil", count: 2, name: "A")])
        #expect(file.forSale[0].key == PrintingKey(productID: 1, finish: "Foil")); #expect(file.forSale[0].id == file.forSale[0].key)
        #expect(file.sold == [SoldRecord(productID: 1, finish: "Foil", count: 1, name: "A", day: "2026-11-13", price: 2.5, priceIsLow: false),
                              SoldRecord(productID: 2, finish: "Normal", count: 1, name: "B", day: "2026-11-14", price: nil, priceIsLow: true)])
        let data = try file.data()
        #expect(try GameUserFile(data: data) == file)
        #expect(try GameUserFile(data: data).data() == data)
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let wanted = object["wanted"] as! [[String: Any]], sold = object["sold"] as! [[String: Any]]
        #expect(Set(wanted[0].keys) == ["cardKey", "name", "count"])
        #expect(Set(sold[1].keys) == ["productID", "finish", "count", "name", "day", "priceIsLow"])
        #expect(sold[0]["price"] as? Double == 2.5)
    }

    /// A key this app does not know survives in an entry of each list, through a change of that entry and of another one.
    @Test func anEntrysUnknownKeySurvivesAChange() throws {
        let json = #"{"collection":[{"productID":1,"finish":"Normal","count":2},{"productID":2,"finish":"Normal","count":2}],"wanted":[{"cardKey":"a","name":"A","count":1,"note":"x"},{"cardKey":"b","name":"B","count":1}],"forSale":[{"productID":1,"finish":"Normal","count":1,"name":"A","note":"x"},{"productID":2,"finish":"Normal","count":1,"name":"B"}],"sold":[{"productID":1,"finish":"Normal","count":1,"name":"A","day":"2026-11-13","priceIsLow":false,"note":"x"}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        file.wanted[0].count = 3                                                // the entry with the key
        file.wanted[1].count = 2                                                // another entry
        file.forSale[1].count = 2
        file.sold.append(SoldRecord(productID: 2, finish: "Normal", count: 1, name: "B", day: "2026-11-14", price: 1, priceIsLow: false))
        let object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        let wanted = object["wanted"] as! [[String: Any]], forSale = object["forSale"] as! [[String: Any]]
        let sold = object["sold"] as! [[String: Any]]
        #expect(wanted[0]["note"] as? String == "x"); #expect(wanted[0]["count"] as? Int == 3); #expect(wanted[1]["note"] == nil)
        #expect(forSale[0]["note"] as? String == "x"); #expect(forSale[1]["count"] as? Int == 2)
        #expect(sold.count == 2); #expect(sold[0]["note"] as? String == "x"); #expect(sold[1]["note"] == nil)
        #expect(try GameUserFile(data: try file.data()) == file)
    }

    /// The app owns an entry's own keys: a pin taken away, or a price that is not there, leaves no key behind.
    @Test func aClearedPinLeavesNoKey() throws {
        let json = #"{"wanted":[{"cardKey":"a","name":"A","count":1,"pinProductID":3,"pinFinish":"Foil","note":"x"}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        file.wanted[0].pinProductID = nil; file.wanted[0].pinFinish = nil
        let entry = ((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["wanted"] as! [[String: Any]])[0]
        #expect(Set(entry.keys) == ["cardKey", "name", "count", "note"])
        #expect(try GameUserFile(data: try file.data()).wanted[0].pin == nil)
    }

    /// Entries that cannot be parsed survive, in their order, after the parsed ones, in each list.
    @Test func unparseableEntriesSurviveAtTheEnd() throws {
        let json = #"{"wanted":["x",{"name":"no key","count":1},{"cardKey":"a","name":"A","count":1}],"forSale":[{"productID":"1","finish":"Normal","count":1},{"productID":1,"finish":"Normal","count":1}],"sold":[7,{"productID":1,"finish":"Normal","count":1,"name":"A","day":"2026-11-13","priceIsLow":false}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.wanted.map(\.cardKey) == ["a"]); #expect(file.forSale.count == 1); #expect(file.sold.count == 1)
        file.wanted[0].count = 2
        file.forSale[0].count = 2
        file.sold.append(file.sold[0])
        let object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        let wanted = object["wanted"] as! [Any], forSale = object["forSale"] as! [Any], sold = object["sold"] as! [Any]
        #expect(wanted.count == 3)
        #expect((wanted[0] as! [String: Any])["cardKey"] as? String == "a")
        #expect(wanted[1] as? String == "x")
        #expect((wanted[2] as! [String: Any])["name"] as? String == "no key")
        #expect(forSale.count == 2)
        #expect((forSale[0] as! [String: Any])["count"] as? Int == 2); #expect((forSale[1] as! [String: Any])["productID"] as? String == "1")
        #expect(sold.count == 3); #expect(sold[2] as? Int == 7)
        #expect(try GameUserFile(data: try file.data()) == file)
    }

    /// A list of the wrong type makes the file one the app must not rewrite, as a malformed `collection` does; `null` is
    /// an empty list.
    @Test func aListOfTheWrongTypeRefusesTheFile() {
        #expect(throws: GameUserFileError.malformedList("wanted")) { try GameUserFile(data: Data(#"{"version":1,"wanted":3}"#.utf8)) }
        #expect(throws: GameUserFileError.malformedList("forSale")) { try GameUserFile(data: Data(#"{"forSale":{"a":1}}"#.utf8)) }
        #expect(throws: GameUserFileError.malformedList("sold")) { try GameUserFile(data: Data(#"{"sold":"x"}"#.utf8)) }
        #expect(throws: Never.self) { try GameUserFile(data: Data(#"{"wanted":null,"forSale":null,"sold":null}"#.utf8)) }
    }

    /// Two wanted entries of one card are summed into the first (its pin and position; an empty name is filled); two
    /// for-sale entries of one printing are summed; a for-sale finish and a pin's finish are trimmed, an empty one is
    /// `Normal`; an entry with a count under 1 is dropped.
    @Test func entriesOfOneKeyAreMergedOnRead() throws {
        let json = #"{"collection":[{"productID":1,"finish":"Foil","count":9}],"wanted":[{"cardKey":"a","name":"","count":1,"pinProductID":1,"pinFinish":" Foil "},{"cardKey":"b","name":"B","count":1},{"cardKey":"a","name":"A","count":2,"pinProductID":2,"pinFinish":"Normal"},{"cardKey":"z","name":"Z","count":0}],"forSale":[{"productID":1,"finish":" Foil ","count":1},{"productID":1,"finish":"Foil","count":2,"name":"F"},{"productID":3,"finish":"","count":1},{"productID":4,"finish":"Normal","count":0}]}"#
        let file = try GameUserFile(data: Data(json.utf8))
        #expect(file.wanted == [WantedEntry(cardKey: "a", name: "A", count: 3, pinProductID: 1, pinFinish: "Foil"),
                                WantedEntry(cardKey: "b", name: "B", count: 1, pinProductID: nil, pinFinish: nil)])
        #expect(file.forSale == [SaleEntry(productID: 1, finish: "Foil", count: 3, name: "F"),
                                 SaleEntry(productID: 3, finish: "Normal", count: 1, name: "")])
    }

    /// Review Focus 2: a file whose for-sale count is over its owned count (edited by hand, a conflict version) reads as
    /// it is; the library clamps it at the next change.
    @Test func forSaleOverTheCollectionReadsAsItIs() throws {
        let json = #"{"collection":[{"productID":1,"finish":"Normal","count":2}],"forSale":[{"productID":1,"finish":"Normal","count":5},{"productID":2,"finish":"Normal","count":1}]}"#
        let file = try GameUserFile(data: Data(json.utf8))
        #expect(file.forSale.map(\.count) == [5, 1])
    }

    /// A list key that is in the file stays there (also as `[]`); one that is not stays out while its list is empty.
    @Test func aListKeyStaysAsTheFileHasIt() throws {
        var file = try GameUserFile(data: Data(#"{"version":1,"collection":[],"wanted":[],"forSale":null}"#.utf8))
        var object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        #expect(Set(object.keys) == ["collection", "version", "wanted", "forSale"])
        #expect((object["wanted"] as? [Any])?.isEmpty == true); #expect((object["forSale"] as? [Any])?.isEmpty == true)
        file.sold = [SoldRecord(productID: 1, finish: "Normal", count: 1, name: "A", day: "2026-11-13", price: nil, priceIsLow: false)]
        object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        #expect((object["sold"] as? [Any])?.count == 1)
        file.sold = []
        object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        #expect(object["sold"] == nil)
    }

    /// A price is written as it reads (`0.07`), not with 17 digits (`0.070000000000000007`): the owner may correct the log
    /// by hand. It reads back as the same number.
    @Test func aSoldPriceIsWrittenShort() throws {
        var file = GameUserFile()
        file.sold = [0.07, 199.99, 3].map {
            SoldRecord(productID: 1, finish: "Normal", count: 1, name: "A", day: "2026-11-13", price: $0, priceIsLow: false)
        }
        let data = try file.data(), text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"price\" : 0.07,")); #expect(text.contains("\"price\" : 199.99,")); #expect(text.contains("\"price\" : 3,"))
        #expect(try GameUserFile(data: data).sold.map(\.price) == [0.07, 199.99, 3])
        #expect(try GameUserFile(data: data).data() == data)
    }

    /// Review Focus 1: the phase 2B build on the other device keeps the three lists as unknown keys while it changes a
    /// count. Its rewrite is JSONSerialization of the object it read, which turns a price 0.07 into 0.070000000000000007;
    /// JSONSerialization reads that back as an NSDecimalNumber whose `doubleValue` is not 0.07. The lists come back equal.
    @Test func aPhase2BRewriteKeepsTheThreeLists() throws {
        var file = GameUserFile()
        file.collection = [.init(productID: 1, finish: "Normal", count: 3, condition: "", name: "A")]
        file.wanted = [WantedEntry(cardKey: "a", name: "A", count: 2, pinProductID: 1, pinFinish: "Normal")]
        file.forSale = [SaleEntry(productID: 1, finish: "Normal", count: 2, name: "A")]
        file.sold = [0.07, 199.99, 12.34, 3].map {
            SoldRecord(productID: 1, finish: "Normal", count: 1, name: "A", day: "2026-11-13", price: $0, priceIsLow: false)
        }
        // What the phase 2B build's `data()` does: the object it read, its own collection, its options.
        var object = try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any]
        object["version"] = 1
        object["collection"] = [["productID": 1, "finish": "Normal", "count": 2, "condition": "", "name": "A"]]
        var rewritten = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        rewritten.append(0x0A)
        let back = try GameUserFile(data: rewritten)
        #expect(back.collection.map(\.count) == [2])
        #expect(back.wanted == file.wanted); #expect(back.forSale == file.forSale); #expect(back.sold == file.sold)
        #expect(String(decoding: try back.data(), as: UTF8.self).contains("\"price\" : 0.07,"))
    }

    /// Fix round 1: a sold record is never edited. A record with a key of its own that this build cannot read (a price as
    /// text or null, `priceIsLow` as a number or missing, `name` as a number) is kept as it is, raw, after the records
    /// read; a record with every key right is read.
    @Test func aSoldRecordWithAnUnreadableKeyIsKeptRaw() throws {
        let json = #"{"sold":[{"productID":1,"finish":"Normal","count":1,"name":"A","day":"2026-11-13","price":"12.50","priceIsLow":false},{"productID":1,"finish":"Normal","count":1,"name":"A","day":"2026-11-13","priceIsLow":1},{"productID":1,"finish":"Normal","count":1,"name":5,"day":"2026-11-13","priceIsLow":false},{"productID":1,"finish":"Normal","count":1,"name":"A","day":"2026-11-13","price":null,"priceIsLow":false},{"productID":1,"finish":"Normal","count":1,"name":"A","day":"2026-11-13"},{"productID":2,"finish":"Normal","count":1,"name":"B","day":"2026-11-13","price":2,"priceIsLow":true}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.sold == [SoldRecord(productID: 2, finish: "Normal", count: 1, name: "B", day: "2026-11-13", price: 2, priceIsLow: true)])
        file.sold.append(SoldRecord(productID: 3, finish: "Normal", count: 1, name: "C", day: "2026-11-14", price: nil, priceIsLow: false))
        let sold = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["sold"] as! [[String: Any]]
        #expect(sold.count == 7)
        #expect(sold[0]["productID"] as? Int == 2); #expect(sold[1]["productID"] as? Int == 3)
        #expect(sold[2]["price"] as? String == "12.50")
        #expect(sold[3]["priceIsLow"] as? Int == 1); #expect(sold[3]["priceIsLow"] as? Bool != false)
        #expect(sold[4]["name"] as? Int == 5)
        #expect(sold[5]["price"] is NSNull)
        #expect(Set(sold[6].keys) == ["productID", "finish", "count", "name", "day"])
        #expect(try GameUserFile(data: try file.data()) == file)
    }

    /// Fix round 1: a half pin (one of the two pin keys, or one of the wrong type) reads as no pin, and its keys stay in
    /// the file through other changes until the pin is set or cleared.
    @Test func aHalfPinIsKeptUntilThePinIsSetOrCleared() throws {
        let json = #"{"wanted":[{"cardKey":"a","name":"A","count":1,"pinProductID":3},{"cardKey":"b","name":"B","count":1,"pinProductID":"3","pinFinish":"Foil"},{"cardKey":"c","name":"C","count":1,"pinFinish":"Foil"},{"cardKey":"d","name":"D","count":1,"pinProductID":4,"pinFinish":"Foil"}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.wanted.map(\.pin) == [nil, nil, nil, PrintingKey(productID: 4, finish: "Foil")])
        #expect(file.wanted.prefix(3).allSatisfy { $0.pinProductID == nil && $0.pinFinish == nil })
        for i in file.wanted.indices { file.wanted[i].count = 2 }                // a change elsewhere on each entry
        var entries = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["wanted"] as! [[String: Any]]
        #expect(entries[0]["pinProductID"] as? Int == 3); #expect(entries[0]["pinFinish"] == nil)
        #expect(entries[1]["pinProductID"] as? String == "3"); #expect(entries[1]["pinFinish"] as? String == "Foil")
        #expect(entries[2]["pinProductID"] == nil); #expect(entries[2]["pinFinish"] as? String == "Foil")
        #expect(entries.map { $0["count"] as? Int } == [2, 2, 2, 2])
        #expect(try GameUserFile(data: try file.data()).wanted.map(\.pin) == file.wanted.map(\.pin))
        // Set on a; set then cleared on b; cleared on d (a whole pin): the half pins of a and b are gone, c keeps its own.
        file.wanted = ListRules.pinning(file.wanted, cardKey: "a", to: .init(productID: 7, finish: "Normal"))
        file.wanted = ListRules.pinning(file.wanted, cardKey: "b", to: .init(productID: 8, finish: "Foil"))
        file.wanted = ListRules.pinning(file.wanted, cardKey: "b", to: nil)
        file.wanted = ListRules.pinning(file.wanted, cardKey: "d", to: nil)
        entries = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["wanted"] as! [[String: Any]]
        #expect(entries[0]["pinProductID"] as? Int == 7); #expect(entries[0]["pinFinish"] as? String == "Normal")
        #expect(entries[1]["pinProductID"] == nil); #expect(entries[1]["pinFinish"] == nil)
        #expect(entries[2]["pinFinish"] as? String == "Foil")
        #expect(entries[3]["pinProductID"] == nil); #expect(entries[3]["pinFinish"] == nil)
    }

    /// Final fix B3: a `null` pin key is no pin key. An entry with `null` pin keys reads as unpinned and is not a half pin:
    /// the next write of the entry leaves no pin key. A half pin with one `null` key keeps its other key.
    @Test func aNullPinKeyIsNoPinKey() throws {
        let json = #"{"wanted":[{"cardKey":"a","name":"A","count":1,"pinProductID":null,"pinFinish":null},{"cardKey":"b","name":"B","count":1,"pinProductID":null,"pinFinish":"Foil"}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.wanted.map(\.pin) == [nil, nil])
        for i in file.wanted.indices { file.wanted[i].count = 2 }
        let entries = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["wanted"] as! [[String: Any]]
        #expect(Set(entries[0].keys) == ["cardKey", "name", "count"])
        #expect(entries[1]["pinFinish"] as? String == "Foil")
    }

    /// The sold log is never merged: two equal records stay two, each with its own unknown keys.
    @Test func soldRecordsAreNeverMerged() throws {
        let json = #"{"sold":[{"productID":1,"finish":"Normal","count":1,"name":"A","day":"2026-11-13","priceIsLow":false,"n":1},{"productID":1,"finish":"Normal","count":1,"name":"A","day":"2026-11-13","priceIsLow":false,"n":2}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.sold.count == 2)
        file.sold.append(file.sold[0])
        let sold = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["sold"] as! [[String: Any]]
        #expect(sold.map { $0["n"] as? Int } == [1, 2, nil])
    }

    // MARK: Phase 3A task 3: decks

    /// The exact text a phase 2C build writes with its three lists and no decks.
    private let phase2CText = """
        {
          "collection" : [
            {
              "condition" : "Near Mint",
              "count" : 2,
              "finish" : "Foil",
              "name" : "Dockside Lock-Up",
              "productID" : 721334
            }
          ],
          "forSale" : [
            {
              "count" : 1,
              "finish" : "Foil",
              "name" : "Dockside Lock-Up",
              "productID" : 721334
            }
          ],
          "sold" : [
            {
              "count" : 1,
              "day" : "2026-11-13",
              "finish" : "Foil",
              "name" : "Dockside Lock-Up",
              "price" : 0.07,
              "priceIsLow" : false,
              "productID" : 721334
            }
          ],
          "version" : 1,
          "wanted" : [
            {
              "cardKey" : "dockside lock-up",
              "count" : 2,
              "name" : "Dockside Lock-Up",
              "pinFinish" : "Foil",
              "pinProductID" : 721334
            }
          ]
        }

        """

    private let decksJSON = #"{"version":1,"collection":[{"productID":1,"finish":"Normal","count":2,"condition":"","name":"A"}],"decks":[{"id":"d1","name":"Burn","format":"constructed","active":true,"note":"deck note","cards":[{"cardKey":"bolt","name":"Lightning Bolt","section":"deck","count":4,"foil":true},{"cardKey":"ring","name":"Sol Ring","section":"deck","count":1},{"cardKey":"bolt","name":"Lightning Bolt","section":"sideboard","count":1}]},{"id":"d2","name":"Other","format":"future-format","active":false,"cards":[{"cardKey":"x","name":"X","section":"future-section","count":2}]}]}"#

    /// Review Focus 1: a phase 2C file opens with no decks, and a read and `data()` keep its exact bytes.
    @Test func aPhase2CFileReadsWithNoDecksAndKeepsItsBytes() throws {
        let file = try GameUserFile(data: Data(phase2CText.utf8))
        #expect(file.decks.isEmpty)
        #expect(file.wanted.count == 1 && file.forSale.count == 1 && file.sold.count == 1)
        #expect(try file.data() == Data(phase2CText.utf8))
    }

    /// Decks are read, written and read again unchanged; an unknown format or section id is kept as written.
    @Test func decksRoundTrip() throws {
        let file = try GameUserFile(data: Data(decksJSON.utf8))
        #expect(file.decks == [
            Deck(id: "d1", name: "Burn", format: "constructed", active: true, cards: [
                DeckCard(cardKey: "bolt", name: "Lightning Bolt", section: "deck", count: 4),
                DeckCard(cardKey: "ring", name: "Sol Ring", section: "deck", count: 1),
                DeckCard(cardKey: "bolt", name: "Lightning Bolt", section: "sideboard", count: 1)]),
            Deck(id: "d2", name: "Other", format: "future-format", active: false, cards: [
                DeckCard(cardKey: "x", name: "X", section: "future-section", count: 2)])])
        let data = try file.data()
        #expect(try GameUserFile(data: data) == file)
        #expect(try GameUserFile(data: data).data() == data)
        let decks = (try JSONSerialization.jsonObject(with: data) as! [String: Any])["decks"] as! [[String: Any]]
        #expect(Set(decks[1].keys) == ["id", "name", "format", "active", "cards"])
        #expect(decks[1]["active"] as? Bool == false); #expect(decks[1]["format"] as? String == "future-format")
        let cards = decks[1]["cards"] as! [[String: Any]]
        #expect(Set(cards[0].keys) == ["cardKey", "name", "section", "count"])
        #expect(cards[0]["section"] as? String == "future-section")
    }

    /// A deck's own unknown keys and a deck card's unknown keys survive a change of another deck, a change of that deck,
    /// and a move of that card to another section.
    @Test func aDecksAndADeckCardsUnknownKeysSurviveAChange() throws {
        var file = try GameUserFile(data: Data(decksJSON.utf8))
        file.decks[1] = DeckRules.setting(file.decks[1], count: 3, cardKey: "x", name: "X", section: "future-section")
        func first() throws -> [String: Any] {
            ((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] as! [[String: Any]])[0]
        }
        var deck = try first(), cards = deck["cards"] as! [[String: Any]]
        #expect(deck["note"] as? String == "deck note"); #expect(cards[0]["foil"] as? Bool == true)
        file.decks[0].name = "Burn 2"
        file.decks[0] = DeckRules.setting(file.decks[0], count: 2, cardKey: "ring", name: "", section: "deck")
        file.decks[0] = DeckRules.setting(file.decks[0], count: 3, cardKey: "bolt", name: "", section: "deck")
        deck = try first(); cards = deck["cards"] as! [[String: Any]]
        #expect(deck["note"] as? String == "deck note"); #expect(deck["name"] as? String == "Burn 2")
        #expect(cards[0]["foil"] as? Bool == true); #expect(cards[0]["count"] as? Int == 3); #expect(cards[1]["foil"] == nil)
        // A move gives the card another key (card, section); its unknown keys go with it.
        file.decks[0] = DeckRules.moving(file.decks[0], cardKey: "bolt", from: "deck", to: "commander")
        cards = try first()["cards"] as! [[String: Any]]
        let moved = try #require(cards.first { $0["section"] as? String == "commander" })
        #expect(moved["foil"] as? Bool == true); #expect(moved["count"] as? Int == 3)
        #expect(try GameUserFile(data: try file.data()) == file)
    }

    /// A deck that cannot be parsed (no `id`, `cards` not an array, a second deck of one id, not an object) is kept as
    /// written, in its order, after the parsed decks. An id addresses exactly one deck.
    @Test func unparseableDecksSurviveAtTheEnd() throws {
        let json = #"{"decks":[{"name":"no id","cards":[]},{"id":"c","name":"C","cards":"x"},{"id":"a","name":"A","format":"constructed","cards":[]},{"id":"a","name":"second A","cards":[]},7]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.decks.map(\.id) == ["a"]); #expect(file.decks[0].name == "A")
        file.decks[0].name = "A changed"
        let decks = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] as! [Any]
        #expect(decks.count == 5)
        #expect((decks[0] as! [String: Any])["name"] as? String == "A changed")
        #expect((decks[1] as! [String: Any])["name"] as? String == "no id")
        #expect((decks[2] as! [String: Any])["cards"] as? String == "x")
        #expect((decks[3] as! [String: Any])["name"] as? String == "second A")
        #expect(Set((decks[3] as! [String: Any]).keys) == ["id", "name", "cards"])
        #expect(decks[4] as? Int == 7)
        #expect(try GameUserFile(data: try file.data()) == file)
    }

    /// A deck card that cannot be parsed (no `cardKey`, a count that is not a whole number, no section) is kept as written
    /// inside its deck, after the parsed cards, through a change of that deck.
    @Test func unparseableDeckCardsSurviveInsideTheirDeck() throws {
        let json = #"{"decks":[{"id":"a","name":"A","format":"constructed","cards":[{"name":"no key","section":"deck","count":1},{"cardKey":"b","section":"deck","count":"2"},"x",{"cardKey":"c","name":"C","section":"deck","count":1},{"cardKey":"d","name":"D","count":1}]}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.decks[0].cards.map(\.id) == ["c|deck"])
        file.decks[0] = DeckRules.setting(file.decks[0], count: 2, cardKey: "c", name: "", section: "deck")
        let cards = ((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] as! [[String: Any]])[0]["cards"] as! [Any]
        #expect(cards.count == 5)
        #expect((cards[0] as! [String: Any])["count"] as? Int == 2)
        #expect((cards[1] as! [String: Any])["name"] as? String == "no key")
        #expect((cards[2] as! [String: Any])["count"] as? String == "2")
        #expect(cards[3] as? String == "x")
        #expect((cards[4] as! [String: Any])["cardKey"] as? String == "d")
        #expect(try GameUserFile(data: try file.data()) == file)
    }

    /// Final fix B8: the count of a deck's cards this build cannot read (kept raw inside it), for the deck page's line. It
    /// holds through a change of the deck and is not written: the file's text keeps every raw card as it was.
    @Test func aDecksUnreadableCardsAreCounted() throws {
        let json = #"{"decks":[{"id":"a","name":"A","format":"constructed","cards":[{"name":"no key","section":"deck","count":1},"x",{"cardKey":"c","name":"C","section":"deck","count":1}]},{"id":"b","name":"B","cards":[]}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.unreadableCards(deck: "a") == 2)
        #expect(file.unreadableCards(deck: "b") == 0 && file.unreadableCards(deck: "none") == 0)
        file.decks[0] = DeckRules.setting(file.decks[0], count: 3, cardKey: "c", name: "", section: "deck")
        #expect(file.unreadableCards(deck: "a") == 2)
        let written = String(decoding: try file.data(), as: UTF8.self)
        #expect(!written.contains("unreadable"))
        let again = try GameUserFile(data: try file.data())
        #expect(again.unreadableCards(deck: "a") == 2)
    }

    /// Final fix B9: a second deck of one id is kept raw; when the first deck of that id is deleted, the raw duplicate is
    /// deleted with it, so the deleted deck cannot come back at the next read. Other raw decks stay.
    @Test func aDeletedDecksRawDuplicateGoesWithIt() throws {
        let json = #"{"decks":[{"id":"a","name":"A","cards":[]},{"id":"b","name":"B","cards":[]},{"id":"a","name":"second A","cards":[]},{"name":"no id"},{"id":"b","name":"second B","cards":[]}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.decks.map(\.id) == ["a", "b"])
        file.decks.removeAll { $0.id == "a" }
        let text = String(decoding: try file.data(), as: UTF8.self)
        #expect(!text.contains("second A") && !text.contains(#""A""#))
        #expect(text.contains("second B") && text.contains("no id"))
        let again = try GameUserFile(data: try file.data())
        #expect(again.decks.map(\.id) == ["b"])
    }

    @Test func decksOfTheWrongTypeRefuseTheFile() {
        #expect(throws: GameUserFileError.malformedList("decks")) { try GameUserFile(data: Data(#"{"decks":3}"#.utf8)) }
        #expect(throws: GameUserFileError.malformedList("decks")) { try GameUserFile(data: Data(#"{"decks":{"id":"a"}}"#.utf8)) }
        #expect(throws: Never.self) { try GameUserFile(data: Data(#"{"decks":null}"#.utf8)) }
    }

    /// Two cards of one (card, section) are summed into the first (its name filled when empty); one card in two sections
    /// stays two cards; a card with a count under 1 is dropped.
    @Test func deckCardsOfOneKeyAreMergedOnRead() throws {
        let json = #"{"decks":[{"id":"a","name":"A","format":"constructed","cards":[{"cardKey":"bolt","name":"","section":"deck","count":1,"k":"first"},{"cardKey":"bolt","name":"Bolt","section":"sideboard","count":1},{"cardKey":"bolt","name":"Bolt","section":"deck","count":2,"k":"second"},{"cardKey":"z","name":"Z","section":"deck","count":0}]}]}"#
        let file = try GameUserFile(data: Data(json.utf8))
        #expect(file.decks[0].cards == [DeckCard(cardKey: "bolt", name: "Bolt", section: "deck", count: 3),
                                        DeckCard(cardKey: "bolt", name: "Bolt", section: "sideboard", count: 1)])
        let card = (((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] as! [[String: Any]])[0]["cards"] as! [[String: Any]])[0]
        #expect(card["k"] as? String == "first")
    }

    /// A missing or empty name reads as "Deck", a missing `active` as false, missing `cards` as no cards, a missing
    /// `format` as "" (the game's first format in the views).
    @Test func missingDeckFieldsHaveDefaults() throws {
        let json = #"{"decks":[{"id":"a"},{"id":"b","name":"","format":"commander","active":true,"cards":null}]}"#
        let file = try GameUserFile(data: Data(json.utf8))
        #expect(file.decks == [Deck(id: "a", name: "Deck", format: "", active: false, cards: []),
                               Deck(id: "b", name: "Deck", format: "commander", active: true, cards: [])])
    }

    /// A deck key that is in the file stays there (also as `[]`); one that is not stays out while there is no deck.
    @Test func theDecksKeyStaysAsTheFileHasIt() throws {
        var file = try GameUserFile(data: Data(#"{"version":1,"collection":[],"decks":[]}"#.utf8))
        #expect((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] as? [Any] != nil)
        file = try GameUserFile(data: Data(#"{"version":1,"collection":[]}"#.utf8))
        file.decks = [DeckRules.new(name: "A", format: "standard", id: "a")]
        #expect(((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] as? [Any])?.count == 1)
        file.decks = []
        #expect((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] == nil)
    }

    /// Equality sees a change of the decks alone, so the library writes it.
    @Test func aDeckOnlyChangeMakesTheFileDifferent() throws {
        let file = try GameUserFile(data: Data(decksJSON.utf8))
        var changed = file
        changed.decks[0].active = false
        #expect(changed != file)
        #expect(!changed.hasSameLists(as: file))
    }

    /// Review Focus 1: a phase 2C build on another device rewrites the file to change a collection count. It parses the
    /// whole object, changes `collection` and writes with its options: `decks` comes back byte-equal and reads the same.
    @Test func aPhase2CRewriteKeepsTheDecks() throws {
        let file = try GameUserFile(data: Data(decksJSON.utf8))
        let ours = try file.data()
        var object = try JSONSerialization.jsonObject(with: ours) as! [String: Any]
        object["version"] = 1
        object["collection"] = [["productID": 1, "finish": "Normal", "count": 3, "condition": "", "name": "A"]]
        var rewritten = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        rewritten.append(0x0A)
        func decksText(_ data: Data) throws -> Data {
            let decks = (try JSONSerialization.jsonObject(with: data) as! [String: Any])["decks"]!
            return try JSONSerialization.data(withJSONObject: decks, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        }
        #expect(try decksText(rewritten) == decksText(ours))
        let oursText = String(decoding: ours, as: UTF8.self), rewrittenText = String(decoding: rewritten, as: UTF8.self)
        let decksPart: (String) -> Substring = { $0[$0.range(of: "\"decks\"")!.lowerBound..<$0.range(of: "\"version\"")!.lowerBound] }
        #expect(decksPart(rewrittenText) == decksPart(oursText))
        let back = try GameUserFile(data: rewritten)
        #expect(back.collection.map(\.count) == [3]); #expect(back.decks == file.decks)
        #expect(try decksText(back.data()) == decksText(ours))
    }

    // MARK: Phase 3A feedback 1: a deck card's printing (A18)

    /// The exact text this build writes for a deck with one card on a chosen printing and one without.
    private let printingText = """
        {
          "collection" : [
            {
              "condition" : "",
              "count" : 1,
              "finish" : "1st Edition",
              "name" : "Swiftwind Panther Warrior",
              "productID" : 719834
            }
          ],
          "decks" : [
            {
              "active" : false,
              "cards" : [
                {
                  "cardKey" : "swiftwind panther warrior",
                  "count" : 2,
                  "name" : "Swiftwind Panther Warrior",
                  "productID" : 719834,
                  "section" : "main"
                },
                {
                  "cardKey" : "stardust dragon",
                  "count" : 1,
                  "name" : "Stardust Dragon",
                  "section" : "extra"
                }
              ],
              "format" : "standard",
              "id" : "yg1",
              "name" : "Wind"
            }
          ],
          "version" : 1
        }

        """

    /// A card's `productID` is read and written; a card without one is written without the key, so a file with decks
    /// and no chosen printing keeps its exact bytes through a read and a rewrite.
    @Test func aDeckCardsPrintingRoundTrips() throws {
        let file = try GameUserFile(data: Data(printingText.utf8))
        #expect(file.decks[0].cards.map(\.productID) == [719834, nil])
        #expect(try file.data() == Data(printingText.utf8))
        let without = try GameUserFile(data: Data(decksJSON.utf8))
        #expect(without.decks.flatMap(\.cards).allSatisfy { $0.productID == nil })
        let written = try without.data()
        #expect(try GameUserFile(data: written).data() == written)
        let cards = ((try JSONSerialization.jsonObject(with: written) as! [String: Any])["decks"] as! [[String: Any]])[0]["cards"] as! [[String: Any]]
        #expect(cards.allSatisfy { $0["productID"] == nil })
    }

    /// Equality and `hasSameLists` see a printing change alone, so the library writes it.
    @Test func aPrintingOnlyChangeMakesTheFileDifferent() throws {
        let file = try GameUserFile(data: Data(printingText.utf8))
        var changed = file
        changed.decks[0].cards[1].productID = 5
        #expect(changed != file)
        #expect(!changed.hasSameLists(as: file))
    }

    /// A `productID` this build cannot read (not a whole number) reads as no printing and is written back as it was through
    /// other changes, until the printing is set (or set and cleared). A `null` is no key: the next write leaves none.
    @Test func anUnreadablePrintingIsKeptUntilItIsSetOrCleared() throws {
        let json = #"{"decks":[{"id":"a","name":"A","format":"standard","cards":[{"cardKey":"p","name":"P","section":"main","count":1,"productID":"719834"},{"cardKey":"q","name":"Q","section":"main","count":1,"productID":1.5},{"cardKey":"r","name":"R","section":"main","count":1,"productID":null},{"cardKey":"s","name":"S","section":"main","count":1,"productID":true}]}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.decks[0].cards.map(\.productID) == [nil, nil, nil, nil])
        func cards() throws -> [[String: Any]] {
            ((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] as! [[String: Any]])[0]["cards"] as! [[String: Any]]
        }
        for i in file.decks[0].cards.indices { file.decks[0].cards[i].count = 2 }        // a change elsewhere on each card
        var written = try cards()
        #expect(written[0]["productID"] as? String == "719834")
        #expect((written[1]["productID"] as? NSNumber)?.doubleValue == 1.5)
        #expect(written[2]["productID"] == nil && written[2].keys.contains("productID") == false)
        #expect((written[3]["productID"] as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true)
        #expect(written.map { $0["count"] as? Int } == [2, 2, 2, 2])
        #expect(try GameUserFile(data: try file.data()).decks == file.decks)
        // A move keeps the unreadable value with the card (its object goes with it).
        file.decks[0] = DeckRules.moving(file.decks[0], cardKey: "s", from: "main", to: "side")
        #expect((try cards().first { $0["cardKey"] as? String == "s" })?["productID"] != nil)
        // Set on p; set then cleared on q: the unreadable values are gone.
        file.decks[0] = DeckRules.settingPrinting(file.decks[0], key: DeckCardKey(cardKey: "p", section: "main"), productID: 7)
        file.decks[0] = DeckRules.settingPrinting(file.decks[0], key: DeckCardKey(cardKey: "q", section: "main"), productID: 8)
        file.decks[0] = DeckRules.settingPrinting(file.decks[0], key: DeckCardKey(cardKey: "q", section: "main"), productID: nil)
        written = try cards()
        #expect(written[0]["productID"] as? Int == 7)
        #expect(written[1].keys.contains("productID") == false)
        #expect(try GameUserFile(data: try file.data()).decks == file.decks)
    }

    /// Fix round 1: "Any printing" (`setPrinting(nil)`) on a card whose `productID` this build cannot read clears the raw
    /// key too, as Wanted's `setPin(nil)` does (final fix B3 of phase 2C). A card that is gone changes nothing.
    @Test func clearingAnUnreadablePrintingDropsItsKey() throws {
        let json = #"{"decks":[{"id":"a","name":"A","format":"standard","cards":[{"cardKey":"p","name":"P","section":"main","count":1,"productID":"719834"},{"cardKey":"q","name":"Q","section":"main","count":1,"productID":"x"}]}]}"#
        let read = try GameUserFile(data: Data(json.utf8))
        var file = read
        file.setPrinting(nil, deck: "a", key: DeckCardKey(cardKey: "p", section: "main"))
        #expect(file != read)
        let cards = ((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] as! [[String: Any]])[0]["cards"] as! [[String: Any]]
        #expect(cards[0].keys.contains("productID") == false)
        #expect(cards[1]["productID"] as? String == "x")
        var again = file
        again.setPrinting(nil, deck: "a", key: DeckCardKey(cardKey: "p", section: "main"))
        #expect(again == file)
        var gone = read
        gone.setPrinting(nil, deck: "a", key: DeckCardKey(cardKey: "p", section: "side"))
        gone.setPrinting(5, deck: "none", key: DeckCardKey(cardKey: "p", section: "main"))
        #expect(gone == read)
        file.setPrinting(9, deck: "a", key: DeckCardKey(cardKey: "q", section: "main"))
        #expect(file.decks[0].cards.map(\.productID) == [nil, 9])
    }

    /// Fix round 2: the note "printing set or cleared" is per line (deck, card, section): setting and clearing the Side
    /// line's printing does not stop the Main line's unreadable value from being written back. A line moved after its
    /// printing was cleared keeps the note with its object.
    @Test func touchingOneLinesPrintingKeepsTheOtherLinesUnreadableValue() throws {
        let json = #"{"decks":[{"id":"a","name":"A","format":"standard","cards":[{"cardKey":"p","name":"P","section":"main","count":1,"productID":"x"},{"cardKey":"p","name":"P","section":"side","count":1,"productID":"y"}]}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        file.setPrinting(4, deck: "a", key: DeckCardKey(cardKey: "p", section: "side"))
        file.setPrinting(nil, deck: "a", key: DeckCardKey(cardKey: "p", section: "side"))
        func cards() throws -> [[String: Any]] {
            ((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["decks"] as! [[String: Any]])[0]["cards"] as! [[String: Any]]
        }
        var written = try cards()
        #expect(written[0]["productID"] as? String == "x")
        #expect(written[1].keys.contains("productID") == false)
        // The same through `decks` directly (the didSet's note).
        var other = try GameUserFile(data: Data(json.utf8))
        other.decks[0] = DeckRules.settingPrinting(other.decks[0], key: DeckCardKey(cardKey: "p", section: "side"), productID: 3)
        other.decks[0] = DeckRules.settingPrinting(other.decks[0], key: DeckCardKey(cardKey: "p", section: "side"), productID: nil)
        let otherCards = ((try JSONSerialization.jsonObject(with: try other.data()) as! [String: Any])["decks"] as! [[String: Any]])[0]["cards"] as! [[String: Any]]
        #expect(otherCards[0]["productID"] as? String == "x")
        #expect(otherCards[1].keys.contains("productID") == false)
        // The cleared Side line moved to a section of its own: its object goes with it, and so does the note.
        file.decks[0] = DeckRules.moving(file.decks[0], cardKey: "p", from: "side", to: "extra")
        written = try cards()
        #expect(written[0]["productID"] as? String == "x")
        #expect(written[1]["section"] as? String == "extra" && written[1].keys.contains("productID") == false)
    }

    /// Cards of one (card, section) summed on read: the first one's printing wins; a first without one takes the first
    /// later one that has one.
    @Test func mergedDeckCardsKeepTheFirstPrinting() throws {
        let json = #"{"decks":[{"id":"a","name":"A","format":"standard","cards":[{"cardKey":"p","name":"P","section":"main","count":1,"productID":3},{"cardKey":"p","name":"P","section":"main","count":1,"productID":4},{"cardKey":"q","name":"Q","section":"main","count":1},{"cardKey":"q","name":"Q","section":"main","count":1,"productID":"x"},{"cardKey":"q","name":"Q","section":"main","count":1,"productID":6},{"cardKey":"q","name":"Q","section":"main","count":1,"productID":7}]}]}"#
        let file = try GameUserFile(data: Data(json.utf8))
        #expect(file.decks[0].cards == [DeckCard(cardKey: "p", name: "P", section: "main", count: 2, productID: 3),
                                        DeckCard(cardKey: "q", name: "Q", section: "main", count: 4, productID: 6)])
        #expect(try GameUserFile(data: try file.data()).decks == file.decks)
    }

    /// A phase 2C build (decks unknown) and a phase 3A build (`productID` an unknown key of a card) keep the key: the 2C
    /// rewrite gives `decks` back byte-equal; the 3A rewrite of a count change writes its four keys over the card's object.
    @Test func aPhase2CAnd3ARewriteKeepThePrinting() throws {
        let ours = Data(printingText.utf8)
        // Phase 3A: parse, change a card's count, write its own keys over the object it read, write with its options.
        var object = try JSONSerialization.jsonObject(with: ours) as! [String: Any]
        var decks = object["decks"] as! [[String: Any]]
        var cards = decks[0]["cards"] as! [[String: Any]]
        let known: [String: Any] = ["cardKey": "swiftwind panther warrior", "name": "Swiftwind Panther Warrior",
                                    "section": "main", "count": 3]
        cards[0] = cards[0].filter { !["cardKey", "name", "section", "count"].contains($0.key) }.merging(known) { _, new in new }
        decks[0]["cards"] = cards
        object["decks"] = decks
        var rewritten = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        rewritten.append(0x0A)
        let back = try GameUserFile(data: rewritten)
        #expect(back.decks[0].cards.map(\.productID) == [719834, nil])
        #expect(back.decks[0].cards.map(\.count) == [3, 1])
        // Phase 2C: `decks` is an unknown key, written back as read.
        var phase2C = try JSONSerialization.jsonObject(with: ours) as! [String: Any]
        phase2C["collection"] = [["productID": 1, "finish": "Normal", "count": 3, "condition": "", "name": "A"]]
        var rewritten2C = try JSONSerialization.data(withJSONObject: phase2C, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        rewritten2C.append(0x0A)
        let text = String(decoding: rewritten2C, as: UTF8.self), oursText = String(decoding: ours, as: UTF8.self)
        let decksPart: (String) -> Substring = { $0[$0.range(of: "\"decks\"")!.lowerBound..<$0.range(of: "\"version\"")!.lowerBound] }
        #expect(decksPart(text) == decksPart(oursText))
        #expect(try GameUserFile(data: rewritten2C).decks == GameUserFile(data: ours).decks)
    }

    // MARK: Phase 3B task 2: the sharing answers (E1)

    private let sharingJSON = #"{"version":1,"collection":[{"productID":1,"finish":"Normal","count":2,"condition":"","name":"A"}],"sharing":[{"cardKey":"a","shared":true,"note":"kept"},{"cardKey":"b","shared":false}]}"#

    /// A phase 3A file (decks, no `sharing`) opens with no answers, and a read and `data()` keep its exact bytes.
    @Test func aPhase3AFileReadsWithNoSharingAndKeepsItsBytes() throws {
        let file = try GameUserFile(data: Data(printingText.utf8))
        #expect(file.sharing.isEmpty)
        #expect(file.decks.count == 1)
        #expect(try file.data() == Data(printingText.utf8))
    }

    /// Answers are read, written and read again unchanged; an entry's unknown key survives a change of its answer.
    @Test func sharingRoundTrips() throws {
        var file = try GameUserFile(data: Data(sharingJSON.utf8))
        #expect(file.sharing == [SharingEntry(cardKey: "a", shared: true), SharingEntry(cardKey: "b", shared: false)])
        let data = try file.data()
        #expect(try GameUserFile(data: data) == file)
        #expect(try GameUserFile(data: data).data() == data)
        func entries() throws -> [[String: Any]] {
            (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["sharing"] as! [[String: Any]]
        }
        var written = try entries()
        #expect(written[0]["note"] as? String == "kept")
        #expect(Set(written[1].keys) == ["cardKey", "shared"])
        #expect(written[1]["shared"] as? Bool == false)
        #expect((written[1]["shared"] as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true)
        file.sharing[0].shared = false
        written = try entries()
        #expect(written[0]["note"] as? String == "kept"); #expect(written[0]["shared"] as? Bool == false)
        #expect(try GameUserFile(data: try file.data()).sharing == file.sharing)
    }

    /// E1: a second entry of a card key, an entry with an unreadable answer and a non-object are kept as written, in their
    /// order, after the parsed entries; the first entry of a card wins.
    @Test func aSecondEntryOfACardAndAnUnreadableOneAreKeptRaw() throws {
        let json = #"{"version":1,"sharing":[{"cardKey":"a","shared":true},{"cardKey":"a","shared":false},{"cardKey":"c","shared":"yes"},7]}"#
        let file = try GameUserFile(data: Data(json.utf8))
        #expect(file.sharing == [SharingEntry(cardKey: "a", shared: true)])
        #expect(Dictionary(uniqueKeysWithValues: file.sharing.map { ($0.cardKey, $0.shared) }) == ["a": true])
        let written = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["sharing"] as! [Any]
        #expect(written.count == 4)
        #expect((written[0] as! [String: Any])["shared"] as? Bool == true)
        #expect((written[1] as! [String: Any])["cardKey"] as? String == "a")
        #expect((written[1] as! [String: Any])["shared"] as? Bool == false)
        #expect((written[2] as! [String: Any])["shared"] as? String == "yes")
        #expect(written[3] as? Int == 7)
        #expect(try GameUserFile(data: try file.data()) == file)
        // A number is no answer: `1` is not `true`.
        #expect(try GameUserFile(data: Data(#"{"sharing":[{"cardKey":"a","shared":1}]}"#.utf8)).sharing.isEmpty)
    }

    /// The rule of decks (final fix B9): when the parsed answer of a card is removed, a second entry of that card kept raw
    /// goes with it, so the removed answer cannot come back (flipped) at the next read. Other raw entries stay.
    @Test func aRemovedAnswersRawDuplicateGoesWithIt() throws {
        let json = #"{"version":1,"sharing":[{"cardKey":"a","shared":true},{"cardKey":"b","shared":true},{"cardKey":"a","shared":false},{"cardKey":"b","shared":false},"x"]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        file.sharing.removeAll { $0.cardKey == "a" }
        let written = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["sharing"] as! [Any]
        #expect(written.count == 3)
        #expect((written[0] as! [String: Any])["cardKey"] as? String == "b")
        #expect((written[1] as! [String: Any])["cardKey"] as? String == "b")
        #expect(written[2] as? String == "x")
        let again = try GameUserFile(data: try file.data())
        #expect(again.sharing == [SharingEntry(cardKey: "b", shared: true)])
    }

    /// Final fix A4 (a): a card whose answer was removed and then answered again in the same run does not get its dropped
    /// raw duplicate back: the removal is remembered since the read.
    @Test func aCardAnsweredAgainAfterARemovalDoesNotGetItsDuplicateBack() throws {
        let json = #"{"version":1,"sharing":[{"cardKey":"a","shared":true},{"cardKey":"a","shared":false}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        file.sharing.removeAll { $0.cardKey == "a" }
        file.sharing.append(SharingEntry(cardKey: "a", shared: true))
        let written = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["sharing"] as! [Any]
        #expect(written.count == 1)
        #expect((written[0] as! [String: Any])["shared"] as? Bool == true)
        #expect(try GameUserFile(data: try file.data()).sharing == [SharingEntry(cardKey: "a", shared: true)])
    }

    /// Final fix A4 (b): only a true second answer of the removed card goes (its `shared` a JSON boolean); an entry of that
    /// card with an unreadable answer, and one without `shared`, are kept raw.
    @Test func aRemovedAnswerTakesOnlyItsBooleanDuplicates() throws {
        let json = #"{"version":1,"sharing":[{"cardKey":"a","shared":true},{"cardKey":"a","shared":false},{"cardKey":"a","shared":"ask"},{"cardKey":"a","note":"no answer"}]}"#
        var file = try GameUserFile(data: Data(json.utf8))
        file.sharing.removeAll { $0.cardKey == "a" }
        let written = (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["sharing"] as! [Any]
        #expect(written.count == 2)
        #expect((written[0] as! [String: Any])["shared"] as? String == "ask")
        #expect((written[1] as! [String: Any])["note"] as? String == "no answer")
        #expect(try GameUserFile(data: try file.data()).sharing.isEmpty)
    }

    /// `sharing` that is neither an array nor null refuses the file; `null` reads as none, and the key is written back as
    /// `[]` (the file had it). A file without the key gets it once there is an answer, and loses it again with none.
    @Test func sharingThatIsNoListRefusesTheFile() throws {
        #expect(throws: GameUserFileError.malformedList("sharing")) { try GameUserFile(data: Data(#"{"sharing":{}}"#.utf8)) }
        #expect(throws: GameUserFileError.malformedList("sharing")) { try GameUserFile(data: Data(#"{"sharing":true}"#.utf8)) }
        let null = try GameUserFile(data: Data(#"{"version":1,"sharing":null}"#.utf8))
        #expect(null.sharing.isEmpty)
        #expect((try JSONSerialization.jsonObject(with: try null.data()) as! [String: Any])["sharing"] as? [Any] != nil)
        #expect(((try JSONSerialization.jsonObject(with: try null.data()) as! [String: Any])["sharing"] as? [Any])?.isEmpty == true)
        var file = try GameUserFile(data: Data(#"{"version":1,"collection":[]}"#.utf8))
        file.sharing = [SharingEntry(cardKey: "a", shared: true)]
        #expect(((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["sharing"] as? [Any])?.count == 1)
        file.sharing = []
        #expect((try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["sharing"] == nil)
    }

    /// Equality and `hasSameLists` see a change of the answers alone, so the library writes it.
    @Test func aSharingOnlyChangeMakesTheFileDifferent() throws {
        let file = try GameUserFile(data: Data(sharingJSON.utf8))
        var changed = file
        changed.sharing[1].shared = true
        #expect(changed != file)
        #expect(!changed.hasSameLists(as: file))
    }

    /// A phase 3A build on another device rewrites the file to change a collection count: it parses the whole object,
    /// changes `collection` and writes with its options. `sharing` (an unknown key there) comes back byte-equal and reads
    /// the same.
    @Test func aPhase3ARewriteKeepsSharing() throws {
        let file = try GameUserFile(data: Data(sharingJSON.utf8))
        let ours = try file.data()
        var object = try JSONSerialization.jsonObject(with: ours) as! [String: Any]
        object["version"] = 1
        object["collection"] = [["productID": 1, "finish": "Normal", "count": 3, "condition": "", "name": "A"]]
        var rewritten = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        rewritten.append(0x0A)
        let oursText = String(decoding: ours, as: UTF8.self), rewrittenText = String(decoding: rewritten, as: UTF8.self)
        let sharingPart: (String) -> Substring = { $0[$0.range(of: "\"sharing\"")!.lowerBound..<$0.range(of: "\"version\"")!.lowerBound] }
        #expect(sharingPart(rewrittenText) == sharingPart(oursText))
        let back = try GameUserFile(data: rewritten)
        #expect(back.collection.map(\.count) == [3]); #expect(back.sharing == file.sharing)
        let backText = String(decoding: try back.data(), as: UTF8.self)
        #expect(sharingPart(backText) == sharingPart(oursText))
    }

    // MARK: Phase 4B task 1: the game's profile (G1)

    /// A file in the phase 4A form: every list, decks and sharing answers, no `profile`.
    private let phase4AJSON = #"{"version":1,"collection":[{"productID":1,"finish":"Normal","count":2,"condition":"","name":"A"}],"wanted":[{"cardKey":"a","name":"A","count":1}],"forSale":[{"productID":1,"finish":"Normal","count":1,"name":"A"}],"sold":[{"productID":1,"finish":"Normal","count":1,"name":"A","day":"2026-11-13","price":0.07,"priceIsLow":false}],"decks":[{"id":"d","name":"D","format":"standard","active":true,"cards":[{"cardKey":"a","name":"A","section":"main","count":3}]}],"sharing":[{"cardKey":"a","shared":true}],"future":1}"#

    /// The `profile` value written by `file`, or nil when the key is not there.
    private func profileValue(_ file: GameUserFile) throws -> Any? {
        (try JSONSerialization.jsonObject(with: try file.data()) as! [String: Any])["profile"]
    }

    /// A30: a phase 4A file (no `profile`) reads with every member on, and a read and `data()` keep its exact bytes.
    @Test func aPhase4AFileReadsWithEveryProfileOnAndKeepsItsBytes() throws {
        let canonical = try GameUserFile(data: Data(phase4AJSON.utf8)).data()
        let file = try GameUserFile(data: canonical)
        #expect(file.profile == .all)
        #expect(file.profile == GameProfile(followed: true, player: true, collector: true))
        #expect(file.decks.count == 1); #expect(file.sharing.count == 1); #expect(file.sold.count == 1)
        #expect(try file.data() == canonical)
        #expect(try profileValue(file) == nil)
    }

    /// A profile is read, written and read again unchanged; an unknown key inside it survives a change of another member.
    @Test func aProfileRoundTrips() throws {
        let json = #"{"version":1,"collection":[],"profile":{"followed":true,"player":false,"collector":true,"note":"kept"}}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.profile == GameProfile(followed: true, player: false, collector: true))
        let data = try file.data()
        #expect(try GameUserFile(data: data) == file)
        #expect(try GameUserFile(data: data).data() == data)
        file.profile.collector = false
        let written = try #require(try profileValue(file) as? [String: Any])
        #expect(written["note"] as? String == "kept")
        #expect(written["followed"] as? Bool == true); #expect(written["player"] as? Bool == false)
        #expect(written["collector"] as? Bool == false)
        #expect((written["collector"] as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true)
        #expect(try GameUserFile(data: try file.data()).profile == GameProfile(followed: true, player: false, collector: false))
    }

    /// G1: the key is written only when the file had it or the profile is not all on. A role turned off and on again in
    /// one run keeps the key (the file had it by then: it is written back all on); a file never changed has no key.
    @Test func aProfileThatIsAllOnIsNotWrittenUnlessTheFileHadIt() throws {
        let original = try GameUserFile(data: Data(#"{"version":1,"collection":[]}"#.utf8))
        #expect(try profileValue(original) == nil)
        var file = original
        file.profile.player = false
        #expect((try profileValue(file) as? [String: Any])?["player"] as? Bool == false)
        file.profile.player = true
        let written = try #require(try profileValue(file) as? [String: Any])
        #expect(written as NSDictionary == ["followed": true, "player": true, "collector": true] as NSDictionary)
        // Setting the same profile is no change: no key.
        var same = original
        same.setProfile(.all)
        #expect(try profileValue(same) == nil); #expect(same == original)
        // A file that had the key all on keeps it.
        let had = try GameUserFile(data: Data(#"{"version":1,"collection":[],"profile":{"followed":true,"player":true,"collector":true}}"#.utf8))
        #expect((try profileValue(had) as? [String: Any])?.count == 3)
    }

    /// G1, Review Focus 4: a `profile` that is not an object, or a member that is not a JSON boolean, reads as on; a change
    /// of the collection writes the raw value back; `setProfile` replaces it (also with the same profile).
    @Test func anUnreadableProfileReadsAsOnAndIsKeptUntilItIsChanged() throws {
        let cases: [(String, Any)] = [(#""x""#, "x"), (#"{"followed":"no"}"#, ["followed": "no"]), (#"{"player":1}"#, ["player": 1])]
        for (text, raw) in cases {
            var file = try GameUserFile(data: Data(#"{"version":1,"collection":[],"profile":\#(text)}"#.utf8))
            #expect(file.profile == .all, "\(text)")
            file.collection = [CollectionRow(productID: 1, finish: "Normal", count: 1, condition: "", name: "A")]
            let kept = try #require(try profileValue(file))
            #expect((kept as AnyObject).isEqual(raw), "\(text)")
            #expect(try GameUserFile(data: try file.data()).profile == .all)
            var replaced = file
            replaced.setProfile(.all)
            #expect(replaced != file, "\(text)")
            let written = try #require(try profileValue(replaced) as? [String: Any], "\(text)")
            #expect(written["followed"] as? Bool == true); #expect(written["player"] as? Bool == true)
            #expect(written["collector"] as? Bool == true)
            #expect((written["player"] as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true)
            var off = file
            off.setProfile(GameProfile(followed: true, player: false, collector: true))
            #expect(try GameUserFile(data: try off.data()).profile == GameProfile(followed: true, player: false, collector: true))
        }
        // An unreadable member next to a readable one: the readable one is read.
        let mixed = try GameUserFile(data: Data(#"{"profile":{"followed":"no","collector":false}}"#.utf8))
        #expect(mixed.profile == GameProfile(followed: true, player: true, collector: false))
        // `null` is no profile.
        #expect(try GameUserFile(data: Data(#"{"profile":null}"#.utf8)).profile == .all)
    }

    /// Task 1's gaps (final fix C): `[]` and `7` are profiles this build cannot read (on, the raw value kept until a
    /// `setProfile`); a `null` member is on and is no unreadable member.
    @Test func moreProfilesThatAreNotObjects() throws {
        for (text, raw) in [("[]", [Any]() as Any), ("7", 7 as Any)] {
            var file = try GameUserFile(data: Data(#"{"version":1,"collection":[],"profile":\#(text)}"#.utf8))
            #expect(file.profile == .all, "\(text)")
            file.collection = [CollectionRow(productID: 1, finish: "Normal", count: 1, condition: "", name: "A")]
            #expect((try #require(try profileValue(file)) as AnyObject).isEqual(raw), "\(text)")
            var replaced = file
            replaced.setProfile(GameProfile(followed: false))
            #expect(try GameUserFile(data: try replaced.data()).profile == GameProfile(followed: false), "\(text)")
        }
        let nullMember = try GameUserFile(data: Data(#"{"version":1,"collection":[],"profile":{"collector":null}}"#.utf8))
        #expect(nullMember.profile == .all)
        #expect(try GameUserFile(data: try nullMember.data()).profile == .all)
    }

    /// Task 1's gaps (final fix C): the mixed case (an unreadable member beside a readable one and an unknown key). A
    /// collection change writes the raw `profile` back as it was; `setProfile` writes the three members (the readable
    /// one as read unless changed) and keeps the unknown key.
    @Test func theMixedProfileIsKeptThroughAChangeAndASetProfile() throws {
        let json = #"{"version":1,"collection":[],"profile":{"followed":"no","collector":false,"note":"x"}}"#
        var file = try GameUserFile(data: Data(json.utf8))
        #expect(file.profile == GameProfile(followed: true, player: true, collector: false))
        file.collection = [CollectionRow(productID: 1, finish: "Normal", count: 1, condition: "", name: "A")]
        let kept = try #require(try profileValue(file) as? [String: Any])
        #expect(kept["followed"] as? String == "no"); #expect(kept["collector"] as? Bool == false)
        #expect(kept["note"] as? String == "x"); #expect(kept.count == 3)
        var set = file
        set.setProfile(GameProfile(followed: true, player: false, collector: false))
        let written = try #require(try profileValue(set) as? [String: Any])
        #expect(written["followed"] as? Bool == true); #expect(written["player"] as? Bool == false)
        #expect(written["collector"] as? Bool == false); #expect(written["note"] as? String == "x")
        #expect(try GameUserFile(data: try set.data()).profile == GameProfile(followed: true, player: false, collector: false))
    }

    /// G1: a member that is not there is on.
    @Test func aMissingMemberIsOn() throws {
        let file = try GameUserFile(data: Data(#"{"version":1,"profile":{"player":false}}"#.utf8))
        #expect(file.profile.followed); #expect(!file.profile.player); #expect(file.profile.collector)
        // Untouched, it is written back as it was.
        #expect((try profileValue(file) as? [String: Any])?.count == 1)
    }

    /// Equality and `hasSameLists` see a change of the profile alone, so the library writes it.
    @Test func aProfileOnlyChangeMakesTheFileDifferent() throws {
        let file = try GameUserFile(data: Data(phase4AJSON.utf8))
        var changed = file
        changed.profile.followed = false
        #expect(changed != file)
        #expect(!changed.hasSameLists(as: file))
    }

    /// A phase 4A build on another device rewrites the file to change a collection count: it parses the whole object,
    /// changes `collection` and writes with its options. `profile` (an unknown key there) comes back byte-equal and reads
    /// the same.
    @Test func aPhase4ARewriteKeepsTheProfile() throws {
        var file = try GameUserFile(data: Data(phase4AJSON.utf8))
        file.setProfile(GameProfile(followed: true, player: false, collector: true))
        let ours = try file.data()
        var object = try JSONSerialization.jsonObject(with: ours) as! [String: Any]
        object["version"] = 1
        object["collection"] = [["productID": 1, "finish": "Normal", "count": 3, "condition": "", "name": "A"]]
        var rewritten = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        rewritten.append(0x0A)
        let oursText = String(decoding: ours, as: UTF8.self), rewrittenText = String(decoding: rewritten, as: UTF8.self)
        let profilePart: (String) -> Substring = { $0[$0.range(of: "\"profile\"")!.lowerBound..<$0.range(of: "\"sharing\"")!.lowerBound] }
        #expect(profilePart(rewrittenText) == profilePart(oursText))
        let back = try GameUserFile(data: rewritten)
        #expect(back.collection.map(\.count) == [3]); #expect(back.profile == file.profile)
        #expect(profilePart(String(decoding: try back.data(), as: UTF8.self)) == profilePart(oursText))
    }

    // MARK: Undo: a file put back keeps today's profile

    private func parsed(_ json: String) throws -> GameUserFile { try GameUserFile(data: Data(json.utf8)) }

    @Test func withProfileKeepsTheListsAndTakesTheProfile() throws {
        let old = try parsed(#"{"version":1,"later":[1],"#
            + #""collection":[{"productID":7,"finish":"Normal","count":2,"condition":"","name":"Anger","mine":1}],"#
            + #""profile":{"followed":true,"player":true,"collector":true,"note":"kept"}}"#)
        var now = try parsed(#"{"version":1,"collection":[]}"#)
        now.profile.player = false
        let result = old.withProfile(of: now)
        #expect(result.collection == old.collection)
        #expect(result.profile == GameProfile(followed: true, player: false, collector: true))
        let written = try #require(try JSONSerialization.jsonObject(with: result.data()) as? [String: Any])
        #expect((written["later"] as? [Int]) == [1])
        #expect((written["collection"] as? [[String: Any]])?.first?["mine"] as? Int == 1)
        let profile = try #require(written["profile"] as? [String: Any])
        #expect(profile["player"] as? Bool == false)
        #expect(profile["note"] as? String == "kept")
    }

    @Test func withProfileOfAnUnchangedProfileWritesNothingNew() throws {
        for json in [#"{"version":1,"collection":[]}"#, #"{"version":1,"collection":[],"profile":{"player":"no"}}"#] {
            let file = try parsed(json)
            #expect(try file.withProfile(of: file).data() == file.data(), "\(json)")
        }
    }

    /// Changed and changed back is still a change since the read; so is a key only the other file has.
    @Test func withProfileWritesAProfileTheOtherFileWrites() throws {
        let file = try parsed(#"{"version":1,"collection":[]}"#)
        var toggled = file
        toggled.profile.player = false
        toggled.profile.player = true
        #expect(try profileValue(file.withProfile(of: toggled)) != nil)
        let written = try parsed(#"{"version":1,"profile":{"followed":true,"player":true,"collector":true}}"#)
        #expect(try profileValue(file.withProfile(of: written)) != nil)
    }

    /// The other file was read again (nothing changed since its read) and differs from what this one was read with.
    @Test func withProfileWritesAProfileThatDiffersFromThisFilesOwn() throws {
        let old = try parsed(#"{"version":1,"profile":{"player":false}}"#)
        let now = try parsed(#"{"version":1,"profile":{"collector":false}}"#)
        let result = old.withProfile(of: now)
        #expect(try GameUserFile(data: result.data()).profile
                == GameProfile(followed: true, player: true, collector: false))
    }

    // MARK: Our own write read back (undo)

    /// A changed count needs nothing of the new read: the file in memory can stay, so its undo steps share one raw graph.
    /// What a removal, a new list key or a cleared unreadable key leaves behind in the raw graph would be written later.
    @Test func whetherAFileReadBackAddsNothing() throws {
        let data = Data(#"""
            {"version":1,"collection":[{"productID":7,"finish":"Normal","count":3,"condition":"","name":"A","x":1}],
             "decks":[{"id":"d1","name":"Wind","format":"","active":false,
                       "cards":[{"cardKey":"a","name":"A","section":"main","count":2}]}]}
            """#.utf8)
        func addsNothing(_ edit: (inout GameUserFile) -> Void) throws -> Bool {
            var file = try GameUserFile(data: data)
            edit(&file)
            return try file.isSame(readBack: GameUserFile(data: file.data()))
        }
        #expect(try addsNothing { _ in })
        #expect(try addsNothing { $0.collection[0].count = 9 })
        #expect(try addsNothing { $0.collection.append(.init(productID: 8, finish: "Foil", count: 1, condition: "", name: "B")) })
        #expect(try addsNothing { $0.decks[0].cards[0].count = 1 })
        #expect(try !addsNothing { $0.collection = [] })
        #expect(try !addsNothing { $0.decks = [] })
        #expect(try !addsNothing { $0.decks[0].cards = [] })
        // A second line of the card could take the first one's object once that is gone.
        #expect(try !addsNothing { $0.decks[0].cards.append(.init(cardKey: "a", name: "A", section: "side", count: 1)) })
        #expect(try !addsNothing { $0.wanted = [.init(cardKey: "b", name: "B", count: 1)] })
        #expect(try !addsNothing { $0.setProfile(.all, writesKey: true) })
        #expect(try !addsNothing { $0.decks[0].name = " " })                    // reads back as "Deck"
        // The notes since the read: an unreadable pin cleared, an answer removed (and given again).
        let notes = Data(#"""
            {"version":1,"wanted":[{"cardKey":"c","name":"C","count":2,"pinProductID":"x"}],
             "sharing":[{"cardKey":"a","shared":true}]}
            """#.utf8)
        let answers = try GameUserFile(data: notes).sharing
        let edits: [(inout GameUserFile) -> Void] = [
            { $0.setPin(nil, cardKey: "c") }, { $0.sharing = []; $0.sharing = answers },
        ]
        for edit in edits {
            var file = try GameUserFile(data: notes)
            #expect(try file.isSame(readBack: GameUserFile(data: file.data())))
            edit(&file)
            #expect(try !file.isSame(readBack: GameUserFile(data: file.data())))
        }
        // An unreadable printing can be replaced without a note: such a file never stays.
        let printing = Data(#"""
            {"version":1,"decks":[{"id":"d1","cards":[{"cardKey":"a","section":"main","count":2,"productID":"y"}]}]}
            """#.utf8)
        #expect(try !GameUserFile(data: printing).isSame(readBack: GameUserFile(data: printing)))
    }

    // MARK: Events and the profile's name and picture

    /// Unknown keys at every level of the event, and every field this build knows.
    private let eventsJSON = #"""
        {"version":1,"collection":[],"events":[
          {"id":"e1","name":"Nexus Night","date":"2026-12-28T17:00:00Z","store":"Shop","address":"Street 1","type":"Nexus",
           "format":"Constructed","fee":"300 TL","linkID":"100000000000000001","notes":"Bring sleeves","bestOf":3,
           "plannedRounds":4,"place":2,"players":16,"judge":"kept",
           "deck":{"id":"d1","name":"Wind","format":"standard","colour":"red","cards":[
             {"cardKey":"a","name":"A","section":"main","count":3,"productID":7,"foil":true},
             {"cardKey":"a","name":"A","section":"side","count":1}]},
           "rounds":[
             {"id":"r1","result":"won","opponent":{"cardKey":"jinx","name":"Jinx, Rebel","seat":4},"gamesWon":2,"gamesLost":1,
              "wentFirst":false,"note":"close","table":9},
             {"id":"r2","result":"bye","table":10}]}]}
        """#

    private func top(_ file: GameUserFile) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: file.data()) as? [String: Any])
    }

    private func eventObjects(_ file: GameUserFile) throws -> [[String: Any]] {
        try #require(try top(file)["events"] as? [[String: Any]])
    }

    @Test func aFileWithoutEventsKeepsItsBytes() throws {
        for text in [phase2CText, String(decoding: try parsed(phase4AJSON).data(), as: UTF8.self)] {
            let file = try parsed(text)
            #expect(file.events.isEmpty)
            #expect(file.me == Me())
            #expect(file.hasUnreadableEvents() == 0)
            #expect(try file.data() == Data(text.utf8))
        }
    }

    @Test func anEventRoundTrips() throws {
        let event = GameEvent(
            id: "e1", name: "Nexus Night", date: Date(timeIntervalSince1970: 1_798_477_200), store: "Shop",
            address: "Street 1", type: "Nexus", format: "Constructed", fee: "300 TL", linkID: "100000000000000001",
            notes: "Bring sleeves", bestOf: 3, plannedRounds: 4, place: 2, players: 16,
            deck: EventDeck(Deck(id: "d1", name: "Wind", format: "standard", active: true, cards: [
                DeckCard(cardKey: "a", name: "A", section: "main", count: 3, productID: 7),
                DeckCard(cardKey: "a", name: "A", section: "side", count: 1)])),
            rounds: [EventRound(id: "r1", result: .won, opponent: Opponent(cardKey: "jinx", name: "Jinx, Rebel"),
                                gamesWon: 2, gamesLost: 1, wentFirst: false, note: "close"),
                     EventRound(id: "r2", result: .bye)])
        #expect(try parsed(eventsJSON).events == [event])
        var file = GameUserFile()
        file.events = [event]
        let data = try file.data(), read = try GameUserFile(data: data)
        #expect(read.events == [event])
        #expect(read == file)
        #expect(try read.data() == data)
        let written = try #require(try eventObjects(file).first)
        #expect(written["date"] as? String == "2026-12-28T17:00:00Z")
        #expect(written["linkID"] as? String == "100000000000000001")
        // The deck is a copy without `active`; what is nil leaves no key.
        #expect(Set(try #require(written["deck"] as? [String: Any]).keys) == ["id", "name", "format", "cards"])
        #expect(Set(try #require(written["rounds"] as? [[String: Any]])[1].keys) == ["id", "result"])
        file.events = [GameEvent(id: "e2", name: "Bare", date: event.date, rounds: [])]
        #expect(Set(try #require(try eventObjects(file).first).keys) == ["id", "name", "date", "rounds"])
    }

    /// A null optional is none, and its next write leaves no key.
    @Test func anEventsNullsAreNone() throws {
        let file = try parsed(#"{"events":[{"id":"e","name":"N","date":"2026-12-28T17:00:00Z","store":null,"bestOf":null,"deck":null}]}"#)
        let event = try #require(file.events.first)
        #expect(event.store == nil && event.bestOf == nil && event.deck == nil && event.rounds.isEmpty)
        #expect(Set(try #require(try eventObjects(file).first).keys) == ["id", "name", "date", "rounds"])
    }

    /// The type holds what the file does, so our own write reads back equal.
    @Test func anEventsDateIsInWholeSeconds() throws {
        let whole = Date(timeIntervalSince1970: 1_798_477_200)
        var event = GameEvent(id: "e", name: "N", date: whole + 0.9, rounds: [])
        #expect(event.date == whole)
        event.date += 1.5
        #expect(event.date == whole + 1)
        event.date = Date(timeIntervalSince1970: -0.5)
        #expect(event.date == Date(timeIntervalSince1970: -1))
        var file = GameUserFile()
        file.events = [event]
        #expect(try GameUserFile(data: file.data()).events == [event])
    }

    /// A deck with what the event's reader refuses gives a copy it takes.
    @Test func aCopiedDeckIsAlwaysReadable() throws {
        func card(_ key: String, _ count: Int) -> DeckCard { DeckCard(cardKey: key, name: key, section: "main", count: count) }
        let deck = Deck(id: "d", name: "D", format: "f", active: true,
                        cards: [card("a", 2), card("b", 0), card("a", 1), card("a", -1)])
        var file = GameUserFile()
        file.events = [GameEvent(id: "e", name: "N", date: .distantPast, deck: EventDeck(deck), rounds: [])]
        let read = try GameUserFile(data: file.data())
        #expect(read.hasUnreadableEvents() == 0)
        #expect(read.events.first?.deck?.cards == [card("a", 3)])
    }

    @Test func unknownKeysOfAnEventStay() throws {
        var file = try parsed(eventsJSON)
        file.events[0].notes = "Changed"
        file.events[0].deck?.cards[0].count = 2
        file.events[0].rounds[0].opponent?.name = "Jinx"
        let event = try eventObjects(file)[0]
        #expect(event["notes"] as? String == "Changed")
        #expect(event["judge"] as? String == "kept")
        let rounds = try #require(event["rounds"] as? [[String: Any]])
        #expect(rounds.map { $0["table"] as? Int } == [9, 10])
        let opponent = try #require(rounds[0]["opponent"] as? [String: Any])
        #expect(opponent["seat"] as? Int == 4)
        #expect(opponent["name"] as? String == "Jinx")
        let deck = try #require(event["deck"] as? [String: Any])
        #expect(deck["colour"] as? String == "red")
        let cards = try #require(deck["cards"] as? [[String: Any]])
        #expect(cards[0]["foil"] as? Bool == true)
        #expect(cards[0]["count"] as? Int == 2)
        #expect(cards[1]["foil"] == nil)
        // Another opponent has nothing of the one it replaces: another card, or without a card another name.
        func seat(card: Bool, _ after: Opponent) throws -> Int? {
            var file = try parsed(eventsJSON.replacingOccurrences(of: #""cardKey":"jinx","#, with: card ? #""cardKey":"jinx","# : ""))
            file.events[0].rounds[0].opponent = after
            let rounds = try eventObjects(file)[0]["rounds"] as? [[String: Any]]
            return (rounds?[0]["opponent"] as? [String: Any])?["seat"] as? Int
        }
        #expect(try seat(card: true, Opponent(cardKey: "jinx", name: "Other text")) == 4)
        #expect(try seat(card: true, Opponent(cardKey: "vi", name: "Jinx, Rebel")) == nil)
        #expect(try seat(card: true, Opponent(name: "Jinx, Rebel")) == nil)
        let typed = Opponent(name: "Jinx, Rebel")
        #expect(try seat(card: false, typed) == 4)
        #expect(try seat(card: false, Opponent(name: "Vi")) == nil)
        #expect(try seat(card: false, Opponent(cardKey: "jinx", name: "Jinx, Rebel")) == nil)
        // Another deck has nothing of the one it replaces.
        file.events[0].deck?.id = "d2"
        let other = try #require(try eventObjects(file)[0]["deck"] as? [String: Any])
        #expect(other["colour"] == nil)
        #expect((other["cards"] as? [[String: Any]])?[0]["foil"] == nil)
    }

    @Test func aRoundRemovedTakesItsUnknownKeysWithIt() throws {
        var file = try parsed(eventsJSON)
        file.events[0].rounds.remove(at: 0)
        file.events[0].rounds.append(EventRound(id: "r3", result: .lost, opponent: Opponent(name: "Jinx")))
        let rounds = try #require(try eventObjects(file)[0]["rounds"] as? [[String: Any]])
        #expect(rounds.map { $0["id"] as? String } == ["r2", "r3"])
        #expect(rounds.map { $0["table"] as? Int } == [10, nil])
        #expect((rounds[1]["opponent"] as? [String: Any])?["seat"] == nil)
    }

    @Test func anUnreadableEventIsKeptWhole() throws {
        func event(_ change: String) -> String {
            #"{"id":"e","name":"N","date":"2026-12-28T17:00:00Z","x":[1.5],"rounds":[],\#(change)}"#
                .replacingOccurrences(of: #""rounds":[],"rounds""#, with: #""rounds""#)
        }
        func card(_ rest: String) -> String {
            event(#""deck":{"id":"d","name":"D","format":"f","cards":[{"cardKey":"a","name":"A","section":"main",\#(rest)}]}"#)
        }
        let elements = [
            event(#""rounds":[{"id":"r","result":"forfeit"}]"#), event(#""rounds":[{"result":"won"}]"#),
            event(#""rounds":[{"id":"r","result":"won"},{"id":"r","result":"lost"}]"#), event(#""rounds":{}"#),
            event(#""rounds":[{"id":"r","result":"won","wentFirst":1}]"#),
            event(#""rounds":[{"id":"r","result":"won","gamesWon":1.5}]"#),
            event(#""rounds":[{"id":"r","result":"won","opponent":{"cardKey":"jinx"}}]"#),
            event(#""place":"first""#), event(#""players":true"#), event(#""linkID":100000000000000001"#),
            event(#""deck":{"id":"d"}"#), card(#""count":"2""#), card(#""count":0"#), card(#""count":1,"productID":"y""#),
            event(#""deck":{"id":"d","name":"D","format":"f","cards":[{"cardKey":"a","name":"A","section":"m","count":1},{"cardKey":"a","name":"A","section":"m","count":1}]}"#),
            #"{"id":"e","name":"N","date":5,"rounds":[]}"#, #"{"id":"e","name":"N","date":"2026-12-28","rounds":[]}"#,
            #"{"id":"e","name":"N","date":"2026-12-28T17:00:00.5Z"}"#, #"{"id":"e","name":"N","date":"2026-12-28T17:00:00+03:00"}"#,
            #"{"id":"e","name":"N","date":"2026-02-30T17:00:00Z"}"#, #"{"name":"N","date":"2026-12-28T17:00:00Z"}"#, "3",
        ]
        for element in elements {
            var file = try parsed(#"{"version":1,"collection":[],"events":[\#(element)]}"#)
            #expect(file.events.isEmpty, "\(element)")
            #expect(file.hasUnreadableEvents() == 1, "\(element)")
            file.events = [GameEvent(id: "new", name: "New", date: .distantPast, rounds: [])]
            let kept = try #require(try top(file)["events"] as? [Any])
            let was = try JSONSerialization.jsonObject(with: Data(element.utf8), options: .fragmentsAllowed)
            #expect(kept.count == 2, "\(element)")
            #expect((kept[1] as? NSObject) == (was as? NSObject), "\(element)")
        }
    }

    /// The first event of an id is read, a later one is kept as written, and goes when the first is deleted.
    @Test func aSecondEventOfOneIDIsKeptWhole() throws {
        let one = #"{"id":"e","name":"N","date":"2026-12-28T17:00:00Z","rounds":[]}"#
        var file = try parsed(#"{"version":1,"events":[\#(one),{"id":"e","name":"Second","date":"2026-12-28T17:00:00Z"},{"odd":1}]}"#)
        #expect(file.events.map(\.name) == ["N"])
        #expect(file.hasUnreadableEvents() == 2)
        file.events[0].name = "M"
        #expect(try eventObjects(file).map { $0["name"] as? String } == ["M", "Second", nil])
        file.events = []
        #expect(try eventObjects(file).map { $0["odd"] as? Int } == [1])
        #expect(file.hasUnreadableEvents() == 1)
    }

    @Test func eventsOfTheWrongTypeRefuseTheFile() throws {
        #expect(throws: GameUserFileError.malformedList("events")) { try parsed(#"{"events":{}}"#) }
        #expect(throws: GameUserFileError.malformedList("events")) { try parsed(#"{"events":3}"#) }
        #expect(try parsed(#"{"events":null}"#).events.isEmpty)
    }

    @Test func meRoundTrips() throws {
        var file = try parsed(#"{"version":1,"collection":[],"me":{"name":"Al","picture":"x","playerID":"99","note":"kept"}}"#)
        #expect(file.me == Me(name: "Al", picture: nil, playerID: "99"))
        func me() throws -> [String: Any] { try #require(try top(file)["me"] as? [String: Any]) }
        file.collection = [CollectionRow(productID: 1, finish: "Normal", count: 1, condition: "", name: "A")]
        #expect(try me()["picture"] as? String == "x")
        file.me.name = nil
        #expect(Set(try me().keys) == ["playerID", "note"])
        file.me.picture = 7
        #expect(try me()["picture"] as? Int == 7)
        #expect(try me()["note"] as? String == "kept")
        let data = try file.data(), read = try GameUserFile(data: data)
        #expect(read.me == Me(name: nil, picture: 7, playerID: "99"))
        #expect(try read.data() == data)
        // Not an object: nothing is read, and it stays until `me` changes.
        file = try parsed(#"{"version":1,"me":"Al"}"#)
        #expect(file.me == Me())
        #expect(try top(file)["me"] as? String == "Al")
        file.me.name = "Bo"
        #expect(try me()["name"] as? String == "Bo")
    }

    @Test func anEmptyMeWritesNoKey() throws {
        var file = GameUserFile()
        #expect(try top(file)["me"] == nil)
        file.me.name = "Al"
        #expect(try top(file)["me"] != nil)
        file.me.name = nil
        #expect(try top(file)["me"] == nil)
    }

    @Test func anUndoKeepsTheFollowedStateButNotMe() throws {
        let old = try parsed(#"{"version":1,"me":{"name":"Al"}}"#)
        var now = old
        now.me.name = "Bo"
        now.profile.player = false
        let result = try GameUserFile(data: old.withProfile(of: now).data())
        #expect(result.me.name == "Al")
        #expect(!result.profile.player)
    }

    @Test func anEventOrMeMakesTheFileDifferent() throws {
        let file = try parsed(eventsJSON)
        var other = file
        other.events[0].place = 1
        #expect(!file.hasSameLists(as: other)); #expect(file != other)
        other = file
        other.me.name = "Al"
        #expect(!file.hasSameLists(as: other)); #expect(file != other)
    }

    /// The rule of `whetherAFileReadBackAddsNothing` for events: an object whose entry is gone must not stay in memory.
    @Test func whetherEventsReadBackAddNothing() throws {
        func addsNothing(_ edit: (inout GameUserFile) -> Void) throws -> Bool {
            var file = try parsed(eventsJSON)
            edit(&file)
            return try file.isSame(readBack: GameUserFile(data: file.data()))
        }
        #expect(try addsNothing { _ in })
        #expect(try addsNothing { $0.events[0].notes = nil })
        #expect(try addsNothing { $0.events[0].rounds.append(EventRound(id: "r3", result: .draw)) })
        #expect(try addsNothing { $0.events[0].deck?.cards.append(DeckCard(cardKey: "b", name: "B", section: "main", count: 1)) })
        #expect(try !addsNothing { $0.events = [] })
        #expect(try !addsNothing { $0.events[0].rounds.remove(at: 1) })
        #expect(try !addsNothing { $0.events[0].rounds[0].opponent = nil })
        #expect(try addsNothing { $0.events[0].rounds[0].opponent?.name = "Jinx" })
        #expect(try !addsNothing { $0.events[0].rounds[0].opponent = Opponent(name: "Vi") })
        #expect(try !addsNothing { $0.events[0].deck = nil })
        #expect(try !addsNothing { $0.events[0].deck?.id = "d2" })
        #expect(try !addsNothing { $0.events[0].deck?.cards.remove(at: 1) })
        #expect(try !addsNothing { $0.me.name = "Al" })
        var file = try parsed("{}")
        file.events = [GameEvent(id: "e", name: "N", date: .distantPast, rounds: [])]
        #expect(try !file.isSame(readBack: GameUserFile(data: file.data())))
    }
}
