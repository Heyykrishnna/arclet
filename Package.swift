// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Arclet",
  platforms: [.macOS(.v14)],
  targets: [
    .executableTarget(name: "Arclet", resources: [.process("MediaBrandAssets")]),
    .testTarget(name: "ArcletTests", dependencies: ["Arclet"]),
  ]
)
