import Testing
@testable import TCGCollection2

struct CountNumberTests {
    @Test(arguments: [("12", nil, 12), (" 3 ", nil, 3), ("0", nil, 0), ("007", nil, 7), ("12345", nil, 9999), ("5", 3, 3), ("5", 0, 0),
                      ("99999999999999999999", 999, 999), ("", nil, nil), ("-1", nil, nil), ("1.5", nil, nil), ("x", nil, nil), ("٣", nil, nil)]
          as [(String, Int?, Int?)])
    func aTypedNumber(text: String, maximum: Int?, count: Int?) {
        #expect(CountNumber.number(text, maximum: maximum) == count)
    }
}
