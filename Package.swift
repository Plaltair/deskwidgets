// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DeskWidgetsKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WidgetCore", targets: ["WidgetCore"]),
        .library(name: "WidgetUI", targets: ["WidgetUI"]),
    ],
    targets: [
        .target(name: "WidgetCore"),
        .target(name: "WidgetUI", dependencies: ["WidgetCore"]),
        .testTarget(name: "WidgetCoreTests", dependencies: ["WidgetCore"]),
    ]
)
