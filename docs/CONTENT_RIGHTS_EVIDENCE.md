# Content rights evidence

Release records contain the provider-rights research for the catalog sources used by Voxglass. The app limits its remote catalog and download experience to LibriVox recordings, Project Gutenberg texts, and the direct-library providers named below; LibriVox audio is delivered through the Internet Archive's LibriVox collection.

## Evidence reviewed

- LibriVox states that its volunteer recordings are donated to the public domain: <https://librivox.org/pages/public-domain/>.
- Project Gutenberg publishes the terms applicable to each ebook and its Project Gutenberg license: <https://www.gutenberg.org/policy/license>.
- Internet Archive states that it does not guarantee an item's rights status. Voxglass therefore limits retrieval to the LibriVox collection rather than treating Internet Archive generally as a rights clearance source: <https://archivesupport.zendesk.com/hc/en-us/articles/360014759692-Rights>.
- Wolne Lektury and Liber Liber are used only through their direct-library integrations, with the licence and attribution shown on each work. Their catalogues are enabled only when Polish or Italian is selected.
- Litteratureaudio (French) is an audio-only direct library. The site's help says its recordings and translations are not public domain and, absent another licence, require prior narrator permission: <https://www.litteratureaudio.com/aide#5-2>. Voxglass therefore bundles only works that carry an explicit Creative Commons or public-domain term. The 2026-12-05 index contains **740** licensed works out of **9,907** audio posts; the **9,167** works with no licence term are excluded. The index policy is `explicit-cc-or-public-domain-only`; see `Voxglass/Core/Resources/CuratedLists/litteratureaudio-audiobooks.json` and `scripts/build_litteratureaudio_index.py`.
- Litteratureaudio's licence terms are per work (`domainepublic`, `by`, `by-sa`, `by-nd`, `by-nc`, `by-nc-sa`, `by-nc-nd`). Voxglass preserves the licence name, deed URL, narrator credit, and source page in the imported book details. NC/ND works remain subject to those restrictions; do not transcode or remix the recordings.

## Release control

Before a release, retain the dated provider pages above, verify that the app’s catalog filters still limit remote content to the stated sources, and retain any item-specific provenance or takedown records with the release record. This is evidence of the review process, not a substitute for legal advice or for territory-specific rights review.
