import XCTest

final class CardRoomLabelTests: XCTestCase {
    func testComputerCountDeterminesPluralInRoomSummariesAndCustomListings() throws {
        for (language, people, singular, plural, custom) in [
            ("en", "people", "computer", "computers", "Custom"),
            ("es", "personas", "computadora", "computadoras", "Personalizada")
        ] {
            let path = try XCTUnwrap(Bundle.main.url(forResource: language, withExtension: "lproj"))
            let bundle = try XCTUnwrap(Bundle(url: path))
            for isCustom in [false, true] {
                let key = "%@ · %lld 位牌友，%lld 位电脑" + (isCustom ? " · 自定义" : "")
                let format = bundle.localizedString(forKey: key, value: nil, table: nil)
                let suffix = isCustom ? " · " + custom : ""
                for computers in [1, 2] {
                    let label = String(format: format, locale: Locale(identifier: language),
                                       "Big Two", 2, computers)
                    let unit = computers == 1 ? singular : plural
                    XCTAssertEqual(label, "Big Two · 2 \(people), \(computers) \(unit)\(suffix)")
                }
            }
        }
    }
}
