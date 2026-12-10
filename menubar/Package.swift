// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NbaTuiMenuBar",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .executable(
            name: "NbaTuiMenuBar",
            targets: ["NbaTuiMenuBar"]
        )
    ],
    targets: [
        .executableTarget(
            name: "NbaTuiMenuBar",
            resources: [
                .copy("Resources/Logos"),
                .copy("Resources/Fonts"),
                .copy("Resources/Images")
            ]
        )
    ]
)
