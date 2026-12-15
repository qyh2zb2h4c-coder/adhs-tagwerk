# Tagwerk – dein ADHS-Alltagsbegleiter (iOS)

Tagwerk hilft Menschen mit ADHS, sich an Aufgaben zu erinnern **und sie auch zu erledigen** – freundlich, ohne Druck und mit sofortiger Belohnung.

## Funktionen

| Bereich | Was es macht | Warum (Kurzform) |
|---|---|---|
| **Heute** | Zeigt nur die *eine* Aufgabe, die jetzt dran ist, plus „5 Min starten“. Check-in für Energie, Medis, Essen, Wasser. Erfolgsliste „Heute geschafft“. Tipp des Tages. | Weniger Entscheidungslast, leichter Start, Selbstbeobachtung |
| **Aufgaben** | Schnell notieren (Gedankenparkplatz), Priorität Muss/Sollte/Kann, Dauer & Energie, Mini-Schritte, Wenn-Dann-Pläne, Fälligkeit, Erinnerungen mit „Nerv mich nochmal“, Filter nach Energie | Arbeitsgedächtnis entlasten, Implementierungsintentionen, externe Hinweisreize |
| **Routinen** | Morgen-, Abend- und „Aus dem Haus“-Routine, eigene Routinen, Schritt-für-Schritt-Modus mit visuellem Timer, Wochenübersicht | Gewohnheitsbildung entlastet exekutive Funktionen |
| **Fokus** | Visueller Time-Timer, Presets 5–45 Min, „Nur 5 Minuten“-Starthilfe, Pause mit Bewegungsidee, Mitteilung am Ende | Zeitblindheit, Bewegung verbessert Aufmerksamkeit |
| **Ich** | XP, Level, verzeihende Serie, Wochen-Diagramm, Abzeichen, Auswertung deines Zeitgefühls (geschätzt vs. tatsächlich), Einstellungen, Wissenschaft, Hilfe | Sofortige Belohnung (Delay Aversion), Planungsfehler sichtbar machen |

Mitteilungen haben Aktionen direkt im Banner: **✅ Erledigt**, **▶️ Jetzt starten**, **⏰ In 10 Min nochmal**.

Alle Daten bleiben lokal auf dem Gerät (JSON in den App-Dokumenten). Kein Konto, keine Cloud, kein Tracking.

> Tagwerk ersetzt keine Diagnose, Therapie oder Medikation.

## Installation mit SideStore

1. Unter **Releases** die neueste `Tagwerk.ipa` herunterladen (oder im Actions-Lauf unter *Artifacts*).
2. In SideStore auf **+** tippen und die `Tagwerk.ipa` auswählen.
3. Beim ersten Start Mitteilungen **erlauben** – sonst kann Tagwerk nicht erinnern.

Voraussetzung: iOS 17 oder neuer.

## Bauen

Jeder Push auf `main` baut über GitHub Actions (`.github/workflows/build.yml`) eine unsignierte IPA:

```
brew install xcodegen
xcodegen generate
xcodebuild -project Tagwerk.xcodeproj -scheme Tagwerk -configuration Release -sdk iphoneos \
  CODE_SIGNING_ALLOWED=NO build
```

## Wissenschaftliche Grundlagen

- Barkley (1997): ADHS als Störung der Selbstregulation, externe Hinweisreize, Zeitwahrnehmung
- Toplak, Dockstader & Tannock (2006): Zeitwahrnehmung bei ADHS (Übersicht)
- Sonuga-Barke (2002/2003): Dual-Pathway-Modell, Delay Aversion
- Gollwitzer (1999); Gawrilow & Gollwitzer (2008); Gawrilow, Gollwitzer & Oettingen (2011): Wenn-Dann-Pläne
- Safren et al. (2005, 2010): KVT für Erwachsene mit ADHS
- Lally et al. (2010): Gewohnheitsbildung
- Cerrillo-Urbina et al. (2015): Bewegung bei ADHS (Meta-Analyse)
- NICE-Leitlinie NG87 (2018)
