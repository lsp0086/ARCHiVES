import XCTest
@testable import ArchivesCore

final class CoreTests: XCTestCase {
    func testNames() {
        XCTAssertEqual(NameSimplifier.baseName("a.tar.gz"), "a")
        XCTAssertEqual(NameSimplifier.baseName("Film.part01.rar"), "Film")
        XCTAssertEqual(NameSimplifier.baseName("x.zip.001"), "x")
        XCTAssertEqual(NameSimplifier.simplify("SkyUI-3-12604-5-2-1-1700000000"), "SkyUI")
        XCTAssertEqual(NameSimplifier.simplify("My_Great.Mod_v1.2.3 [Official] (x64)"), "My Great Mod v1.2.3")
        XCTAssertEqual(NameSimplifier.simplify("Un nom vraiment beaucoup trop long pour un dossier d'extraction", maxLength: 30), "Un nom vraiment beaucoup trop")
        XCTAssertEqual(NameSimplifier.folderName(for: "A_B.7z", simplify: false, maxLength: 40), "A_B")
    }

    func tmp() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("arch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func roundTrip(_ fmt: ArchiveFormat, password: String?) throws {
        let d = try tmp(); defer { try? FileManager.default.removeItem(at: d) }
        let src = d.appendingPathComponent("Données")
        try FileManager.default.createDirectory(at: src.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try "bonjour".write(to: src.appendingPathComponent("sub/a.txt"), atomically: true, encoding: .utf8)
        try "salut".write(to: src.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        let out = Compressor.outputURL(for: [src], format: fmt, multiName: "Archive")
        try Compressor.create([src], at: out, format: fmt, password: password, cancel: CancelFlag(), progress: { _ in })
        XCTAssertTrue(FileManager.default.fileExists(atPath: out.path))
        var prefs = Prefs(); prefs.flattenSingleRoot = true
        let dest = d.appendingPathComponent("dest"); try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        if let password {
            XCTAssertThrowsError(try Extractor.extract(out, into: dest, prefs: prefs, cancel: CancelFlag(), progress: { _ in })) {
                XCTAssertEqual($0 as? ArchiveError, .needsPassword)
            }
            XCTAssertThrowsError(try Extractor.extract(out, into: dest, prefs: prefs, password: "faux", cancel: CancelFlag(), progress: { _ in })) {
                XCTAssertEqual($0 as? ArchiveError, .wrongPassword)
            }
        }
        let r = try Extractor.extract(out, into: dest, prefs: prefs, password: password, cancel: CancelFlag(), progress: { _ in })
        XCTAssertEqual(r.lastPathComponent, "Données")
        XCTAssertEqual(try String(contentsOf: r.appendingPathComponent("sub/a.txt"), encoding: .utf8), "bonjour")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dest.path).sorted(), ["Données"])
    }

    func testZip() throws { try roundTrip(.zip, password: nil) }
    func test7z() throws { try roundTrip(.sevenZip, password: nil) }
    func testZipPassword() throws { try roundTrip(.zip, password: "s3cret") }
    func test7zPassword() throws { try roundTrip(.sevenZip, password: "s3cret") }
}

final class I18nTests: XCTestCase {
    func testAllLanguagesPresent() {
        for (k, v) in translations { XCTAssertEqual(v.count, 7, k); XCTAssertFalse(v.contains(""), k) }
    }

    func testLanguageMatching() {
        XCTAssertEqual(I18n.match("zh-Hans-CN"), "zh-Hans")
        XCTAssertEqual(I18n.match("zh_CN"), "zh-Hans")
        XCTAssertEqual(I18n.match("zh-Hant-TW"), "zh-Hant")
        XCTAssertEqual(I18n.match("zh_HK"), "zh-Hant")
        XCTAssertEqual(I18n.match("fr-CA"), "fr")
        XCTAssertEqual(I18n.match("ja-JP"), "ja")
        XCTAssertEqual(I18n.match("ko-KR"), "ko")
        XCTAssertNil(I18n.match("de-DE"))
        XCTAssertEqual(I18n.systemLang(["de-DE", "zh-TW"]), "zh-Hant")
        XCTAssertEqual(I18n.systemLang(["de-DE"]), "en")
        XCTAssertEqual(I18n.resolve("ja"), "ja")
        XCTAssertEqual(I18n.resolve("auto"), I18n.systemLang())
        XCTAssertEqual(I18n.resolve("de"), I18n.systemLang())
    }

    func testTranslations() {
        let previous = I18n.lang
        defer { I18n.lang = previous }
        I18n.lang = "zh-Hans"
        XCTAssertEqual(L("Réglages"), "设置")
        XCTAssertEqual(L("Longueur maximale du nom : {n} caractères", ["n": 40]), "名称最大长度：40 个字符")
        I18n.lang = "ja"
        XCTAssertEqual(L("Extraction"), "展開")
        I18n.lang = "ko"
        XCTAssertEqual(L("Extraction"), "압축 풀기")
        I18n.lang = "zh-Hant"
        XCTAssertEqual(L("Extraction"), "解壓縮")
        I18n.lang = "fr"
        XCTAssertEqual(L("Extraction"), "Extraction")
    }
}

final class LevelTests: XCTestCase {
    func testLevelsChangeSize() throws {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("lvl-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: d) }
        let f = d.appendingPathComponent("big.txt")
        try String(repeating: "abcdefghij klmnop\n", count: 200_000).write(to: f, atomically: true, encoding: .utf8)
        func size(_ fmt: ArchiveFormat, _ lvl: Int, pw: String? = nil) throws -> Int {
            let out = d.appendingPathComponent("o-\(fmt.rawValue)-\(lvl)-\(pw != nil).\(fmt.ext)")
            try Compressor.create([f], at: out, format: fmt, password: pw, level: lvl, cancel: CancelFlag(), progress: { _ in })
            return try FileManager.default.attributesOfItem(atPath: out.path)[.size] as! Int
        }
        for fmt in ArchiveFormat.allCases {
            XCTAssertGreaterThan(try size(fmt, 0), try size(fmt, 9) * 5, "\(fmt)")
            XCTAssertGreaterThan(try size(fmt, 0, pw: "x"), try size(fmt, 9, pw: "x") * 5, "\(fmt) pw")
        }
    }
}
