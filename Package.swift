// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "PDFBox",
    platforms: [
        .iOS(.v13),
        .macOS(.v10_15)
    ],
    products: [
        .library(name: "PDFBox", targets: ["PDFBox"])
    ],
    targets: [
        .target(
            name: "PDFBox",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "PDFBoxTests",
            dependencies: ["PDFBox"]
        )
    ]
)
