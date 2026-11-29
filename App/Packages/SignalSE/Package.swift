// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "SignalSE",
    platforms: [.iOS(.v15)],
    products: [.library(name: "SignalSE", targets: ["SignalSE"])],
    targets: [
        .target(name: "SignalSE", resources: [.process("Films")])
    ]
)

