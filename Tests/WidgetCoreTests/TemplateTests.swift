import XCTest
@testable import WidgetCore

final class TemplateTests: XCTestCase {
    let ctx: TemplateValue = .object([
        "cpu": .object(["percent": .number(37.456), "name": .string("M3")]),
        "items": .array([.string("a"), .string("b")]),
        "text": .string("42"),
        "empty": .string(""),
        "flag": .bool(true),
        "nothing": .null,
        "when": .number(957225600), // 2000-05-02 UTC
        "key with space": .number(5),
    ])

    func render(_ s: String) throws -> String { try Template.parse(s).render(ctx) }

    func testLiteralOnly() throws {
        let t = try Template.parse("plain text")
        XCTAssertTrue(t.isStatic)
        XCTAssertEqual(t.render(ctx), "plain text")
    }

    func testInterpolation() throws {
        XCTAssertEqual(try render("CPU {{ cpu.percent }}%"), "CPU 37.456%")
        XCTAssertEqual(try render("{{cpu.name}}-{{ items[1] }}"), "M3-b")
        XCTAssertEqual(try render("{{ cpu['name'] }}"), "M3")
        XCTAssertEqual(try render("{{ \"key with space\" }}"), "key with space")  // a literal, not a path lookup
        XCTAssertEqual(try render("{{ nothing }}|{{ missing.deep.path }}|{{ items[9] }}"), "||")
    }

    func testNumberFormatting() throws {
        XCTAssertEqual(try Template.parse("{{ a }}").render(.object(["a": .number(3)])), "3")
        XCTAssertEqual(try Template.parse("{{ a }}").render(.object(["a": .number(0.5)])), "0.5")
        XCTAssertEqual(try Template.parse("{{ a }}").render(.object(["a": .bool(false)])), "false")
    }

    func testFilters() throws {
        XCTAssertEqual(try render("{{ cpu.percent | round(1) }}"), "37.5")
        XCTAssertEqual(try render("{{ cpu.percent | round }}"), "37")
        XCTAssertEqual(try render("{{ cpu.percent | round(2) }}"), "37.46")
        XCTAssertEqual(try render("{{ cpu.percent | int }}"), "37")
        XCTAssertEqual(try render("{{ nothing | default('n/a') }}"), "n/a")
        XCTAssertEqual(try render("{{ empty | default('n/a') }}"), "n/a")
        XCTAssertEqual(try render("{{ cpu.name | default('n/a') }}"), "M3")
        XCTAssertEqual(try render("{{ cpu.name | lower }}{{ cpu.name | upper }}"), "m3M3")
        XCTAssertEqual(try render("{{ '  hi ' | trim }}"), "hi")
        XCTAssertEqual(try render("{{ 'abcdef' | truncate(3) }}"), "abc…")
        XCTAssertEqual(try render("{{ 'ab' | truncate(3) }}"), "ab")
        XCTAssertEqual(try render("{{ when | date('yyyy') }}"), "2000")
        XCTAssertEqual(try render("{{ nothing | date('yyyy') }}"), "")
        XCTAssertEqual(try render("{{ text | round(1) }}"), "42.0")
    }

    func testChainedFilters() throws {
        XCTAssertEqual(try render("{{ cpu.name | lower | upper }}"), "M3")
    }

    func testComparisonsAndTernary() throws {
        XCTAssertEqual(try render("{{ cpu.percent > 80 ? 'hot' : 'ok' }}"), "ok")
        XCTAssertEqual(try render("{{ cpu.percent >= 37 ? '#F00' : '#0F0' }}"), "#F00")
        XCTAssertEqual(try render("{{ text == 42 ? 'y' : 'n' }}"), "y")           // numeric string vs number
        XCTAssertEqual(try render("{{ cpu.name == 'M3' }}"), "true")
        XCTAssertEqual(try render("{{ cpu.name != 'M3' }}"), "false")
        XCTAssertEqual(try render("{{ cpu.name < 'N' }}"), "true")
        XCTAssertEqual(try render("{{ cpu.name > 5 }}"), "false")                  // incompatible → false
        XCTAssertEqual(try render("{{ cpu.percent > 90 ? 'a' : cpu.percent > 30 ? 'b' : 'c' }}"), "b")
    }

    func testLogic() throws {
        XCTAssertEqual(try render("{{ flag && cpu.percent > 10 }}"), "true")
        XCTAssertEqual(try render("{{ !flag }}"), "false")
        XCTAssertEqual(try render("{{ nothing || 'fallback' }}"), "fallback")
        XCTAssertEqual(try render("{{ cpu.name || 'fallback' }}"), "M3")
        XCTAssertEqual(try render("{{ (cpu.percent | round(0)) == 37 ? 'y' : 'n' }}"), "y")
    }

    func testStringEscapesAndBracesInStrings() throws {
        XCTAssertEqual(try render("{{ 'it\\'s' }}"), "it's")
        XCTAssertEqual(try render("{{ 'a}}b' }}"), "a}}b")
    }

    func testSyntaxErrors() {
        for bad in ["{{ }}", "{{ cpu. }}", "{{ 1 + 2 }}", "{{ cpu.percent | nope }}", "{{ a ? b }}",
                    "{{ 'open }}", "{{ a | round(1, 2) }}", "{{ a | default }}", "{{ (a }}", "{{ a[ }}", "{{ a[-1] }}",
                    "no end {{ a", "{{ foo() }}", "{{ a = 1 }}", "{{ @ }}"] {
            XCTAssertThrowsError(try Template.parse(bad), bad)
        }
    }

    func testNoCodeExecution() throws {
        // Expressions are data lookups only: nothing here can call or assign.
        XCTAssertThrowsError(try Template.parse("{{ system('ls') }}"))
        XCTAssertThrowsError(try Template.parse("{{ a; b }}"))
    }

    func testResolverFallsBackToRawOnInvalidTemplate() {
        let r = TemplateResolver()
        XCTAssertEqual(r.resolve("{{ oops", context: ctx), "{{ oops")
        XCTAssertEqual(r.resolve("{{ oops", context: ctx), "{{ oops")  // cached path
        XCTAssertEqual(r.resolve("no template", context: ctx), "no template")
        XCTAssertEqual(r.resolve("{{ cpu.name }}", context: ctx), "M3")
        XCTAssertEqual(r.resolve("{{ cpu.name }}", context: .object([:])), "")
    }

    func testISODate() throws {
        let c: TemplateValue = .object(["t": .string("2000-05-02T12:00:00Z")])
        XCTAssertEqual(try Template.parse("{{ t | date('yyyy') }}").render(c), "2000")
        let ms: TemplateValue = .object(["t": .number(957225600000)])
        XCTAssertEqual(try Template.parse("{{ t | date('yyyy') }}").render(ms), "2000")
    }

    // MARK: Output parsing

    func testOutputJSON() throws {
        let v = try OutputParser.parse(Data(#"{"a": {"b": [1, true, null, "x"]}}"#.utf8), format: .json)
        XCTAssertEqual(v.lookup([.key("a"), .key("b"), .index(0)]), .number(1))
        XCTAssertEqual(v.lookup([.key("a"), .key("b"), .index(1)]), .bool(true))
        XCTAssertEqual(v.lookup([.key("a"), .key("b"), .index(2)]), .null)
        XCTAssertEqual(v.lookup([.key("a"), .key("b"), .index(3)]), .string("x"))
    }

    func testOutputJSONNonObjectRootIsWrapped() throws {
        XCTAssertEqual(try OutputParser.parse(Data("[1,2]".utf8), format: .json),
                       .object(["value": .array([.number(1), .number(2)])]))
        XCTAssertEqual(try OutputParser.parse(Data("42\n".utf8), format: .json), .object(["value": .number(42)]))
    }

    func testOutputJSONErrors() {
        XCTAssertThrowsError(try OutputParser.parse(Data("  \n".utf8), format: .json)) {
            XCTAssertEqual($0 as? OutputParseError, .empty)
        }
        XCTAssertThrowsError(try OutputParser.parse(Data("{nope".utf8), format: .json)) {
            guard case .invalidJSON = $0 as? OutputParseError else { return XCTFail("\($0)") }
        }
    }

    func testOutputTextAndLines() throws {
        XCTAssertEqual(try OutputParser.parse(Data(" hello \n".utf8), format: .text), .object(["text": .string("hello")]))
        let lines = try OutputParser.parse(Data("a\nb\n".utf8), format: .lines)
        XCTAssertEqual(lines.lookup([.key("lines"), .index(1)]), .string("b"))
        XCTAssertEqual(try OutputParser.parse(Data(), format: .lines).lookup([.key("lines")]), .array([]))
    }

    func testOutputKeys() throws {
        let output = "percent=63\n label = My disk = 1 \n\ndebug message\ncharging=false\ncpu.percent=40\ncpu.name=M4\nempty=\n"
        XCTAssertEqual(try OutputParser.parse(Data(output.utf8), format: .keys), .object([
            "percent": .string("63"),
            "label": .string("My disk = 1"),
            "charging": .bool(false),
            "cpu": .object(["percent": .string("40"), "name": .string("M4")]),
            "empty": .string(""),
        ]))
        XCTAssertThrowsError(try OutputParser.parse(Data("hello\n".utf8), format: .keys)) {
            XCTAssertEqual($0 as? OutputParseError, .noKeys)
        }
    }

    func testAutomaticFormat() throws {
        func parse(_ text: String) throws -> TemplateValue { try OutputParser.parse(Data(text.utf8), format: .auto) }
        XCTAssertEqual(try parse("{\"a\": 1}\n"), .object(["a": .number(1)]))
        XCTAssertEqual(try parse("42\n"), .object(["value": .number(42)]))
        XCTAssertEqual(try parse("a=1\nb.c=two words\n"), .object(["a": .string("1"), "b": .object(["c": .string("two words")])]))
        // One odd line in `name=value` output does not make it something else.
        XCTAssertEqual(try parse("something odd\na=1\n"), .object(["a": .string("1")]))
        XCTAssertThrowsError(try parse("{broken"))
        XCTAssertThrowsError(try parse("18:30\n")) { XCTAssertEqual($0 as? OutputParseError, .noKeys) }
        XCTAssertThrowsError(try parse("  \n")) { XCTAssertEqual($0 as? OutputParseError, .empty) }
    }

    func testInvalidUTF8DoesNotCrash() throws {
        XCTAssertNoThrow(try OutputParser.parse(Data([0xff, 0xfe, 0x41]), format: .text))
    }

    func testTruthiness() {
        XCTAssertFalse(TemplateValue.null.isTruthy)
        XCTAssertFalse(TemplateValue.number(0).isTruthy)
        XCTAssertFalse(TemplateValue.array([]).isTruthy)
        XCTAssertTrue(TemplateValue.string("0").isTruthy)
    }
}
