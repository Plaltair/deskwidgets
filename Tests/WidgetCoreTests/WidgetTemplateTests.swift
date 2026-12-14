import XCTest
@testable import WidgetCore

final class WidgetTemplateTests: XCTestCase {
    private var folder = FileManager.default.temporaryDirectory

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dw-template-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    private func template(_ id: String) throws -> WidgetTemplate {
        try XCTUnwrap(WidgetTemplate.all.first { $0.id == id })
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path)
    }

    func testEveryExampleIsATemplate() throws {
        let examples = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Examples/widgets")
        let names = try FileManager.default.contentsOfDirectory(atPath: examples.path)
            .filter { $0.hasSuffix(".yaml") }.map { String($0.dropLast(5)) }
        XCTAssertEqual(Set(WidgetTemplate.all.map(\.id)), Set(names))
    }

    func testEveryTemplateInstallsWithItsScripts() throws {
        for template in WidgetTemplate.all {
            let definition = try template.definition()
            let file = try template.install(definition, in: folder)
            let installed = try WidgetParser.parse(file: file)
            XCTAssertEqual(installed, definition, template.id)
            for script in installed.scriptPaths {
                XCTAssertTrue(FileManager.default.isExecutableFile(atPath: file.deletingLastPathComponent().appendingPathComponent(script).path),
                              "\(template.id): \(script)")
            }
        }
        XCTAssertTrue(exists("slideshow/images/slideshow/dunes.jpg"))
    }

    func testEveryTemplateSurvivesEveryBackgroundAndSize() throws {
        let backgrounds: [WidgetCustomization.Background] =
            [.original, .darkGlass, .lightGlass, .color(try XCTUnwrap(FixedColor("#123456"))), .none]
        for template in WidgetTemplate.all {
            let definition = try template.definition()
            for background in backgrounds {
                for scale in [WidgetCustomization.scaleRange.lowerBound, 1, WidgetCustomization.scaleRange.upperBound] {
                    var customization = WidgetCustomization(for: definition)
                    customization.background = background
                    customization.scale = scale
                    let changed = customization.apply(to: definition)
                    XCTAssertEqual(try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: changed)), changed,
                                   "\(template.id) \(background) \(scale)")
                }
            }
        }
    }

    func testInstallingTwiceGivesEachItsOwnScripts() throws {
        let weather = try template("weather")
        var second = try weather.definition()
        try weather.install(second, in: folder)
        second.name = "weather2"
        let file = try weather.install(second, values: ["LOCATION": "Milan"], in: folder)
        XCTAssertEqual(try WidgetParser.parse(file: file).source?.script, "./scripts/weather.sh")
        XCTAssertTrue(exists("weather/widget.yaml"))
        XCTAssertTrue(exists("weather2/scripts/weather.sh"))
    }

    func testAReadyMadeCopyTakesAFreeName() throws {
        let clock = try template("clock")
        XCTAssertEqual(WidgetLayout.label(try clock.installCopy(in: folder, taken: [])), "clock/widget.yaml")
        let second = try clock.installCopy(in: folder, taken: ["clock-2"])
        XCTAssertEqual(WidgetLayout.label(second), "clock-3/widget.yaml")
        XCTAssertEqual(try WidgetParser.parse(file: second).name, "clock-3")
    }

    func testAButtonScriptTheUserEditedIsLeftAlone() throws {
        let scripts = folder.appendingPathComponent("now-playing/scripts")
        try FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
        let mine = scripts.appendingPathComponent("music-control.sh")
        try "#!/bin/sh\n# mine\n".write(to: mine, atomically: true, encoding: .utf8)

        let music = try template("now-playing")
        let installed = try WidgetParser.parse(file: try music.install(try music.definition(), in: folder))
        XCTAssertTrue(installed.scriptPaths.contains("./scripts/music-control-2.sh"))
        XCTAssertFalse(installed.scriptPaths.contains("./scripts/music-control.sh"))
        XCTAssertEqual(try String(contentsOf: mine, encoding: .utf8), "#!/bin/sh\n# mine\n")
    }

    func testInstallRefusesToOverwriteAWidget() throws {
        let clock = try template("clock")
        try clock.install(try clock.definition(), in: folder)
        XCTAssertThrowsError(try clock.install(try clock.definition(), in: folder)) {
            XCTAssertEqual($0 as? ScaffoldError, .alreadyExists("clock/widget.yaml"))
        }
    }

    func testABadNameOrOptionWritesNothing() throws {
        let weather = try template("weather")
        var definition = try weather.definition()
        XCTAssertThrowsError(try weather.install(definition, values: ["LOCATION": "$(id)"], in: folder))
        definition.name = "../escape"
        XCTAssertThrowsError(try weather.install(definition, in: folder))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }

    // MARK: Customization

    func testUntouchedCustomizationChangesNothing() throws {
        for template in WidgetTemplate.all {
            let definition = try template.definition()
            XCTAssertEqual(WidgetCustomization(for: definition).apply(to: definition), definition, template.id)
        }
    }

    func testDistancesAreMeasuredInwardsFromEveryAnchor() throws {
        let definition = try template("clock").definition()
        let expected: [WidgetAnchor: Offset] = [
            .topLeft: Offset(x: 10, y: 20), .topCenter: Offset(x: 0, y: 20), .topRight: Offset(x: -10, y: 20),
            .leftCenter: Offset(x: 10, y: 0), .center: .zero, .rightCenter: Offset(x: -10, y: 0),
            .bottomLeft: Offset(x: 10, y: -20), .bottomCenter: Offset(x: 0, y: -20), .bottomRight: Offset(x: -10, y: -20),
        ]
        for anchor in WidgetAnchor.allCases {
            var customization = WidgetCustomization(for: definition)
            customization.position = anchor
            customization.horizontalDistance = 10
            customization.verticalDistance = 20
            XCTAssertEqual(customization.apply(to: definition).offset, expected[anchor], anchor.rawValue)
        }
    }

    func testScaleGrowsTextAndSpacing() throws {
        let definition = WidgetDefinition(name: "a", layout: LayoutNode(
            .vstack(StackSpec(spacing: 4, children: [LayoutNode(.text(TextSpec(value: "a")))])),
            style: Style(padding: Insets(all: 10))))
        var customization = WidgetCustomization(for: definition)
        customization.scale = 2
        let changed = customization.apply(to: definition)
        XCTAssertEqual(changed.layout.style.padding, Insets(all: 20))
        guard case .vstack(let stack) = changed.layout.kind, case .text(let text) = stack.children[0].kind else {
            return XCTFail("layout changed shape")
        }
        XCTAssertEqual(stack.spacing, 8)
        XCTAssertEqual(text.font.size, 26)
    }

    func testBackgroundPicksAReadableTheme() throws {
        let definition = try template("clock").definition()
        var customization = WidgetCustomization(for: definition)
        customization.background = .color(try XCTUnwrap(FixedColor("#FFFFFF")))
        XCTAssertEqual(customization.apply(to: definition).theme, .light)
        customization.background = .color(try XCTUnwrap(FixedColor("#000000")))
        XCTAssertEqual(customization.apply(to: definition).theme, .dark)
        customization.background = .none
        XCTAssertNil(customization.apply(to: definition).layout.style.background)
    }
}
