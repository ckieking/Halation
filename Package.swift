// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HalationFilterEngine",
    platforms: [
        .macOS(.v15),
        .iOS("26.0")
    ],
    products: [
        .library(
            name: "HalationFilterEngine",
            targets: ["HalationFilterEngine"]
        )
    ],
    targets: [
        .target(
            name: "HalationFilterEngine",
            path: "Halation",
            exclude: [
                "App",
                "CameraCore",
                "PhotoGallery",
                "RetroUI"
            ],
            resources: [
                .process("Resources/LUTs"),
                .process("FilterEngine/Shaders/HalationShaders.metal")
            ]
        ),
        .testTarget(
            name: "HalationFilterEngineTests",
            dependencies: ["HalationFilterEngine"],
            path: "HalationTests",
            exclude: [
                "HalationBootstrapTests.swift",
                "PermissionManagerTests.swift",
                "RetroUITests.swift",
                "CameraCoordinatorTests.swift"
            ]
        )
    ]
)
