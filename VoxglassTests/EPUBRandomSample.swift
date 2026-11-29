import Foundation

/// A deterministic random sample of EPUB-backed Project Gutenberg titles from
/// the live mirror catalog. The accompanying `random-sample.json` records the
/// catalog revision, seed, source IDs, and checksums for provenance.
enum EPUBRandomSample {
    static let fixtures = [
        "sample-53138-jesuit-relations-v7",
        "sample-36605-sirdars-oath",
        "sample-19419-in-the-rocky-mountains",
        "sample-34150-wilsons-tales-v13",
        "sample-1820-a-wasted-day",
        "sample-23173-how-the-raven-died",
        "sample-61508-eneida-v1",
        "sample-40368-annapolis-first-classman",
        "sample-73990-nigeria-tin-fields",
        "sample-42532-the-gold-seekers"
    ]
}
