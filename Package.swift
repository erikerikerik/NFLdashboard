// swift-tools-version: 5.10
import PackageDescription
let package = Package(name: "Fieldline", platforms: [.macOS(.v14)], targets: [
 .executableTarget(name: "Fieldline"),
 .testTarget(name: "FieldlineTests",dependencies:["Fieldline"])
])
