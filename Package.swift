// swift-tools-version: 6.2
import PackageDescription

let portableTargets: [Target] = [
    .target(
        name: "VoxglassPortable",
        path: "VoxglassPortable",
        swiftSettings: [.swiftLanguageMode(.v6)]
    ),
    .testTarget(
        name: "VoxglassPortableTests",
        dependencies: ["VoxglassPortable"],
        path: "VoxglassPortableTests",
        swiftSettings: [.swiftLanguageMode(.v6)]
    )
]

// Linux deliberately resolves only portable production logic and its tests.
// Apple builds retain the full app/audio graph and also run the portable suite.
#if os(Linux)
let package = Package(
    name: "VoxglassCore",
    products: [.library(name: "VoxglassPortable", targets: ["VoxglassPortable"])],
    targets: portableTargets
)
#else
let package = Package(
    name: "VoxglassCore",
    defaultLocalization: "en",
    // SwiftPM tests execute on the macOS CI host. This does not ship or build
    // a native macOS Voxglass application; that target has been removed.
    platforms: [.iOS("26.0"), .macOS(.v14), .watchOS(.v10)],
    products: [
        .library(name: "VoxglassCore", targets: ["VoxglassCore"]),
        .library(name: "VoxglassWatchProtocol", targets: ["VoxglassWatchProtocol"]),
        .library(name: "VoxglassWatchCore", targets: ["VoxglassWatchCore"])
    ],
    dependencies: [
        // Audio-engine unification (parso-audio-engine/docs/UNIFICATION_PLAN.md).
        // Consume the published release so local and CI builds validate the same
        // immutable engine revision.
        .package(
            url: "https://github.com/johnarleyburns/parso-audio-engine.git",
            revision: "2733eb5a91e0437d1a54350f79524f1a21a12202"
        )
    ],
    targets: portableTargets + [
        .target(
            name: "VoxglassWatchProtocol",
            path: "VoxglassWatchProtocol",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "VoxglassWatchCore",
            dependencies: ["VoxglassWatchProtocol", "VoxglassPortable"],
            path: "VoxglassWatchCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "VoxglassCore",
            dependencies: [
                "VoxglassPortable", "VoxglassWatchProtocol", "VoxglassWatchCore",
                .product(name: "ParsoAudioStreaming", package: "parso-audio-engine"),
                .product(name: "ParsoAudioPlayback", package: "parso-audio-engine")
            ],
            path: "Voxglass/Core",
            exclude: ["Encoders"],
            resources: [
                .process("Resources/CuratedLists"),
                .process("Resources/Localizable.xcstrings"),
                .process("Resources/Kanripo.xcstrings")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(
            name: "collection-counts",
            dependencies: ["VoxglassCore"],
            path: "Tools/CollectionCounts"
        ),
        .executableTarget(
            name: "librivox-languages",
            dependencies: ["VoxglassCore"],
            path: "Tools/LibriVoxLanguages"
        ),
        .executableTarget(
            name: "curated-lists",
            dependencies: ["VoxglassCore"],
            path: "Tools/CuratedLists",
            exclude: [
                "creator-aliases.json",
                "extract_workbook.py",
                "gbww-works.json",
                "generate_greater_books.py",
                "great-books-source.csv",
                "greater-books-creator-aliases.json",
                "greater-books-source.csv",
                "greater-books-works.json",
                "__pycache__",
                "out",
                "probe_creator_aliases.py",
                "verified-seed.json"
            ]
        ),
        .testTarget(
            name: "VoxglassCoreTests",
            dependencies: [
                "VoxglassCore",
                "VoxglassWatchProtocol", "VoxglassWatchCore",
                .product(name: "ParsoAudioStreaming", package: "parso-audio-engine"),
                .product(name: "ParsoAudioPlayback", package: "parso-audio-engine")
            ],
            path: "VoxglassTests",
            exclude: ["Info.plist", "Performance"],
            resources: [
                .copy("Fixtures/ReplayGain"),
                .copy("Fixtures/InternetArchive"),
                .copy("Fixtures/EPUB"),
                .copy("Fixtures/PDF")
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)

#endif
