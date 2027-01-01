#!/usr/bin/env python3
"""Build the localized Voxglass marketing pages.

The English pages remain the canonical source. This script adds the language
switcher and hreflang metadata, then renders the German homepage, privacy and
terms pages from the same structure. Add more locales by extending the maps
below; the German page is the pilot for the full 16-locale rollout.
"""

from __future__ import annotations

import html
import json
import re
import shutil
from pathlib import Path

from bs4 import BeautifulSoup, Doctype, NavigableString, Tag

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
BASE_URL = "https://johnarleyburns.github.io/parso-voxglass"
LANGUAGES = {
    "en": "/",
    "en-GB": "/en-gb/",
    "de": "/de/",
    "fr": "/fr/",
    "es": "/es/",
    "it": "/it/",
    "pt-BR": "/pt-br/",
    "nl": "/nl/",
    "ja": "/ja/",
    "zh-Hans": "/zh-hans/",
    "zh-Hant": "/zh-hant/",
    "ru": "/ru/",
    "pl": "/pl/",
    "he": "/he/",
    "fa": "/fa/",
    "fi": "/fi/",
    "el": "/el/",
}
AVAILABLE = {"en", "de"}

DE_HOME = {
    "Voxglass — Public-domain audiobooks, beautifully played": "Voxglass — Gemeinfreie Hörbücher, wunderschön gespielt",
    "Skip to content": "Zum Inhalt springen",
    "Voxglass": "Voxglass",
    "Features": "Funktionen",
    "Screenshots": "Screenshots",
    "Light mode": "Hellmodus",
    "Privacy": "Datenschutz",
    "Free on the App Store": "Kostenlos im App Store",
    "Public-domain audiobooks, beautifully played": "Gemeinfreie Hörbücher, wunderschön gespielt",
    "One hundred and seventy thousand books.": "Einhundertsiebzigtausend Bücher.",
    "170,000+ books": "170.000+ Bücher",
    "books across every library": "Bücher aus allen Bibliotheken",
    "22,000+ books": "22.000+ Bücher",
    "One quiet player.": "Ein leiser Player.",
    "Stream and download 22,000+ LibriVox audiobooks sourced through the Internet Archive. Dark mode first, with full light mode support. No account. No ads. No tracking. Just the books.": "Streame und lade 22.000+ LibriVox-Hörbücher über das Internet Archive herunter. Dunkelmodus zuerst, mit vollständiger Unterstützung für den Hellmodus. Kein Konto. Keine Werbung. Kein Tracking. Nur die Bücher.",
    "Download on the": "Laden im",
    "See the screenshots": "Screenshots ansehen",
    "Free": "Kostenlos",
    "Dark + light mode": "Dunkel- + Hellmodus",
    "No tracking": "Kein Tracking",
    "LibriVox audiobooks": "LibriVox-Hörbücher",
    "languages": "Sprachen",
    "accounts or trackers": "Konten oder Tracker",
    "no ads, no subscription": "keine Werbung, kein Abo",
    "The public-domain library": "Die gemeinfreie Bibliothek",
    "Everything LibriVox,": "Alles von LibriVox,",
    "none of the noise.": "nichts vom Lärm.",
    "Voxglass turns the LibriVox catalog into a proper audiobook player: resume anywhere, keep your place, listen offline, and take it to the car.": "Voxglass macht aus dem LibriVox-Katalog einen richtigen Hörbuch-Player: überall fortsetzen, die Stelle behalten, offline hören und mit ins Auto nehmen.",
    "170,000+ books": "170.000+ Bücher",
    "Stream or download the full LibriVox catalog of public-domain audiobooks, sourced through the Internet Archive.": "Streame oder lade den gesamten LibriVox-Katalog gemeinfreier Hörbücher über das Internet Archive herunter.",
    "Never lose your place": "Nie die Stelle verlieren",
    "Resume at the exact chapter and offset across restart, force-quit, upgrade, and even delete-and-reinstall.": "Setze an exakt derselben Kapitel- und Wiedergabeposition fort – nach Neustart, Force-Quit, Update und sogar Neuinstallation.",
    "Speed, sleep, bookmarks": "Tempo, Einschlaftimer, Lesezeichen",
    "0.5×–3.5× speed with per-book memory, a sleep timer, bookmarks with notes, and customizable skip intervals.": "0,5×–3,5× Geschwindigkeit mit Erinnerung pro Buch, Einschlaftimer, Lesezeichen mit Notizen und anpassbaren Sprungintervallen.",
    "Offline, Watch and CarPlay": "Offline, Watch und CarPlay",
    "Download books for flights, keep listening on Apple Watch, and browse your library from the dashboard.": "Lade Bücher für Flüge herunter, höre auf der Apple Watch weiter und durchstöbere deine Bibliothek im Auto.",
    "Read with AI": "Mit KI lesen",
    "Project Gutenberg, Aozora Bunko, Project Ben-Yehuda, and Kanripo books can be read alongside or aloud with AI voice, with the same library and player controls.": "Bücher von Project Gutenberg, Aozora Bunko, Project Ben-Yehuda und Kanripo können mit KI-Stimme mitgelesen oder vorgelesen werden – mit denselben Bibliotheks- und Player-Steuerungen.",
    "Private by design": "Privat by Design",
    "No account, no ads, no analytics, no Voxglass server. Your library, history and playback position stay on your device.": "Kein Konto, keine Werbung, keine Analyse, kein Voxglass-Server. Deine Bibliothek, dein Verlauf und deine Wiedergabeposition bleiben auf deinem Gerät.",
    "Made for long listening": "Gemacht für langes Hören",
    "One library. Every screen.": "Eine Bibliothek. Jeder Bildschirm.",
    "A real audiobook player for people who listen for hours, not minutes. The interface gets out of the way and the position stays honest.": "Ein echter Hörbuch-Player für Menschen, die stundenlang hören, nicht nur minutenlang. Die Oberfläche tritt zurück und die Position bleibt ehrlich.",
    "Exact chapter and offset resume across launches": "Exakte Kapitel- und Positionswiederaufnahme bei jedem Start",
    "Sleep timer, bookmarks, speed and skip controls": "Einschlaftimer, Lesezeichen, Tempo- und Sprungsteuerung",
    "Offline downloads and a local library": "Offline-Downloads und eine lokale Bibliothek",
    "Apple Watch and CarPlay companion surfaces": "Apple Watch und CarPlay als Begleiter",
    "Screenshots · Dark mode": "Screenshots · Dunkelmodus",
    "Made for the dark.": "Für das Dunkel gemacht.",
    "Voxglass is designed dark-first. The player, library and reading surfaces are tuned for low light and long listening, with": "Voxglass ist dunkel-first gestaltet. Player, Bibliothek und Leseoberflächen sind für schwaches Licht und langes Hören optimiert, mit",
    "The Art of War": "Die Leiden des jungen Werther",
    "from LibriVox on the Now Playing screen.": "von LibriVox auf dem Jetzt-läuft-Bildschirm.",
    "Dark mode is the primary appearance": "Dunkelmodus ist die Hauptdarstellung",
    "Listen": "Hören",
    "Continue listening, your reading and recommendations.": "Weiterhören und Empfehlungen.",
    "Continue listening and recommendations.": "Weiterhören und Empfehlungen.",
    "Now Playing": "Jetzt läuft",
    "Now Playing · The Art of War": "Jetzt läuft · Die Leiden des jungen Werther",
    "Cover, chapter, scrubber and transport.": "Cover, Kapitel, Fortschrittsbalken und Steuerung.",
    "My Books": "Meine Bücher",
    "Your library, progress and offline copies.": "Deine Bibliothek, Fortschritt und Offline-Kopien.",
    "Find": "Finden",
    "Search your books and every catalog at once, or browse one catalog.": "Durchsuche deine Bücher und alle Kataloge auf einmal oder stöbere in einem Katalog.",
    "Settings": "Einstellungen",
    "Playback, library, languages and privacy.": "Wiedergabe, Bibliothek, Sprachen und Datenschutz.",
    "Support": "Unterstützen",
    "Optional one-time support; every feature is free.": "Optionale einmalige Unterstützung; jede Funktion ist kostenlos.",
    "Light and dark mode": "Hell- und Dunkelmodus",
    "Same app. Lighter room.": "Dieselbe App. Hellerer Raum.",
    "Voxglass supports both light and dark mode. It follows your iPhone or iPad’s system appearance automatically, so the player, library, search and settings all switch with your device.": "Voxglass unterstützt Hell- und Dunkelmodus. Die App folgt automatisch der Systemdarstellung deines iPhone oder iPad, sodass Player, Bibliothek, Suche und Einstellungen mit deinem Gerät wechseln.",
    "Dark mode first": "Dunkelmodus zuerst",
    "Full light mode support": "Vollständige Hellmodus-Unterstützung",
    "Built for the whole book": "Für das ganze Buch gemacht",
    "Long listening, handled.": "Langes Hören, gemeistert.",
    "Resume, sleep timer, bookmarks, speed, offline downloads, EQ, volume normalization and skip silence.": "Fortsetzen, Einschlaftimer, Lesezeichen, Tempo, Offline-Downloads, EQ, Lautstärkenormalisierung und Stille überspringen.",
    "Sleep timer": "Einschlaftimer",
    "Bookmarks": "Lesezeichen",
    "Offline": "Offline",
    "Apple Watch": "Apple Watch",
    "Beyond the phone": "Über das Telefon hinaus",
    "Your books follow you.": "Deine Bücher folgen dir.",
    "Download books and keep listening from your wrist, with playback controls and position sync.": "Lade Bücher herunter und höre auf deinem Handgelenk weiter – mit Wiedergabesteuerung und Positionssynchronisierung.",
    "Browse, resume and play from the dashboard — no phone handling required.": "Durchstöbere, setze fort und spiele direkt vom Dashboard ab – ohne das Telefon in die Hand zu nehmen.",
    "The interface follows your iPhone, and the library filter covers every language in the LibriVox collection.": "Die Oberfläche folgt deinem iPhone, und der Bibliotheksfilter deckt jede Sprache der LibriVox-Sammlung ab.",
    "Privacy by architecture": "Datenschutz durch Architektur",
    "Nothing you listen to leaves your device.": "Nichts, was du hörst, verlässt dein Gerät.",
    "No account. No ads. No analytics. No Voxglass server. Your library, bookmarks, favorites, playback position and history stay on your device.": "Kein Konto. Keine Werbung. Keine Analyse. Kein Voxglass-Server. Deine Bibliothek, Lesezeichen, Favoriten, Wiedergabeposition und dein Verlauf bleiben auf deinem Gerät.",
    "Voxglass contacts LibriVox, Project Gutenberg and the Internet Archive only when you search or choose something to play or download.": "Voxglass kontaktiert LibriVox, Project Gutenberg und das Internet Archive nur, wenn du suchst oder Inhalte zum Abspielen oder Herunterladen auswählst.",
    "Privacy Policy": "Datenschutzerklärung",
    "Terms of Service": "Nutzungsbedingungen",
    "accounts": "Konten",
    "trackers": "Tracker",
    "Voxglass servers": "Voxglass-Server",
    "no ads or subscription": "keine Werbung oder Abos",
    "Public-domain audiobooks, beautifully played.": "Gemeinfreie Hörbücher, wunderschön gespielt.",
    "Terms": "Bedingungen",
    "Source": "Quellcode",
    "© 2026 Parso Consulting. Voxglass is open source under GPLv3 with an App Store exception.": "© 2026 Parso Consulting. Voxglass ist Open Source unter GPLv3 mit einer App-Store-Ausnahme.",
    "Made for iPhone, iPad, Apple Watch and CarPlay.": "Gemacht für iPhone, iPad, Apple Watch und CarPlay.",
    # Meta and accessibility strings
    "Stream and download 22,000+ LibriVox audiobooks sourced through the Internet Archive. Dark-mode first with full light mode support. No account, no ads, no tracking. On iPhone, iPad, Apple Watch and CarPlay.": "Streame und lade 22.000+ LibriVox-Hörbücher über das Internet Archive herunter. Dunkelmodus zuerst mit vollständiger Hellmodus-Unterstützung. Kein Konto, keine Werbung, kein Tracking. Auf iPhone, iPad, Apple Watch und CarPlay.",
    "22,000+ LibriVox audiobooks, a quiet player, dark mode first with full light mode support, and no account or tracking. Free on the App Store.": "22.000+ LibriVox-Hörbücher, ein leiser Player, Dunkelmodus zuerst mit vollständiger Hellmodus-Unterstützung und kein Konto oder Tracking. Kostenlos im App Store.",
    "Voxglass home": "Voxglass-Startseite",
    "Primary": "Hauptnavigation",
    "At a glance": "Auf einen Blick",
    "Voxglass at a glance": "Voxglass auf einen Blick",
    "Voxglass on iPad in dark mode showing Continue Listening, reading stats and recommendations": "Voxglass auf dem iPad im Dunkelmodus mit Weiterhören, Lesestatistik und Empfehlungen",
    "Voxglass dark mode screenshots": "Voxglass-Screenshots im Dunkelmodus",
    "Voxglass Listen tab in dark mode with Continue Listening and recommended books": "Voxglass-Tab „Hören“ im Dunkelmodus mit Weiterhören und empfohlenen Büchern",
    "Voxglass Now Playing in dark mode showing The Art of War by Sun Tzu": "Voxglass „Jetzt läuft“ im Dunkelmodus mit Die Leiden des jungen Werther von Johann Wolfgang von Goethe",
    "Voxglass My Books library in dark mode with progress": "Voxglass „Meine Bücher“ im Dunkelmodus mit Fortschritt",
    "Voxglass Find search in dark mode across LibriVox and Project Gutenberg": "Voxglass „Finden“ im Dunkelmodus mit Suche über LibriVox und Project Gutenberg",
    "Voxglass settings in dark mode for playback, library and languages": "Voxglass-Einstellungen im Dunkelmodus für Wiedergabe, Bibliothek und Sprachen",
    "Voxglass optional contribution screen in dark mode": "Voxglass-Unterstützungsbildschirm im Dunkelmodus",
    "Voxglass light mode screenshots": "Voxglass-Screenshots im Hellmodus",
    "Voxglass Listen tab in light mode with Continue Listening and recommended books": "Voxglass-Tab „Hören“ im Hellmodus mit Weiterhören und empfohlenen Büchern",
    "Voxglass Now Playing in light mode showing The Art of War by Sun Tzu": "Voxglass „Jetzt läuft“ im Hellmodus mit Die Leiden des jungen Werther von Johann Wolfgang von Goethe",
    "Voxglass My Books library in light mode with progress": "Voxglass „Meine Bücher“ im Hellmodus mit Fortschritt",
    "Voxglass Find search in light mode across LibriVox and Project Gutenberg": "Voxglass „Finden“ im Hellmodus mit Suche über LibriVox und Project Gutenberg",
    "Playback features": "Wiedergabefunktionen",
    "Voxglass playing an audiobook on Apple Watch": "Voxglass spielt ein Hörbuch auf der Apple Watch ab",
    "Voxglass on CarPlay with Continue and Library": "Voxglass auf CarPlay mit Weiterhören und Bibliothek",
    "Privacy at a glance": "Datenschutz auf einen Blick",
    "Footer": "Fußzeile",
    "173,201 works.": "173.201 Werke.",
    "works and editions across every library": "Werke und Editionen in allen Bibliotheken",
    "Every library,": "Jede Bibliothek,",
    "Voxglass turns public-domain libraries into a proper audiobook player: resume anywhere, keep your place, listen offline, and take it to the car.": "Voxglass verwandelt gemeinfreie Bibliotheken in einen echten Hörbuch-Player: Sie können überall weitermachen, Ihren Platz behalten, offline zuhören und es mit ins Auto nehmen.",
    "173,201 works": "173.201 Werke",
    "Stream or download from LibriVox, Project Gutenberg, and every direct library, sourced from the original public-domain catalogs.": "Streamen oder herunterladen von LibriVox, Project Gutenberg und jeder direkten Bibliothek, bezogen auf die ursprünglichen Public-Domain-Kataloge.",
    "15 languages": "15 Sprachen",
    "The interface follows your iPhone, and the library filter covers the app’s 15 featured languages.": "Die Benutzeroberfläche folgt Ihrem iPhone und der Bibliotheksfilter deckt die 15 vorgestellten Sprachen der App ab.",
    "Bring your own book": "Bring dein eigenes Buch mit",
    "Your shelf. Your files.": "Dein Regal. Deine Dateien.",
    "Add your own audiobook from an MP3, M4A, or other audio file. Voxglass keeps the file where it is and never uploads it.": "Füge dein eigenes Hörbuch aus einer MP3-, M4A- oder anderen Audiodatei hinzu. Voxglass behält die Datei dort, wo sie ist, und lädt sie niemals hoch.",
    "Your own audio — one file for the whole book, with an optional cover image.": "Dein eigenes Audio – eine Datei für das gesamte Buch, optional mit einem Coverbild.",
    "Chapter tracking — add a .txt file naming each chapter and its start time.": "Kapitelverfolgung – füge eine .txt-Datei hinzu, die jedes Kapitel und seine Startzeit benennt.",
    "PDFs and EPUBs — import a text-based PDF or EPUB and read it aloud with AI.": "PDFs und EPUBs – importiere ein textbasiertes PDF oder EPUB und lass es dir mit KI vorlesen.",
    "Add Audiobook in dark mode: local folder, chapter text file, and PDF/EPUB import.": "Hörbuch im Dunkelmodus hinzufügen: lokaler Ordner, Kapiteltextdatei und PDF/EPUB-Import.",
    "Every source, every language": "Jede Quelle, jede Sprache",
    "Where the books come from.": "Woher die Bücher kommen.",
    "Voxglass searches and streams from these public-domain and open-license libraries. Every source name links to the original catalog.": "Voxglass durchsucht und streamt aus diesen Public-Domain- und Open-License-Bibliotheken. Jeder Quellenname verweist auf den Originalkatalog.",
    "What you get": "Was du bekommst",
    "Text (EPUB)": "Text (EPUB)",
    "LibriVox audio hosting; direct item import": "LibriVox-Audiohosting; direkter Artikelimport",
    "Many languages": "Viele Sprachen",
    "Audiobooks + text": "Hörbücher + Text",
    "Text": "Text",
    "Audio": "Audio",
    "50 languages": "50 Sprachen",
    "68 languages": "68 Sprachen",
    "Stream and download 173,201 works and editions from LibriVox, Project Gutenberg, and every direct library. Dark mode first with full light mode support. No account, no ads, no tracking. On iPhone, iPad, Apple Watch and CarPlay.": "Streamen und laden Sie 173.201 Werke und Ausgaben von LibriVox, Project Gutenberg und jeder direkten Bibliothek herunter. Zuerst der Dunkelmodus mit vollständiger Unterstützung des Hellmodus. Kein Konto, keine Werbung, kein Tracking. Auf iPhone, iPad, Apple Watch und CarPlay.",
    "173,201 works and editions from LibriVox, Project Gutenberg, and every direct library. A quiet player, dark mode first, and no account or tracking. Free on the App Store.": "173.201 Werke und Ausgaben von LibriVox, Project Gutenberg und jeder direkten Bibliothek. Ein leiser Player, zuerst der Dunkelmodus und kein Konto oder Tracking. Kostenlos im App Store.",
    "Stream and download from LibriVox, Project Gutenberg, Litteratureaudio, Liber Liber, Wolne Lektury, Aozora Bunko, Project Ben-Yehuda, Kanripo, Ganjoor, and Perseus/First1KGreek. Dark mode first, with full light mode support. No account. No ads. No tracking.": "Streamen und herunterladen von LibriVox, Project Gutenberg, Litteratureaudio, Liber Liber, Wolne Lektury, Aozora Bunko, Project Ben-Yehuda, Kanripo, Ganjoor und Perseus/First1KGreek. Zuerst der Dunkelmodus, mit vollständiger Unterstützung des Hellmodus. Kein Konto. Keine Werbung. Keine Nachverfolgung.",
    "Provider": "Anbieter",
    "Languages": "Sprachen",
    "Audiobooks": "Hörbücher",
    "Logos and names are trademarks of their respective projects. Links open the original catalogs.": "Logos und Namen sind Marken ihrer jeweiligen Projekte. Die Links öffnen die Originalkataloge.",
    "Download books to your watch and keep listening with no iPhone nearby — playback, position and controls stay on your wrist.": "Lade Bücher auf deine Uhr und höre ohne iPhone in der Nähe weiter – Wiedergabe, Position und Bedienelemente bleiben an deinem Handgelenk.",
    "Standalone Watch": "Eigenständige Watch",
    "49 languages": "49 Sprachen",
}

DE_PRIVACY = {
    "Privacy Policy — Voxglass": "Datenschutzerklärung — Voxglass",
    "Voxglass's privacy policy: no account, no ads, no analytics, no tracking, and no Voxglass server.": "Die Datenschutzerklärung von Voxglass: kein Konto, keine Werbung, keine Analyse, kein Tracking und kein Voxglass-Server.",
    "Site": "Website",
    "Home": "Start",
    "Privacy": "Datenschutz",
    "Terms": "Bedingungen",
    "Privacy Policy": "Datenschutzerklärung",
    "Voxglass (bundle id": "Voxglass (Bundle-ID",
    ")": ")",
    "Voxglass has no app accounts, advertising, analytics, or tracking. We do not sell or share your personal data.": "Voxglass hat keine App-Konten, keine Werbung, keine Analyse und kein Tracking. Wir verkaufen oder teilen deine persönlichen Daten nicht.",
    "Your library": "Deine Bibliothek",
    "Your library, listening history, bookmarks, favorites, playback position, imported files, and cache are stored locally on your device. Voxglass does not operate an account service, and your library is not uploaded to Voxglass or any third party.": "Deine Bibliothek, dein Hörverlauf, Lesezeichen, Favoriten, Wiedergabeposition, importierte Dateien und der Cache werden lokal auf deinem Gerät gespeichert. Voxglass betreibt keinen Kontodienst und deine Bibliothek wird nicht zu Voxglass oder Dritten hochgeladen.",
    "Network access": "Netzwerkzugriff",
    "Voxglass contacts LibriVox, Project Gutenberg, and Internet Archive only when you search their catalogs or choose content to download or play. Internet Archive serves the LibriVox audio and associated artwork. These providers receive the ordinary network information necessary to answer your request, such as your IP address and request details, under their own privacy policies.": "Voxglass kontaktiert LibriVox, Project Gutenberg und das Internet Archive nur, wenn du deren Kataloge durchsuchst oder Inhalte zum Herunterladen oder Abspielen auswählst. Das Internet Archive liefert die LibriVox-Audiodateien und zugehörige Cover. Diese Anbieter erhalten die üblichen Netzwerkinformationen, die zur Beantwortung deiner Anfrage nötig sind, etwa deine IP-Adresse und Anfragedetails, gemäß ihren eigenen Datenschutzrichtlinien.",
    "When Polish is enabled, Voxglass also contacts Wolne Lektury for native Polish audio and EPUB text. Wolne Lektury receives the same ordinary network information described above.": "Wenn Polnisch aktiviert ist, kontaktiert Voxglass außerdem Wolne Lektury für native polnische Hörbücher und EPUB-Texte. Wolne Lektury erhält dieselben oben beschriebenen gewöhnlichen Netzwerkinformationen.",
    "Direct libraries: When Polish is enabled, Voxglass also contacts Wolne Lektury; when Italian is enabled, it also contacts Liber Liber for native Italian audio and EPUB text; when French is enabled, it also contacts Litteratureaudio (litteratureaudio.com), operated by Des Livres à Lire et à Entendre, for native French audio recordings; when Japanese is enabled, it also contacts Aozora Bunko for public-domain Japanese text; when Hebrew is enabled, it also contacts Project Ben-Yehuda for rights-vetted Hebrew text. These providers receive the same ordinary network information described above. Kanripo is provided by Kanseki Repository on GitHub; when you preview or import a Kanripo work, GitHub receives the ordinary network information described above. When Persian is enabled, Voxglass uses published Ganjoor recitations from api.ganjoor.net and i.ganjoor.net; reciters permit free reuse with attribution. When Latin or Ancient Greek is enabled, Voxglass uses CC BY-SA editions from Perseus and First1KGreek on GitHub, which receive the ordinary network information described above.": "Direkte Bibliotheken: Wenn Polnisch aktiviert ist, kontaktiert Voxglass außerdem Wolne Lektury; wenn Italienisch aktiviert ist, außerdem Liber Liber für native italienische Hörbücher und EPUB-Texte; wenn Französisch aktiviert ist, außerdem Litteratureaudio (litteratureaudio.com), betrieben von Des Livres à Lire et à Entendre, für native französische Hörbücher; wenn Japanisch aktiviert ist, außerdem Aozora Bunko für gemeinfreie japanische Texte; wenn Hebräisch aktiviert ist, außerdem Project Ben-Yehuda für geprüfte hebräische Texte. Kanripo wird von Kanseki Repository auf GitHub bereitgestellt; wenn du ein Kanripo-Werk vorzeigst oder importierst, erhält GitHub die oben beschriebenen gewöhnlichen Netzwerkinformationen. Wenn Persisch aktiviert ist, nutzt Voxglass veröffentlichte Ganjoor-Rezitationen von api.ganjoor.net und i.ganjoor.net; die Rezitatoren erlauben die freie Nutzung mit Namensnennung. Wenn Latein oder Altgriechisch aktiviert ist, nutzt Voxglass CC-BY-SA-Ausgaben von Perseus und First1KGreek auf GitHub, die die oben beschriebenen gewöhnlichen Netzwerkinformationen erhalten.",
    "Voxglass also uses Apple-provided services such as StoreKit and the App Store. Apple's own terms and privacy policy govern those services.": "Voxglass nutzt außerdem von Apple bereitgestellte Dienste wie StoreKit und den App Store. Für diese Dienste gelten Apples eigene Bedingungen und Datenschutzrichtlinie.",
    "Retention and your choices": "Aufbewahrung und deine Wahlmöglichkeiten",
    "Local data remains on your device until you delete it, remove the app, or clear the relevant content. To remove your data, delete the relevant library items or remove the app from your device.": "Lokale Daten bleiben auf deinem Gerät, bis du sie löschst, die App entfernst oder die entsprechenden Inhalte bereinigst. Um deine Daten zu entfernen, lösche die entsprechenden Bibliothekseinträge oder entferne die App von deinem Gerät.",
    "No ads, no analytics, no tracking": "Keine Werbung, keine Analyse, kein Tracking",
    "Voxglass contains no advertising SDKs, no analytics SDKs, and no tracking of any kind. It uses only Apple-provided frameworks for the features that need them.": "Voxglass enthält keine Werbe-SDKs, keine Analyse-SDKs und kein Tracking jeglicher Art. Es nutzt nur von Apple bereitgestellte Frameworks für die Funktionen, die sie benötigen.",
    "Beta testing (TestFlight)": "Beta-Tests (TestFlight)",
    "If you test Voxglass through Apple's TestFlight and choose to share crash reports with developers (an iOS setting you control), Apple may pass us a sanitized crash log so we can fix the bug. This is Apple's own standard TestFlight feature — Voxglass includes no separate analytics or crash-reporting code of its own, and this only applies during beta testing, never to the released App Store app.": "Wenn du Voxglass über Apples TestFlight testest und dich entscheidest, Absturzberichte mit Entwicklern zu teilen (eine iOS-Einstellung, die du kontrollierst), kann Apple uns einen bereinigten Absturzbericht weiterleiten, damit wir den Fehler beheben können. Dies ist Apples eigene Standard-TestFlight-Funktion – Voxglass enthält keinen eigenen Analyse- oder Absturzberichtscode, und dies gilt nur während Beta-Tests, niemals für die veröffentlichte App im App Store.",
    "Children's privacy": "Datenschutz von Kindern",
    "Voxglass does not knowingly collect personal information from anyone, including children under 13, because it does not collect personal information from anyone.": "Voxglass sammelt wissentlich keine personenbezogenen Daten von irgendjemandem, auch nicht von Kindern unter 13 Jahren, da es von niemandem personenbezogene Daten sammelt.",
    "Open source": "Open Source",
    "Voxglass's complete source code is public, under the GNU General Public License v3.0 or later with its own App Store distribution exception (see the LICENSE file), at": "Der vollständige Quellcode von Voxglass ist öffentlich, unter der GNU General Public License v3.0 oder später mit einer eigenen App-Store-Vertriebsausnahme (siehe LICENSE-Datei), unter",
    "Changes to this policy": "Änderungen dieser Richtlinie",
    "If this policy changes, the \"Last updated\" date above will change and the new version will be posted both here and in the app.": "Wenn sich diese Richtlinie ändert, ändert sich das oben genannte Datum „Zuletzt aktualisiert“ und die neue Version wird sowohl hier als auch in der App veröffentlicht.",
    "Questions about this policy:": "Fragen zu dieser Richtlinie:",
    "Support": "Support",
    ") · Parso Consulting · Last updated December 2, 2026": ") · Parso Consulting · Zuletzt aktualisiert am 2. Dezember 2026",
}

DE_TERMS = {
    "Terms of Service — Voxglass": "Nutzungsbedingungen — Voxglass",
    "Terms of Service for Voxglass, a privacy-first audiobook player for the public-domain LibriVox catalog.": "Nutzungsbedingungen für Voxglass, einen datenschutzfreundlichen Hörbuch-Player für den gemeinfreien LibriVox-Katalog.",
    "Site": "Website",
    "Home": "Start",
    "Privacy": "Datenschutz",
    "Terms": "Bedingungen",
    "Terms of Service": "Nutzungsbedingungen",
    "Voxglass (bundle id": "Voxglass (Bundle-ID",
    "These terms govern your use of Voxglass and this website. By using the app, you agree to them.": "Diese Bedingungen regeln deine Nutzung von Voxglass und dieser Website. Durch die Nutzung der App stimmst du ihnen zu.",
    "What Voxglass is": "Was Voxglass ist",
    "Voxglass is a free audiobook player for iPhone, iPad, Apple Watch and CarPlay. It helps you find, stream and download public-domain audiobooks from the LibriVox catalog, sourced through the Internet Archive, and read-along books from Project Gutenberg.": "Voxglass ist ein kostenloser Hörbuch-Player für iPhone, iPad, Apple Watch und CarPlay. Er hilft dir, gemeinfreie Hörbücher aus dem LibriVox-Katalog über das Internet Archive zu finden, zu streamen und herunterzuladen sowie Bücher von Project Gutenberg mitzulesen.",
    "Open-source license": "Open-Source-Lizenz",
    "Voxglass is free, open-source software licensed under the GNU General Public License v3.0 or later with its own App Store distribution exception. That license governs copying, modification, and distribution of the software. Nothing in these terms limits rights you have under that license.": "Voxglass ist kostenlose Open-Source-Software, lizenziert unter der GNU General Public License v3.0 oder später mit einer eigenen App-Store-Vertriebsausnahme. Diese Lizenz regelt das Kopieren, Ändern und Verteilen der Software. Nichts in diesen Bedingungen beschränkt deine Rechte aus dieser Lizenz.",
    "Public-domain content": "Gemeinfreie Inhalte",
    "Voxglass provides access to audiobooks and text from public-domain sources, including LibriVox, Internet Archive, and Project Gutenberg. Those works are not owned by Voxglass. Their availability and metadata are controlled by the underlying catalogs. Voxglass does not claim ownership of the recordings, books, or artwork.": "Voxglass bietet Zugang zu Hörbüchern und Texten aus gemeinfreien Quellen, darunter LibriVox, Internet Archive und Project Gutenberg. Diese Werke sind nicht Eigentum von Voxglass. Ihre Verfügbarkeit und Metadaten werden von den zugrunde liegenden Katalogen kontrolliert. Voxglass beansprucht kein Eigentum an den Aufnahmen, Büchern oder Coverbildern.",
    "Your library": "Deine Bibliothek",
    "Your library, listening history, bookmarks, favorites, playback position, imported files, and cache are stored locally on your device. Voxglass does not operate an account service or a server that stores your library. You are responsible for managing your own downloads and backups.": "Deine Bibliothek, dein Hörverlauf, Lesezeichen, Favoriten, Wiedergabeposition, importierte Dateien und der Cache werden lokal auf deinem Gerät gespeichert. Voxglass betreibt keinen Kontodienst und keinen Server, der deine Bibliothek speichert. Du bist für die Verwaltung deiner Downloads und Backups selbst verantwortlich.",
    "Apple services and purchases": "Apple-Dienste und Käufe",
    "Voxglass uses Apple-provided frameworks and the App Store. Apple's own terms and privacy policy govern those services. If you choose the optional one-time contribution, Apple processes the transaction and its terms apply. The contribution unlocks nothing; every feature is already free.": "Voxglass nutzt von Apple bereitgestellte Frameworks und den App Store. Für diese Dienste gelten Apples eigene Bedingungen und Datenschutzrichtlinie. Wenn du die optionale einmalige Unterstützung wählst, verarbeitet Apple die Transaktion und es gelten Apples Bedingungen. Die Unterstützung schaltet nichts frei; jede Funktion ist bereits kostenlos.",
    "Acceptable use": "Zulässige Nutzung",
    "Do not use Voxglass to violate the law or the rights of others, or to access content you are not authorized to access. Respect the public-domain status and attribution requirements of the underlying catalogs.": "Nutze Voxglass nicht, um gegen Gesetze oder Rechte anderer zu verstoßen oder auf Inhalte zuzugreifen, für die du nicht autorisiert bist. Respektiere den Gemeinfreiheitsstatus und die Namensnennungsanforderungen der zugrunde liegenden Kataloge.",
    "No warranty": "Keine Gewährleistung",
    "Voxglass is provided \"as is\" and \"as available\", without warranties of any kind, express or implied, to the maximum extent permitted by law. The authors are not liable for any loss or damage arising from your use of the app or this website.": "Voxglass wird „wie besehen“ und „wie verfügbar“ bereitgestellt, ohne Gewährleistungen jeglicher Art, ausdrücklich oder stillschweigend, soweit gesetzlich zulässig. Die Autoren haften nicht für Verluste oder Schäden, die aus deiner Nutzung der App oder dieser Website entstehen.",
    "Privacy": "Datenschutz",
    "See the": "Siehe die",
    "Privacy Policy": "Datenschutzerklärung",
    "for a plain-language explanation of what stays on your device and which catalog providers Voxglass contacts.": "für eine verständliche Erklärung, was auf deinem Gerät bleibt und welche Katalog-Anbieter Voxglass kontaktiert.",
    "Changes to these terms": "Änderungen dieser Bedingungen",
    "We may update these terms. The current version will always be posted at this URL, with a new \"Last updated\" date.": "Wir können diese Bedingungen aktualisieren. Die aktuelle Version wird immer unter dieser URL mit einem neuen Datum „Zuletzt aktualisiert“ veröffentlicht.",
    "Questions about these terms:": "Fragen zu diesen Bedingungen:",
    "Support": "Support",
    ") · Parso Consulting · Last updated December 2, 2026": ") · Parso Consulting · Zuletzt aktualisiert am 2. Dezember 2026",
}

LANG_JS = """(function () {
  var BASE = '/parso-voxglass';
  var PATHS = {
    'en': '/', 'en-GB': '/en-gb/', 'de': '/de/', 'fr': '/fr/', 'es': '/es/',
    'it': '/it/', 'pt-BR': '/pt-br/', 'nl': '/nl/', 'ja': '/ja/',
    'zh-Hans': '/zh-hans/', 'zh-Hant': '/zh-hant/', 'ru': '/ru/', 'pl': '/pl/',
    'he': '/he/', 'fi': '/fi/', 'el': '/el/'
  };
  var AVAILABLE = __AVAILABLE__;

  function normalize(tag) {
    if (!tag) return null;
    var value = String(tag).replace('_', '-').toLowerCase();
    if (value === 'en-gb') return 'en-GB';
    if (value.indexOf('zh-hant') === 0 || value === 'zh-tw' || value === 'zh-hk') return 'zh-Hant';
    if (value.indexOf('zh') === 0) return 'zh-Hans';
    if (value.indexOf('pt') === 0) return 'pt-BR';
    if (value.indexOf('de') === 0) return 'de';
    if (value.indexOf('fr') === 0) return 'fr';
    if (value.indexOf('es') === 0) return 'es';
    if (value.indexOf('it') === 0) return 'it';
    if (value.indexOf('nl') === 0) return 'nl';
    if (value.indexOf('ja') === 0) return 'ja';
    if (value.indexOf('ru') === 0) return 'ru';
    if (value.indexOf('pl') === 0) return 'pl';
    if (value.indexOf('he') === 0 || value.indexOf('iw') === 0) return 'he';
    if (value.indexOf('fi') === 0) return 'fi';
    if (value.indexOf('el') === 0) return 'el';
    if (value.indexOf('en') === 0) return 'en';
    return null;
  }

  function storedLanguage() {
    try { return localStorage.getItem('voxglass.lang'); } catch (error) { return null; }
  }

  var path = location.pathname.replace(/\\/index\\.html$/, '').replace(/\\/+$/, '');
  var isRoot = path === BASE || path === BASE + '/index.html';
  var stored = storedLanguage();
  if (isRoot && !stored) {
    var candidates = navigator.languages || [navigator.language || 'en'];
    for (var i = 0; i < candidates.length; i++) {
      var match = normalize(candidates[i]);
      if (match && AVAILABLE[match] && match !== 'en') {
        try { localStorage.setItem('voxglass.lang', match); } catch (error) {}
        location.replace(BASE + PATHS[match]);
        return;
      }
    }
    try { localStorage.setItem('voxglass.lang', 'en'); } catch (error) {}
  }

  document.querySelectorAll('[data-lang]').forEach(function (link) {
    link.addEventListener('click', function () {
      try { localStorage.setItem('voxglass.lang', link.getAttribute('data-lang')); } catch (error) {}
    });
  });

  document.querySelectorAll('.lang-select').forEach(function (select) {
    select.addEventListener('change', function () {
      var option = select.options[select.selectedIndex];
      var language = option ? option.getAttribute('data-lang') : select.getAttribute('data-lang');
      try { localStorage.setItem('voxglass.lang', language); } catch (error) {}
      location.href = select.value;
    });
  });
})();
"""


LANGUAGE_PATHS = {
    "en": "/",
    "en-GB": "/en-gb/",
    "de": "/de/",
    "fr": "/fr/",
    "es": "/es/",
    "it": "/it/",
    "pt-BR": "/pt-br/",
    "nl": "/nl/",
    "pl": "/pl/",
    "fi": "/fi/",
    "ja": "/ja/",
    "zh-Hans": "/zh-hans/",
    "zh-Hant": "/zh-hant/",
    "ru": "/ru/",
    "he": "/he/",
    "fa": "/fa/",
    "el": "/el/",
}

LANGUAGE_LABELS = {
    "en": "English (US)",
    "en-GB": "English (UK)",
    "de": "Deutsch",
    "fr": "Français",
    "es": "Español",
    "it": "Italiano",
    "pt-BR": "Português (Brasil)",
    "nl": "Nederlands",
    "pl": "Polski",
    "fi": "Suomi",
    "ja": "日本語",
    "he": "עברית",
    "fa": "فارسی",
    "zh-Hans": "简体中文",
    "zh-Hant": "繁體中文",
}

BOOK_TITLES = {
    "en": "The Art of War",
    "en-GB": "The Art of War",
    "de": "Die Leiden des jungen Werther",
    "fr": "Fables de La Fontaine, livre 01",
    "es": "Don Quijote, Volume 1",
    "it": "Le avventure di Pinocchio",
    "pt-BR": "Amor de Perdição",
    "nl": "Groote Verwachtingen",
    "pl": "Antymonachomachia",
    "fi": "Helsinkiin",
    "ja": "坊っちゃん",
    "he": "חצי-נחמה",
    "fa": "دیوان حافظ",
    "zh-Hans": "《孙子兵法》",
    "zh-Hant": "《孫子兵法》",
}

LEGAL_NOTE = {
    "de": "Dies ist eine Übersetzung zur Information. Die englische Fassung ist maßgeblich.",
    "fr": "Cette traduction est fournie à titre indicatif. La version anglaise fait foi.",
    "es": "Esta traducción es solo informativa. La versión en inglés es la que prevalece.",
    "it": "Questa traduzione è fornita solo a scopo informativo. Prevale la versione inglese.",
    "pt-BR": "Esta tradução é apenas informativa. A versão em inglês prevalece.",
    "nl": "Deze vertaling is alleen ter informatie. De Engelse versie is leidend.",
    "pl": "To tłumaczenie ma charakter informacyjny. Wiążąca jest wersja angielska.",
    "fi": "Tämä käännös on vain tiedoksi. Englanninkielinen versio on ratkaiseva.",
    "ja": "この翻訳は参考情報です。英語版が正式です。",
    "he": "תרגום זה נועד לנוחות בלבד; הנוסח המחייב הוא הנוסח האנגלי.",
    "fa": "این ترجمه فقط برای اطلاع است. نسخه انگلیسی معتبر است.",
    "zh-Hans": "本文仅为方便阅读提供翻译，以英文版本为准。",
    "zh-Hant": "本文僅為方便閱讀提供翻譯，以英文版本為準。",
}

UK_SPELLINGS = {
    "personalized": "personalised",
    "personalize": "personalise",
    "customizable": "customisable",
    "normalization": "normalisation",
    "recognize": "recognise",
    "organized": "organised",
    "organization": "organisation",
    "color": "colour",
    "center": "centre",
    "favorite": "favourite",
    "favorites": "favourites",
    "behavior": "behaviour",
    "license": "licence",
    "optimize": "optimise",
}


def load_translations(locale: str) -> dict[str, dict[str, str]]:
    if locale == "de":
        return {"home": DE_HOME, "privacy": DE_PRIVACY, "terms": DE_TERMS}
    path = ROOT / "marketing" / "site-i18n" / f"{locale}.json"
    if not path.exists():
        return {"home": {}, "privacy": {}, "terms": {}}
    return json.loads(path.read_text(encoding="utf-8"))


LOCALE_TRANSLATIONS = {
    locale: load_translations(locale)
    for locale in ("de", "fr", "es", "it", "pt-BR", "nl", "pl", "fi", "ja", "he", "fa", "zh-Hans", "zh-Hant")
}
def available_locales() -> tuple[str, ...]:
    locales = ["en"]
    for locale in ("en-GB", "de", "fr", "es", "it", "pt-BR", "nl", "pl", "fi", "ja", "he", "fa", "zh-Hans", "zh-Hant"):
        slug = LANGUAGE_PATHS[locale].strip("/")
        if (DOCS / "assets" / slug / "iphone-dark-now-playing.webp").exists():
            locales.append(locale)
    return tuple(locales)


AVAILABLE = available_locales()
CATALOG_COUNTS = json.loads(
    (ROOT / "marketing" / "catalog-counts.json").read_text(encoding="utf-8")
)

# Localized words for the source-accurate count line. Brand names and numbers
# are inserted verbatim so every page names the same providers.
COUNT_COPY = {
    "en": {"works": "English works", "sources": "sources for {n} other languages"},
    "en-GB": {"works": "English works", "sources": "sources for {n} other languages"},
    "de": {"works": "deutsche Werke", "sources": "Quellen für {n} weitere Sprachen"},
    "fr": {"works": "œuvres françaises", "sources": "des sources pour {n} autres langues"},
    "es": {"works": "obras en español", "sources": "fuentes para {n} idiomas más"},
    "it": {"works": "opere in italiano", "sources": "fonti per altre {n} lingue"},
    "pt-BR": {"works": "obras em português", "sources": "fontes para mais {n} idiomas"},
    "nl": {"works": "Nederlandse werken", "sources": "bronnen voor {n} andere talen"},
    "pl": {"works": "polskich dzieł", "sources": "źródła dla {n} innych języków"},
    "fi": {"works": "suomenkielistä teosta", "sources": "lähteitä {n} muulle kielelle"},
    "ja": {"works": "日本語の作品", "sources": "他 {n} 言語のソース"},
    "he": {"works": "יצירות בעברית", "sources": "מקורות ל-{n} שפות נוספות"},
    "fa": {"works": "آثار فارسی", "sources": "منابع برای {n} زبان دیگر"},
    "zh-Hans": {"works": "中文作品", "sources": "另有 {n} 种语言的来源"},
    "zh-Hant": {"works": "中文作品", "sources": "另有 {n} 種語言的來源"},
}


# Libraries that have their own name in the page's language.
SOURCE_NAMES = {"he": {"Project Ben-Yehuda": "פרויקט בן־יהודה"}}


def format_count(locale: str, value: int) -> str:
    if locale in {"de", "es", "it", "pt-BR", "nl"}:
        return f"{value:,}".replace(",", ".")
    if locale in {"fr", "pl", "fi"}:
        return f"{value:,}".replace(",", " ")
    return f"{value:,}"


def source_claim(locale: str) -> str:
    entry = CATALOG_COUNTS["languages"].get(locale)
    if not entry:
        return ""
    copy = COUNT_COPY.get(locale, COUNT_COPY["en"])
    sources = " · ".join(
        f"{SOURCE_NAMES.get(locale, {}).get(source['name'], source['name'])} {format_count(locale, source['count'])}"
        for source in entry["sources"]
    )
    other = copy["sources"].format(n=CATALOG_COUNTS["otherLanguages"])
    return f"({format_count(locale, entry['total'])} {copy['works']}: {sources} · {other})"


def uk_spelling(text: str) -> str:
    for american, british in UK_SPELLINGS.items():
        text = re.sub(re.escape(american), british, text, flags=re.IGNORECASE)
    return text


def text_with_whitespace(original: str, translated: str) -> str:
    leading = original[: len(original) - len(original.lstrip())]
    trailing = original[len(original.rstrip()) :]
    return f"{leading}{translated}{trailing}"


# Tags read by browsers and social networks. Their values are not prose.
MACHINE_READABLE_META = {"viewport", "og:type", "og:url", "og:image", "twitter:card"}


def translate(soup: BeautifulSoup, strings: dict[str, str]) -> None:
    for node in list(soup.find_all(string=True)):
        if isinstance(node, Doctype):
            continue
        if isinstance(node, NavigableString) and node.parent and node.parent.name in {"style", "script"}:
            continue
        if node.parent and (node.parent.get("translate") == "no" or node.parent.find_parent(attrs={"translate": "no"})):
            continue
        raw = str(node)
        key = raw.strip()
        if key in strings:
            node.replace_with(text_with_whitespace(raw, strings[key]))
    for tag in soup.find_all():
        if tag.name == "meta" and (tag.get("name") or tag.get("property")) in MACHINE_READABLE_META:
            continue
        if tag.get("translate") == "no" or tag.find_parent(attrs={"translate": "no"}):
            continue
        for attribute in ("alt", "aria-label", "title", "content"):
            value = tag.get(attribute)
            if isinstance(value, str) and value in strings:
                tag[attribute] = strings[value]


def add_head_metadata(
    soup: BeautifulSoup,
    locale: str,
    path: str,
    legal_suffix: str = "",
) -> None:
    head = soup.head
    for existing in head.find_all("link", rel=["canonical", "alternate"]):
        existing.decompose()
    for existing in head.find_all("meta", property=["og:locale", "og:locale:alternate"]):
        existing.decompose()
    canonical = soup.new_tag("link", rel="canonical", href=BASE_URL + path)
    head.append(canonical)
    for language, language_path in LANGUAGE_PATHS.items():
        if language not in AVAILABLE:
            continue
        link = soup.new_tag(
            "link",
            rel="alternate",
            hreflang=language,
            href=BASE_URL + language_path + legal_suffix,
        )
        head.append(link)
    head.append(soup.new_tag(
        "link",
        rel="alternate",
        hreflang="x-default",
        href=BASE_URL + "/" + legal_suffix,
    ))
    og_locale_values = {
        "en": "en_US",
        "en-GB": "en_GB",
        "de": "de_DE",
        "fr": "fr_FR",
        "es": "es_ES",
        "it": "it_IT",
        "pt-BR": "pt_BR",
        "nl": "nl_NL",
        "pl": "pl_PL",
        "fi": "fi_FI",
        "ja": "ja_JP",
        "he": "he_IL",
        "fa": "fa_IR",
    }
    if locale in og_locale_values:
        og_locale = soup.new_tag("meta", property="og:locale", content=og_locale_values[locale])
        head.append(og_locale)
    og_url = head.find("meta", property="og:url")
    if og_url:
        og_url["content"] = BASE_URL + path
    html_tag = soup.find("html")
    if html_tag:
        html_tag["lang"] = locale
        html_tag["dir"] = "rtl" if locale in {"he", "fa"} else "ltr"


def make_lang_select(soup: BeautifulSoup, current: str, suffix: str = "") -> Tag:
    select = soup.new_tag(
        "select",
        attrs={
            "class": "lang-select",
            "aria-label": "Language",
            "data-lang": current,
        },
    )
    for language in AVAILABLE:
        option = soup.new_tag(
            "option",
            value="/parso-voxglass" + LANGUAGE_PATHS[language] + suffix,
            attrs={"data-lang": language},
        )
        option.string = LANGUAGE_LABELS[language]
        if language == current:
            option["selected"] = "selected"
        select.append(option)
    return select


def make_lang_links(soup: BeautifulSoup, current: str, suffix: str = "") -> Tag:
    links = soup.new_tag("div", attrs={"class": "lang-links", "aria-label": "Languages"})
    for language in AVAILABLE:
        attrs = {
            "href": "/parso-voxglass" + LANGUAGE_PATHS[language] + suffix,
            "hreflang": language,
            "data-lang": language,
        }
        if language == current:
            attrs["aria-current"] = "true"
        link = soup.new_tag("a", attrs=attrs)
        link.string = LANGUAGE_LABELS[language]
        links.append(link)
    return links


def add_language_switcher(soup: BeautifulSoup, current: str, suffix: str = "") -> None:
    for existing in soup.select(".lang-switch, .lang-select, .lang-links"):
        existing.decompose()
    nav_inner = soup.select_one(".nav-inner") or soup.select_one(".site-nav-inner")
    if nav_inner:
        pill = nav_inner.select_one(".pill")
        if pill:
            pill.insert_before(make_lang_select(soup, current, suffix))
        else:
            nav_inner.append(make_lang_select(soup, current, suffix))
    footer = soup.find("footer")
    if footer:
        footer_bottom = footer.select_one(".footer-bottom")
        if footer_bottom:
            footer_bottom.insert_before(make_lang_links(soup, current, suffix))
        else:
            footer.append(make_lang_links(soup, current, suffix))


CREATOR_LABELS = {
    "en": "Made by Parso",
    "en-GB": "Made by Parso",
    "de": "Von Parso",
    "fr": "Par Parso",
    "es": "Hecho por Parso",
    "it": "Realizzato da Parso",
    "pt-BR": "Feito por Parso",
    "nl": "Gemaakt door Parso",
    "pl": "Stworzone przez Parso",
    "fi": "Parso tekemä",
    "ja": "Parso 制作",
    "he": "מבית Parso",
    "fa": "ساخته‌شده توسط پارسو",
    "zh-Hans": "由 Parso 制作",
    "zh-Hant": "由 Parso 製作",
}

CREATOR_TITLES = {
    "en": "Parso, maker of Voxglass",
    "en-GB": "Parso, maker of Voxglass",
    "de": "Parso, Entwickler von Voxglass",
    "fr": "Parso, créateur de Voxglass",
    "es": "Parso, creador de Voxglass",
    "it": "Parso, creatore di Voxglass",
    "pt-BR": "Parso, criador do Voxglass",
    "nl": "Parso, maker van Voxglass",
    "pl": "Parso, twórca Voxglass",
    "fi": "Parso, Voxglassin tekijä",
    "ja": "Parso（Voxglass の開発者）",
    "he": "Parso, יוצר Voxglass",
    "fa": "پارسو، سازنده Voxglass",
    "zh-Hans": "Parso，Voxglass 的开发者",
    "zh-Hant": "Parso，Voxglass 的開發者",
}


def add_creator_link(soup: BeautifulSoup, locale: str) -> None:
    """Add the studio backlink to the footer on every generated page."""
    for existing in soup.select("a.parso-creator"):
        existing.decompose()
    footer = soup.find("footer")
    if not footer:
        return
    link = soup.new_tag(
        "a",
        href="https://parso.guru/",
        attrs={"class": "parso-creator"},
    )
    link["title"] = CREATOR_TITLES.get(locale, CREATOR_TITLES["en"])
    link.string = CREATOR_LABELS.get(locale, CREATOR_LABELS["en"])
    nav = footer.find("nav")
    if nav:
        nav.append(link)
    else:
        footer.append(link)


def add_script(soup: BeautifulSoup, path: str) -> None:
    for existing in soup.find_all("script", src=True):
        if existing["src"].endswith("lang.js"):
            existing.decompose()
    script = soup.new_tag("script", src=path, defer="defer")
    soup.body.append(script)


def rebase_assets(soup: BeautifulSoup) -> None:
    for tag in soup.find_all(["img", "link"]):
        for attribute in ("src", "href"):
            value = tag.get(attribute)
            if isinstance(value, str) and value.startswith("assets/"):
                tag[attribute] = "../" + value


def add_language_css(soup: BeautifulSoup) -> None:
    style = soup.find("style")
    if not style:
        return
    existing = style.string or ""
    if ".lang-select" in existing and 'html[dir="rtl"]' in existing:
        return
    css = """
  .lang-select { border: 1px solid var(--line); border-radius: 999px; background: rgba(255, 250, 242, 0.8); color: var(--muted); font: inherit; font-size: 12px; font-weight: 650; padding: 7px 10px; margin-left: 10px; }
  .lang-links { display: flex; flex-wrap: wrap; gap: 8px 16px; padding-top: 18px; }
  .lang-links a { color: var(--muted); text-decoration: none; font-size: 12px; font-weight: 650; }
  .lang-links a[aria-current="true"] { color: var(--ink); }
  .translation-note { border: 1px solid var(--line); border-radius: 12px; background: rgba(154, 100, 46, 0.08); color: var(--muted); font-size: 13px; padding: 12px 14px; margin: 0 0 24px; }
  .catalog-claim { display: block; margin-top: 7px; color: var(--accent); font-size: 12px; font-weight: 700; line-height: 1.35; }
  .libriVox-count { color: var(--muted); font-weight: 650; }
  .lede .libriVox-count { display: inline; font-size: inherit; }
  .stats .libriVox-count, .card .libriVox-count { display: block; margin-top: 4px; font-size: 12px; line-height: 1.35; }
  html[lang="zh-Hans"] .hero h1, html[lang="zh-Hant"] .hero h1 { font-size: clamp(2.25rem, 4.5vw, 4rem); line-height: 1.05; letter-spacing: -0.035em; }
  html[dir="rtl"] .nav .lang-select { margin-left: 0; margin-right: 10px; }
  html[dir="rtl"] .stats > div { border-left: 0; border-right: 1px solid var(--line); }
  html[dir="rtl"] .stats > div:first-child { border-right: 0; padding-right: 0; padding-left: 26px; }
  @media (max-width: 720px) {
    .nav .lang-select { display: none; }
    html[dir="rtl"] .stats > div:nth-child(odd) { border-right: 0; padding-right: 0; }
  }
"""
    style.string = (style.string or "") + css


def apply_text_transform(soup: BeautifulSoup, transform) -> None:
    for node in list(soup.find_all(string=True)):
        if isinstance(node, Doctype):
            continue
        if isinstance(node, NavigableString) and node.parent and node.parent.name in {"style", "script"}:
            continue
        if node.parent and node.parent.find_parent(attrs={"translate": "no"}):
            continue
        raw = str(node)
        if raw.strip():
            node.replace_with(text_with_whitespace(raw, transform(raw.strip())))
    for tag in soup.find_all():
        if tag.find_parent(attrs={"translate": "no"}):
            continue
        for attribute in ("alt", "aria-label", "title", "content"):
            value = tag.get(attribute)
            if isinstance(value, str) and value.strip():
                tag[attribute] = transform(value)


def make_shot(soup: BeautifulSoup, image: str, alt: str, title: str, subtitle: str) -> Tag:
    figure = soup.new_tag("figure", attrs={"class": "shot"})
    phone = soup.new_tag("div", attrs={"class": "phone"})
    img = soup.new_tag(
        "img",
        src=image,
        alt=alt,
        width="900",
        height="1955",
        loading="lazy",
    )
    phone.append(img)
    figure.append(phone)
    caption = soup.new_tag("figcaption")
    strong = soup.new_tag("strong")
    strong.string = title
    span = soup.new_tag("span")
    span.string = subtitle
    caption.append(strong)
    caption.append(span)
    figure.append(caption)
    return figure


def localized_asset_prefix(locale: str) -> str:
    if locale == "en":
        return "assets"
    return "../assets/" + locale.lower().replace("-", "-")


def rebuild_rails(
    soup: BeautifulSoup,
    locale: str,
    book_title: str,
    strings: dict[str, str],
) -> None:
    prefix = localized_asset_prefix(locale)
    now_playing = strings.get("Now Playing", "Now Playing")
    my_books = strings.get("My Books", "My Books")
    find = strings.get("Find", "Find")
    settings = strings.get("Settings", "Settings")
    cover_subtitle = strings.get("Cover, chapter, scrubber and transport.", "Cover, chapter, scrubber and transport.")
    books_subtitle = strings.get("Your library, progress and offline copies.", "Your library, progress and offline copies.")
    find_subtitle = strings.get("Search your books and every catalog at once, or browse one catalog.", "Search your books and every catalog at once, or browse one catalog.")
    settings_subtitle = strings.get("Playback, library, languages and privacy.", "Playback, library, languages and privacy.")
    dark_rail = soup.select_one("#screens .shot-rail")
    if dark_rail:
        dark_rail.clear()
        for name, alt_label, title, subtitle in [
            ("now-playing", now_playing, f"{now_playing} · {book_title}", cover_subtitle),
            ("my-books", my_books, my_books, books_subtitle),
            ("find", find, find, find_subtitle),
            ("settings", settings, settings, settings_subtitle),
        ]:
            dark_rail.append(make_shot(
                soup,
                f"{prefix}/iphone-dark-{name}.webp",
                f"{book_title} — {alt_label}",
                title,
                subtitle,
            ))
    light_rail = soup.select_one("#light-mode .shot-rail")
    if light_rail:
        light_rail.clear()
        for name, alt_label, title, subtitle in [
            ("now-playing", now_playing, f"{now_playing} · {book_title}", cover_subtitle),
            ("my-books", my_books, my_books, books_subtitle),
            ("find", find, find, find_subtitle),
            ("settings", settings, settings, settings_subtitle),
        ]:
            light_rail.append(make_shot(
                soup,
                f"{prefix}/iphone-{name}.webp",
                f"{book_title} — {alt_label}",
                title,
                subtitle,
            ))


def set_localized_images(soup: BeautifulSoup, locale: str) -> None:
    prefix = localized_asset_prefix(locale)
    hero = soup.select_one(".hero-art")
    if hero:
        left = hero.select_one(".side.left img")
        main = hero.select_one(".main img")
        right = hero.select_one(".side.right img")
        if left:
            left["src"] = f"{prefix}/iphone-dark-my-books.webp"
        if main:
            main["src"] = f"{prefix}/iphone-dark-now-playing.webp"
        if right:
            right["src"] = f"{prefix}/iphone-dark-find.webp"
    tablet = soup.select_one(".tablet img")
    if tablet:
        tablet["src"] = f"{prefix}/ipad-dark-my-books.webp"
    watch = soup.select_one(".watch-frame img")
    if watch:
        watch["src"] = f"{prefix}/watch-dark-home.webp"
    byob = soup.select_one("#bring-your-own-book img")
    if byob:
        localized_shot = DOCS / "assets" / locale.lower() / "iphone-dark-add-book.webp"
        if localized_shot.is_file():
            byob["src"] = f"{prefix}/iphone-dark-add-book.webp"
        else:
            byob["src"] = "../assets/iphone-dark-add-book.webp"


def add_catalog_claim(soup: BeautifulSoup, locale: str) -> None:
    for existing in soup.select(".catalog-claim"):
        existing.decompose()
    entry = CATALOG_COUNTS.get("languages", {}).get(locale)
    if not entry or "sources" not in entry:
        return
    stats = soup.select_one(".stats")
    if not stats:
        return
    first = stats.find("div", recursive=False)
    if not first:
        return
    claim = soup.new_tag(
        "small",
        attrs={
            "class": "catalog-claim",
            "title": "כל הספריות של Voxglass" if locale == "he" else "All Voxglass libraries",
        },
    )
    claim.string = source_claim(locale)
    first.append(claim)


def strip_book_count_qualifiers(soup: BeautifulSoup) -> None:
    for existing in soup.select(".libriVox-count"):
        existing.decompose()
    all_labels = [
        value.get("libriVoxClaim")
        for value in CATALOG_COUNTS.get("languages", {}).values()
        if value.get("libriVoxClaim")
    ] + ["(19,065 books in English)"]
    for meta in soup.select('meta[name="description"], meta[property="og:description"]'):
        content = meta.get("content", "")
        for label in all_labels:
            content = content.replace(f" {label}", "").replace(label, "")
        meta["content"] = content.rstrip()


def add_book_count_qualifiers(soup: BeautifulSoup, locale: str) -> None:
    """Put the language-specific LibriVox count next to every 70,000+ claim."""
    entry = CATALOG_COUNTS.get("languages", {}).get(locale)
    label = entry.get("libriVoxClaim") if entry else None
    if not label:
        return

    for existing in soup.select(".libriVox-count"):
        existing.decompose()

    lede = soup.select_one(".lede")
    if lede:
        span = soup.new_tag("span", attrs={"class": "libriVox-count"})
        span.string = f" {label}"
        lede.append(span)

    stats = soup.select_one(".stats")
    if stats:
        first = stats.find("div", recursive=False)
        if first:
            span = soup.new_tag("small", attrs={"class": "libriVox-count"})
            span.string = label
            claim = first.select_one(".catalog-claim")
            if claim:
                claim.insert_before(span)
            else:
                first.append(span)

    first_card = soup.select_one(".cards article.card h3")
    if first_card:
        span = soup.new_tag("span", attrs={"class": "libriVox-count"})
        span.string = f" {label}"
        first_card.append(span)

    # The meta descriptions are not visible, but they should not imply that
    # the global LibriVox total is the size of this language's catalogue.
    all_labels = [
        value.get("libriVoxClaim")
        for value in CATALOG_COUNTS.get("languages", {}).values()
        if value.get("libriVoxClaim")
    ] + ["(19,065 books in English)"]
    for meta in soup.select('meta[name="description"], meta[property="og:description"]'):
        content = meta.get("content", "")
        for old_label in all_labels:
            content = content.replace(f" {old_label}", "").replace(old_label, "")
        if "70" in content and "000" in content:
            meta["content"] = f"{content.rstrip()} {label}"


def build_home(locale: str) -> str:
    source = (DOCS / "index.html").read_text(encoding="utf-8")
    soup = BeautifulSoup(source, "html.parser")
    strip_book_count_qualifiers(soup)
    if locale == "en":
        add_language_css(soup)
        add_head_metadata(soup, "en", "/")
        add_language_switcher(soup, "en")
        add_creator_link(soup, "en")
        add_catalog_claim(soup, "en")
        add_script(soup, "lang.js")
        return str(soup)
    strings = LOCALE_TRANSLATIONS.get(locale, {}).get("home", {})
    if locale == "en-GB":
        apply_text_transform(soup, uk_spelling)
    else:
        translate(soup, strings)
    add_language_css(soup)
    add_head_metadata(soup, locale, LANGUAGE_PATHS[locale])
    add_language_switcher(soup, locale)
    add_creator_link(soup, locale)
    add_script(soup, "../lang.js")
    rebase_assets(soup)
    set_localized_images(soup, locale)
    book_title = BOOK_TITLES[locale]
    cite = soup.select_one("#screens cite")
    if cite:
        cite.string = book_title
    rebuild_rails(soup, locale, book_title, strings)
    add_catalog_claim(soup, locale)
    return str(soup)


def build_legal(locale: str, page: str) -> str:
    source = (DOCS / f"{page}.html").read_text(encoding="utf-8")
    soup = BeautifulSoup(source, "html.parser")
    if locale == "en":
        add_language_css(soup)
        add_head_metadata(soup, "en", f"/{page}.html", f"{page}.html")
        add_language_switcher(soup, "en", f"{page}.html")
        add_creator_link(soup, "en")
        add_script(soup, "lang.js")
        return str(soup)
    strings = LOCALE_TRANSLATIONS.get(locale, {}).get(page, {})
    if locale == "en-GB":
        apply_text_transform(soup, uk_spelling)
    else:
        translate(soup, strings)
    add_language_css(soup)
    add_head_metadata(
        soup,
        locale,
        f"/{locale_path(locale)}{page}.html",
        f"{page}.html",
    )
    add_language_switcher(soup, locale, f"{page}.html")
    add_creator_link(soup, locale)
    add_script(soup, "../lang.js")
    rebase_assets(soup)
    note = LEGAL_NOTE.get(locale)
    if note:
        subtitle = soup.select_one(".subtitle")
        if subtitle:
            paragraph = soup.new_tag("p", attrs={"class": "translation-note"})
            paragraph.string = note
            subtitle.insert_after(paragraph)
    return str(soup)


def locale_path(locale: str) -> str:
    return LANGUAGE_PATHS[locale].strip("/")


def write_sitemap() -> None:
    """List every published page so search engines can find all languages."""
    urls = [
        f"{BASE_URL}{path}{page}"
        for locale, path in LANGUAGE_PATHS.items()
        if locale in AVAILABLE
        for page in ("", "privacy.html", "terms.html")
    ]
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
        *(f"  <url><loc>{html.escape(url)}</loc></url>" for url in urls),
        "</urlset>",
    ]
    (DOCS / "sitemap.xml").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    available_js = "{ " + ", ".join(f"'{locale}': true" for locale in AVAILABLE) + " }"
    (DOCS / "lang.js").write_text(
        LANG_JS.replace("__AVAILABLE__", available_js),
        encoding="utf-8",
    )
    (DOCS / "index.html").write_text(build_home("en"), encoding="utf-8")
    (DOCS / "privacy.html").write_text(build_legal("en", "privacy"), encoding="utf-8")
    (DOCS / "terms.html").write_text(build_legal("en", "terms"), encoding="utf-8")
    all_locales = ("en-GB", "de", "fr", "es", "it", "pt-BR", "nl", "pl", "fi", "ja", "he", "fa", "zh-Hans", "zh-Hant")
    for locale in all_locales:
        directory = DOCS / locale_path(locale)
        if locale not in AVAILABLE:
            shutil.rmtree(directory, ignore_errors=True)
            continue
        directory.mkdir(parents=True, exist_ok=True)
        (directory / "index.html").write_text(build_home(locale), encoding="utf-8")
        (directory / "privacy.html").write_text(build_legal(locale, "privacy"), encoding="utf-8")
        (directory / "terms.html").write_text(build_legal(locale, "terms"), encoding="utf-8")
        print("built", locale)
    write_sitemap()
    print("available:", ", ".join(AVAILABLE))


if __name__ == "__main__":
    main()
