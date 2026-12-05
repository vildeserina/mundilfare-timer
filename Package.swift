// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Mundilfare",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "Mundilfare",
            path: "Mundilfare",
            exclude: ["Info.plist"]
        ),
        .testTarget(
            name: "MundilfareTests",
            dependencies: ["Mundilfare"],
            path: "MundilfareTests"
        ),
    ]
)
