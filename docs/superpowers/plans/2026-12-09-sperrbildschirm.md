# Sperrbildschirm – Implementierungsplan

> REQUIRED SUB-SKILL: `subagent-driven-development`. Aufgaben nacheinander, jeweils unabhängig geprüft; nach jeder Aufgabe ein Git-Commit.

**Spec:** `docs/superpowers/specs/2026-12-09-sperrbildschirm-design.md`

## Global Constraints

- `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`; Simulatoren iPhone `DC2AFDA5-CF92-4334-9099-48845273842E`, Watch `3F38ECB3-2CAC-4C9F-A546-B084728DA47D`, nur sequenziell nutzen, `CoreSimulatorService` nicht beenden. Physisches iPhone „Sandy“ `00008140-000628D90C29801C` (iOS 27.2).
- Deployment-Ziel iOS 17 bleibt; neue APIs mit `#available` absichern.
- Git-Repository existiert; jede Aufgabe endet mit einem Commit (nur eigene Dateien, keine Build-Artefakte).
- Keine Änderung an Watch-App-Verhalten, Timer-Zeitachse oder Persistenzformat.

## Review Focus

1. Signale/Pieptöne im Hintergrund genau einmal, keine Doppelungen durch zusätzlichen Coordinator-Takt neben View-Takt.
2. Session- und Activity-Lebenszyklus: kein „hängender“ Workout oder Live Activity nach Stopp, Abbruch, Fehler, App-Neustart oder Recovery-Frage.
3. Verweigerte/fehlende HealthKit-Freigabe darf Start nie blockieren.
4. Persistenz im Hintergrund nicht häufiger als ~1×/s.
5. Fallback auf iOS < 26 kompiliert und verhält sich wie bisher.

## Aufgabe 1: Workout-Hintergrund und Coordinator-Takt

- Coordinator-eigener Takt an Anzeige-/Phasengrenzen (aus `timeUntilNextDisplayChange()`), unabhängig von der Ansicht; View ruft nur noch für Anzeige ab. Tests: Takt startet/stoppt mit Countdown, Lauf, Pause, Ende.
- Injizierbare `WorkoutSessionKeeping`-Abstraktion (start/pause/resume/end), Systemimplementierung mit HealthKit `HKWorkoutSession` (iOS 26+), Autorisierung nur Workout-Schreiben, keine Speicherung in Health. Fallback-Hinweis einmalig. Tests mit Fake: Lebenszyklus inkl. Fehler/Verweigerung.
- `PhoneSignalPlayer` darf während aktiver Workout-Session auch im Hintergrund Töne/Haptik ausgeben (geeignete Audio-Session-Konfiguration, mixWithOthers), sonst wie bisher.
- Projekt: HealthKit-Capability/Entitlement, `UIBackgroundModes` workout-processing, Health-Usage-Texte (deutsch).
- Machbarkeitsbuild: signierter Gerätebuild für „Sandy“ mit `-allowProvisioningUpdates`; Ergebnis dokumentieren (zeigt, ob Personal Team HealthKit erlaubt).
- Vollständiges iOS- und Watch-Scheme, Package-Tests grün; Commit.

## Aufgabe 2: Live Activity

- Neues Widget-Extension-Target mit `ActivityAttributes` (gemeinsame Datei für App und Extension), `NSSupportsLiveActivities`.
- Coordinator-Adapter (injizierbar): Activity bei Countdown starten, bei jedem Phasenwechsel/Pause/Fortsetzen aktualisieren, bei Ende „Geschafft“ und Beenden mit kurzer Verzögerung, bei Stopp/Abbruch sofort beenden; bei App-Start verwaiste Activities beenden.
- Gestaltung gediegen (Theme-Farben), Sperrbildschirm + Dynamic Island (kompakt, minimal, erweitert); Restzeit per `Text(timerInterval:)`.
- Tests mit Fake-Adapter für alle Lebenszyklus-Übergänge; Simulator-Screenshot der Live Activity, falls möglich.
- Vollständige Schemes grün, signierter Gerätebuild; Commit.

## Abschluss

Nutzer testet auf dem iPhone: Training starten, sperren, Töne/Phasen/Sperrbildschirm prüfen.
