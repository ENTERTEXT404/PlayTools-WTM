// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "WTMPatchPolicy",
    products: [
        .library(name: "WTMPatchPolicy", targets: ["WTMPatchPolicy"])
    ],
    targets: [
        .target(
            name: "WTMPatchPolicy",
            path: "PlayTools/Controls/Backend/Action",
            exclude: ["PlayAction.swift"],
            sources: ["WTMPatchPolicy.swift"]
        ),
        .testTarget(
            name: "WTMPatchPolicyTests",
            dependencies: ["WTMPatchPolicy"],
            path: "Tests/WTMPatchPolicyTests"
        )
    ]
)
