// swift-tools-version: 5.9

import PackageDescription

let package = Package(
  name: "cliq_drag",
  platforms: [.macOS("12.0")],
  products: [.library(name: "cliq-drag", targets: ["cliq_drag"])],
  dependencies: [.package(name: "FlutterFramework", path: "../FlutterFramework")],
  targets: [
    .target(
      name: "cliq_drag",
      dependencies: [.product(name: "FlutterFramework", package: "FlutterFramework")]
    )
  ]
)
