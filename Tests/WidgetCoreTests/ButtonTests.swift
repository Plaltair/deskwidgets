import XCTest
@testable import WidgetCore

final class ButtonTests: XCTestCase {
    private func widget(_ button: String, extra: String = "") -> String {
        "name: t\n\(extra)layout:\n  type: vstack\n  children:\n    - \(button)\n"
    }

    private func firstButton(_ yaml: String) throws -> ButtonSpec {
        try XCTUnwrap(try WidgetParser.parse(yaml: yaml).layout.buttons.first)
    }

    private func error(_ yaml: String) -> String? {
        do { _ = try WidgetParser.parse(yaml: yaml); return nil } catch { return "\(error)" }
    }

    // MARK: Parsing

    func testEveryActionParses() throws {
        XCTAssertEqual(try firstButton(widget("{ type: button, label: Go, action: { open_url: \"https://example.com\" } }")).action,
                       .openURL("https://example.com"))
        XCTAssertEqual(try firstButton(widget("{ type: button, label: Go, action: { open_app: Calendar } }")).action, .openApp("Calendar"))
        XCTAssertEqual(try firstButton(widget("{ type: button, label: Go, action: { open_path: \"~/Documents\" } }")).action,
                       .openPath("~/Documents"))
        XCTAssertEqual(try firstButton(widget("{ type: button, label: Go, action: { refresh: true } }")).action, .refresh)
        XCTAssertEqual(try firstButton(widget("{ type: button, label: Go, action: { run_script: ./s.sh, args: [next, \"a b\"], timeout: 3s } }")).action,
                       .runScript(path: "./s.sh", args: ["next", "a b"], timeout: 3))
    }

    func testRunScriptDefaultsAndLookKeys() throws {
        let b = try firstButton(widget("{ type: button, icon: play.fill, help: Play, look: plain, size: 20, color: accent, action: { run_script: ./s.sh } }"))
        XCTAssertEqual(b.action, .runScript(path: "./s.sh", args: [], timeout: 10))
        XCTAssertEqual(b.look, .plain)
        XCTAssertEqual(b.size, 20)
        XCTAssertEqual(b.help, "Play")
        XCTAssertNil(b.label)
    }

    func testButtonsAreFoundInNestedLayouts() throws {
        let yaml = """
        name: t
        layout:
          type: zstack
          children:
            - type: hstack
              children:
                - { type: button, label: A, action: { refresh: true } }
                - { type: text, value: x }
            - { type: button, label: B, action: { refresh: true } }
        """
        XCTAssertEqual(try WidgetParser.parse(yaml: yaml).layout.buttons.compactMap(\.label), ["A", "B"])
    }

    // MARK: Errors

    func testActionIsRequiredAndExclusive() {
        XCTAssertTrue(error(widget("{ type: button, label: Go }"))?.contains("missing required key 'action'") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: {} }"))?.contains("action needs one of") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { refresh: true, open_app: X } }"))?.contains("only one of") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { shell: ls } }"))?.contains("unknown key 'shell'") == true,
                      "there is no way to run a command line")
    }

    func testUrlSchemesAreRestricted() {
        for bad in ["file:///etc/passwd", "javascript:alert(1)", "ftp://x", "example.com", "data:text/html,x", "vscode://x"] {
            XCTAssertTrue(error(widget("{ type: button, label: Go, action: { open_url: \"\(bad)\" } }"))?.contains("is not allowed") == true, bad)
        }
        for good in ["http://a.b", "https://a.b/c?d=1", "mailto:a@b.c", "x-apple.systempreferences:com.apple.preference.battery"] {
            XCTAssertNil(error(widget("{ type: button, label: Go, action: { open_url: \"\(good)\" } }")), good)
        }
    }

    func testOnlyOpenUrlMayUseTemplates() {
        XCTAssertNil(error(widget("{ type: button, label: Go, action: { open_url: \"{{ link }}\" } }")))
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { open_app: \"{{ a }}\" } }"))?.contains("without templates") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { open_path: \"{{ a }}\" } }"))?.contains("without templates") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { run_script: \"{{ a }}\" } }"))?.contains("without templates") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { run_script: ./s.sh, args: [\"{{ a }}\"] } }"))?.contains("args cannot contain templates") == true)
    }

    func testArgsAndTimeoutOnlyForScripts() {
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { refresh: true, args: [a] } }"))?.contains("only applies to run_script") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { open_app: X, timeout: 3s } }"))?.contains("only applies to run_script") == true)
        XCTAssertNotNil(error(widget("{ type: button, label: Go, action: { run_script: ./s.sh, timeout: 0s } }")))
        XCTAssertNotNil(error(widget("{ type: button, label: Go, action: { refresh: false } }")))
    }

    func testAButtonNeedsALabelOrAnAccessibleIcon() {
        XCTAssertTrue(error(widget("{ type: button, action: { refresh: true } }"))?.contains("needs a 'label' or an 'icon'") == true)
        XCTAssertTrue(error(widget("{ type: button, icon: play, action: { refresh: true } }"))?.contains("needs 'help'") == true)
        XCTAssertNil(error(widget("{ type: button, icon: play, help: Play, action: { refresh: true } }")))
    }

    func testClickThroughConflictsWithButtons() {
        let message = error(widget("{ type: button, label: Go, action: { refresh: true } }", extra: "click_through: true\n"))
        XCTAssertTrue(message?.contains("click_through must be false") == true, message ?? "")
        XCTAssertTrue(message?.contains(":") == true)
        XCTAssertNil(error(widget("{ type: button, label: Go, action: { refresh: true } }", extra: "click_through: false\n")))
        XCTAssertNil(error(widget("{ type: button, label: Go, action: { refresh: true } }")), "default is fine")
        XCTAssertNil(error("name: t\nclick_through: true\nlayout: { type: text, value: x }\n"), "no button, no conflict")
    }

    // MARK: Policy

    func testPolicyUrl() {
        XCTAssertNotNil(ActionPolicy.url("HTTPS://example.com"), "scheme case is ignored")
        XCTAssertNotNil(ActionPolicy.url("  https://example.com  "))
        for bad in ["file:///x", "", "not a url", "javascript:x", "ssh://h", "//example.com"] { XCTAssertNil(ActionPolicy.url(bad), bad) }
    }

    func testPolicyPathsAndApps() {
        XCTAssertEqual(ActionPolicy.expandHome("~", home: "/Users/u"), "/Users/u")
        XCTAssertEqual(ActionPolicy.expandHome("~/Docs", home: "/Users/u"), "/Users/u/Docs")
        XCTAssertEqual(ActionPolicy.expandHome("/etc", home: "/Users/u"), "/etc")
        XCTAssertEqual(ActionPolicy.expandHome("~other/x", home: "/Users/u"), "~other/x", "only the current user's ~")
        XCTAssertEqual(ActionPolicy.applicationCandidates("Calendar", home: "/h").first, "/Applications/Calendar.app")
        XCTAssertTrue(ActionPolicy.applicationCandidates("Calendar.app", home: "/h").contains("/System/Applications/Calendar.app"))
        XCTAssertTrue(ActionPolicy.applicationCandidates("../evil", home: "/h").isEmpty, "no path tricks")
        XCTAssertTrue(ActionPolicy.isBundleIdentifier("com.apple.iCal"))
        XCTAssertFalse(ActionPolicy.isBundleIdentifier("Calendar"))
        XCTAssertFalse(ActionPolicy.isBundleIdentifier("My App.app"))
    }

    func testResolvingTemplatesOnlyTouchesTheUrl() {
        let upper: (String) -> String = { $0.replacingOccurrences(of: "{{ id }}", with: "42") }
        XCTAssertEqual(ButtonAction.openURL("https://x/{{ id }}").resolvingTemplates(upper), .openURL("https://x/42"))
        XCTAssertEqual(ButtonAction.openApp("{{ id }}").resolvingTemplates(upper), .openApp("{{ id }}"))
        XCTAssertEqual(ButtonAction.refresh.resolvingTemplates(upper), .refresh)
    }

    // MARK: Optimistic

    func testOptimisticValuesParse() throws {
        let b = try firstButton(widget("""
        { type: button, icon: play, help: Play,
          action: { run_script: ./s.sh },
          optimistic: { playing: "{{ !playing }}", volume: 5, label: "Paused" } }
        """))
        XCTAssertEqual(b.optimistic, ["playing": "{{ !playing }}", "volume": "5", "label": "Paused"])
        XCTAssertTrue(try firstButton(widget("{ type: button, label: Go, action: { run_script: ./s.sh } }")).optimistic.isEmpty)
    }

    func testOptimisticErrors() {
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { refresh: true }, optimistic: { a: 1 } }"))?
            .contains("only applies to a run_script action") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { open_app: X }, optimistic: { a: 1 } }"))?
            .contains("only applies to a run_script action") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { run_script: ./s.sh }, optimistic: [a] }"))?
            .contains("must be a mapping") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { run_script: ./s.sh }, optimistic: { \"a.b\": 1 } }"))?
            .contains("must be a data name") == true)
        XCTAssertTrue(error(widget("{ type: button, label: Go, action: { run_script: ./s.sh }, optimistic: { a: \"{{ 1 + 2 }}\" } }"))?
            .contains("invalid template") == true)
    }

    func testOptimisticValueTypes() {
        let data = TemplateValue.object(["playing": .bool(true), "n": .number(3), "name": .string("x")])
        XCTAssertEqual(OptimisticValue.evaluate("{{ !playing }}", in: data), .bool(false))
        XCTAssertEqual(OptimisticValue.evaluate("{{ playing }}", in: data), .bool(true))
        XCTAssertEqual(OptimisticValue.evaluate("{{ n > 2 }}", in: data), .bool(true))
        XCTAssertEqual(OptimisticValue.evaluate("{{ playing ? 'on' : 'off' }}", in: data), .string("on"))
        XCTAssertEqual(OptimisticValue.evaluate("a {{ name }} b", in: data), .string("a x b"), "mixed text stays text")
        XCTAssertEqual(OptimisticValue.evaluate("true", in: data), .bool(true))
        XCTAssertEqual(OptimisticValue.evaluate("false", in: data), .bool(false))
        XCTAssertEqual(OptimisticValue.evaluate("42", in: data), .number(42))
        XCTAssertEqual(OptimisticValue.evaluate("Paused", in: data), .string("Paused"))
        XCTAssertEqual(OptimisticValue.evaluate("{{ missing }}", in: data), .null)
    }
}
