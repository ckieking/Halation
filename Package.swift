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
            sources: [
                "FilterEngine"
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
            sources: [
                "CubeLUTParserTests.swift",
                "HalationPipelineTests.swift",
                "RenderParametersTests.swift"
            ]
        )
    ]
)
