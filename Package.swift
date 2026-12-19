// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "Linden", defaultLocalization: "zh-Hans", platforms: [.macOS(.v26)],
  products: [
    .library(name: "LindenCore", targets: ["LindenCore"]),
    .executable(name: "LindenCLI", targets: ["LindenCLI"]),
    .executable(name: "Linden", targets: ["Linden"]),
  ],
  dependencies: [
    .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.6"),
    .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0"),
  ],
  targets: [
    .target(name: "LindenCore"),
    .executableTarget(name: "LindenCLI", dependencies: ["LindenCore"]),
    .executableTarget(
      name: "Linden",
      dependencies: [
        "LindenCore", .product(name: "SwiftTerm", package: "SwiftTerm"),
        .product(name: "Sparkle", package: "Sparkle"),
      ]),
    .testTarget(name: "LindenCoreTests", dependencies: ["LindenCore"]),
    .testTarget(name: "LindenAppTests", dependencies: [
      "Linden", "LindenCore", .product(name: "SwiftTerm", package: "SwiftTerm"),
    ]),
  ])
