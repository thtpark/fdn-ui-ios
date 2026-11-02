// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "FoundationMobile",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [.library(name: "FoundationMobile", targets: ["FoundationMobile"])],
  dependencies: [
    .package(path: "../fdn-ui-macos"),
    .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.10.1"),
  ],
  targets: [
    .binaryTarget(name: "FoundationRuntime", path: "Artifacts/FoundationRuntime.xcframework"),
    .target(
      name: "FoundationMobile",
      dependencies: [
        "FoundationRuntime", .product(name: "FoundationCore", package: "fdn-ui-macos"),
        .product(name: "FoundationMedia", package: "fdn-ui-macos"),
        .product(name: "SwiftTerm", package: "SwiftTerm", condition: .when(platforms: [.iOS])),
      ],
      linkerSettings: [.linkedLibrary("resolv"), .linkedFramework("Security")]),
    .testTarget(
      name: "FoundationMobileTests",
      dependencies: ["FoundationMobile", .product(name: "FoundationCore", package: "fdn-ui-macos")]),
  ]
)
