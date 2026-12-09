# Zeiteinheiten im Trainingseditor – Implementierungsplan

> **Für ausführende Agents:** REQUIRED SUB-SKILL: `subagent-driven-development` oder `executing-plans`. Häkchen markieren überprüfbare Schritte.

**Ziel:** Trainings- und Pausenzeiten lassen sich unabhängig in Sekunden oder Minuten eingeben und verlustfrei zwischen Einheiten umschalten.

**Architektur:** Ein lokaler Editorzustand hält die Dauer als ganze Sekunden und unterscheidet gerundete Anzeige von Nutzereingaben. Das bestehende `Workout`-Modell und gespeicherte Daten bleiben unverändert.

**Technik:** SwiftUI, Swift/Foundation, XCTest/XCUITest.

**Spec:** `docs/superpowers/specs/2026-12-05-zeiteinheiten-design.md`.

## Global Constraints

- Feld „Belastung“ im Editor heißt „Trainieren“; Runden bleiben unverändert.
- Jede Zeit hat eine unabhängig wählbare Einheit; Werte sind weiterhin dauerhaft beschriftet und barrierefrei.
- Einheitenwechsel erhält die tatsächliche Dauer; Anzeige von Minuten auf maximal zwei Nachkommastellen gerundet, etwa 20 Sekunden → 0,33 Minuten. Ein Rundungsanzeigewert darf beim Umschalten/Speichern ohne Bearbeitung die exakten Sekunden nicht verändern.
- Manuelle Minuteneingaben werden auf die nächste ganze Sekunde gerundet; Dezimaltrennzeichen entspricht der Gerätesprache. Null, negative, ungültige und nicht darstellbare Werte werden abgewiesen.
- Das persistierte `Workout`-Format und die Timer- bzw. Watch-Logik bleiben unverändert; die Auswahl der Anzeigeeinheit wird nicht separat gespeichert.
- Kein Git-Repository initialisieren und keine Commits erstellen.

## Review Focus

- Wiederholtes Umschalten eines nicht minutenexakten Werts darf keine Zeit verlieren – UI- und Werttests.
- Ein bearbeiteter Minutenwert darf nicht durch einen alten sekundengenauen Ausgangswert ersetzt werden – Werttests.
- Zwei Einheiten und Felder bleiben unabhängig – UI- und Werttests.
- Ungültige, extrem große oder unvollständige Eingaben dürfen nicht abstürzen oder still speichern – Werttests.
- Bereits gespeicherte Trainings behalten beim Öffnen, Umschalten und Speichern ihre Dauer – UI-Test.

## Dateistruktur

- `iOS/WorkoutEditorView.swift`: sichtbare Einheitenwahl, dauerhafte Beschriftungen und Übergabe geprüfter Sekunden.
- `iOS/DurationInput.swift` oder eine ähnlich klar abgegrenzte lokale Einheit: Umrechnung, Eingabeprüfung und exakter sekundengenauer Zustand.
- `Tests/DurationInputTests.swift`: deterministische Umrechnungs- und Validierungstests.
- `Tests/WorkoutUITests.swift`: bestehende und neue UI-Abläufe. Projektzuordnung nur soweit erforderlich.

## Aufgabe 1: Eingabe und Einheitenwahl

**Interfaces:** Editorzustand benötigt `seconds: Int?`, bearbeitbaren Anzeigetext und Einheit `seconds`/`minutes`; Wechsel der Einheit formatiert aus gespeicherten Sekunden neu, manuelle Eingabe aktualisiert/validiert diese. Ungültige Zwischenzustände dürfen beim Umschalten nicht still in einen gültigen Wert umgewandelt werden.

- [ ] Tests zuerst: 20 Sekunden → `0,33` Minuten → 20 Sekunden, mehrfaches Umschalten; 60 Sekunden → 1 Minute; 1,5 Minuten → 90 Sekunden; Dezimalkomma mit deutscher Locale und Dezimalpunkt mit englischer Locale; nach einer manuellen Änderung wird der neue Wert gespeichert. Null, negative, unvollständige, zu große und nichtnumerische Werte ablehnen. Bei einer gültigen Eingabe ohne Änderung das vorhandene sekundengenaue Original bewahren.
- [ ] UI-Test zuerst: „Trainieren“ und „Pause“ mit getrennten wählbaren Einheiten, Werte sichtbar, Umrechnung in beide Richtungen; ein bestehendes Training mit 20/10 Sekunden öffnen, Einheiten umschalten, speichern und erneut öffnen – Zeiten bleiben 20/10. Bestehende Tests für Anlegen/Bearbeiten/Validieren aktualisieren.
- [ ] Den neuen fokussierten Test auf dem iPhone-17-Simulator vor Implementierung laufen lassen und den erwarteten Fehlschlag dokumentieren.
- [ ] Kleine Umrechnungs-/Editorzustandseinheit und native SwiftUI-Auswahl implementieren. Bestehende Accessibility-IDs beibehalten, klar gekennzeichnete neue IDs ergänzen. Editiert wird in der jeweils gewählten Einheit; Umrechnung/Fehler mit der aktiven Locale.
- [ ] Fokussierte Unit- und UI-Tests mit `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild test -project TabataTimer.xcodeproj -scheme TabataTimer -destination 'platform=iOS Simulator,id=DC2AFDA5-CF92-4334-9099-48845273842E' -parallel-testing-enabled NO` ausführen; Exit 0 und alle ausgewählten Tests bestanden. Befehle und Logs sichern.
