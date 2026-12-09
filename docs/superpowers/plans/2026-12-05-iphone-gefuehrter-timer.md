# iPhone-geführter Tabata-Timer – Implementierungsplan

> **Für ausführende Agents:** REQUIRED SUB-SKILL: `subagent-driven-development`. Aufgaben getrennt implementieren und unabhängig prüfen.

**Ziel:** Das iPhone steuert den Timer; die Watch zeigt den letzten bekannten Trainingsstatus und empfängt bestmögliche Live-Phasensignale.

**Architektur:** Ein iPhone-Koordinator bleibt die einzige Autorität. WatchConnectivity überträgt erreichbare Live-Signale ohne Wiederholungswarteschlange und getrennt davon den aktuellen, ersetzbaren Status. Die Watch hat keine Timersteuerung und keinen eigenen Timer. Bei nicht erreichbarer Gegenstelle bleiben Signale aus.

**Technik:** Swift, SwiftUI, WatchConnectivity, XCTest; vorhandenes `TabataCore` und Xcode-Projekt.

**Spec:** `docs/superpowers/specs/2026-12-05-iphone-gefuehrter-timer-design.md`.

## Global Constraints

- Keine Watch-Start-, Pause-, Stopp- oder Trainingsverwaltung; das iPhone bleibt die einzige Steuerung.
- Keine Signale nachholen oder in eine dauerhafte Warteschlange aufnehmen. Veraltete oder doppelte Signale nicht erneut ausgeben.
- Watch-Status muss bei unbekannter/unterbrochener Verbindung als zuletzt bekannt oder unsicher kenntlich sein.
- iPhone-Timer und bestehende Trainingsverwaltung bleiben funktionsfähig; Signalausfälle dürfen den Timer nicht stoppen.
- Keine künstliche Hintergrundausführung, keine HealthKit-Berechtigung für diese Änderung.
- Debug-/Simulator-Ergebnisse belegen weder echte Haptik noch verlässliche Hintergrundausführung.
- Xcode ist über `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` verfügbar. Es gibt kein Git-Repository; keine Initialisierung oder Commits ohne ausdrücklichen Wunsch.
- Die nicht in Apps integrierten experimentellen Dateien `Shared/Sources/TabataCore/SyncEnvelope.swift`, `SyncReducer.swift` und `Shared/Tests/TabataCoreTests/SyncReducerTests.swift` aus dem verworfenen Ansatz werden nach Sicherung in den genehmigten temporären Arbeitsbereich entfernt, nicht ersetzt durch eine weitere Konfliktarchitektur.

## Review Focus

1. Ein nicht erreichbares oder während des Sendens getrenntes Gerät darf keinen Timerfehler verursachen und keine spätere Vibration nachholen – Aufgabe 1.
2. Wiederholte, verspätete oder nach Trainingsende eintreffende Live-Signale dürfen nicht doppelt oder falsch vibrieren – Aufgaben 1 und 2.
3. Ein ersetzter Status darf keinen alten Phasen-Ping erneut auslösen; Neustart/Reichweite zeigen Ungewissheit statt falschem Live-Zustand – Aufgaben 1 und 2.
4. Phasenwechsel nach einem UI-Zeitsprung dürfen nicht als Salve vergangener Signale abgespielt werden – Aufgabe 1.
5. Pause/Fortsetzung/Stopp und Trainingsende bleiben auf dem iPhone korrekt, auch wenn WatchConnectivity nicht verfügbar ist – Aufgaben 1 und 3.

## Dateistruktur

- `Shared/Sources/TabataCore/LiveWatchMessage.swift`: kleine, versionierte Status- und Live-Signaltypen sowie Empfangsregeln; keine Konflikt- oder Outboxstruktur.
- `DeviceShared/WatchConnectivityBridge.swift`: plattformspezifischer WatchConnectivity-Adapter, Aktivierung und Erreichbarkeits-/Fehlerzustand; Signale ausschließlich via `sendMessage` bei Erreichbarkeit, aktueller Status zusätzlich via ersetzbarem Application Context.
- `DeviceShared/SessionCoordinator.swift`: iPhone-Phasenwechsel erkennen und Status/Live-Signal an Adapter übergeben; Testfähigkeit durch injizierte Schnittstelle.
- `Watch/WorkoutPickerView.swift`, `Watch/TimerView.swift`, `Watch/TabataTimerWatchApp.swift`: bestehende Timer-/Auswahl-UI durch einfache Anzeige ersetzen; Signalempfang führt zu Watch-Haptik, soweit möglich.
- `Tests/` und `Shared/Tests/TabataCoreTests/`: deterministische Tests für Live-Übertragung, Duplikate, alte Signale, fehlende Erreichbarkeit und UI.

## Aufgabe 1: iPhone-Status und bestmögliche Live-Signale

**Interfaces:** `WatchStatus` enthält versionierte Sitzungs-ID, Zustand (`idle`, `running`, `paused`, `finished`), Phase und generierte Statusrevision. `WatchSignal` enthält eigene ID, Sitzungs-ID, Phasenereignis, Statusrevision und Sendezeit; begrenzte Gültigkeit von 3 Sekunden ist eine technische Annahme. Bei nicht plausibler Gerätezeit oder abgelaufener Frist kein Signal abspielen. `WatchLink` bietet `publishStatus(_:)` und `sendLiveSignal(_:)`; beide geben keine Timersteuerung ab.

- [ ] Tests zuerst: erreichbare Watch erhält genau ein Live-Signal pro tatsächlich beobachtetem Phasenwechsel; nicht erreichbare oder beim Senden scheiternde Watch erhält keines und der Timer läuft weiter; Doppelzustellung/alte Sitzungs-ID/abgelaufene Frist werden verworfen. Ein verzögerter Zeitsprung über mehrere Phasen erzeugt höchstens das Signal für den aktuellen beobachteten Übergang, keine Salve. Ein Status-Update verursacht niemals ein Signal.
- [ ] `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path Shared --filter LiveWatchMessageTests` vor Implementierung laufen lassen und erwarteten Fehlschlag dokumentieren. Ergänzende Coordinator-/Adaptertests im iOS-Testtarget ebenfalls zuerst ausführen.
- [ ] Nachrichtentypen und ein injizierbares `WatchLink` implementieren. Beim lokalen Wechsel Status und bestmögliches Live-Signal trennen; Start, Pause, Fortsetzung, Stopp und Ende publizieren Status. Fehler nur als Verbindungsinformation behandeln. Live-Signale nicht über `transferUserInfo` oder Application Context schicken.
- [ ] Parallel zum Watch-Signal einen injizierbaren iPhone-Signalplayer am selben tatsächlich beobachteten Phasenwechsel und Trainingsende auslösen; Ton und unterstützte Haptik nutzen, Systemeinstellungen respektieren. Ein Fake-Player-Test beweist genau eine Auslösung, auch ohne Watch; Hintergrundzustellung bleibt ungarantiert.
- [ ] Experimentelle bidirektionale Sync-Dateien in das temporäre Arbeitsverzeichnis sichern und aus `Shared/` entfernen. Vorher mit Suche bestätigen, dass keine App davon abhängt.
- [ ] Fokussierte Package- und iOS-Tests mit `DEVELOPER_DIR` wiederholen; Befehle, Exit-Codes und Logs festhalten.

## Aufgabe 2: Einfache Watch-Anzeige und Signalempfang

**Interfaces:** WatchConnectivity-Adapter liefert `WatchStatus?`, Erreichbarkeit und gültige `WatchSignal`-Ereignisse. Empfang bestätigt nur den Empfang; er verspricht keine physische Signalwirkung. Haptik/Audio über ein injizierbares `WatchSignalPlayer.play(_:)`.

- [ ] Tests zuerst: unbekannter Zustand; frischer laufender Status; pausierter/beendeter Status; nach Verlust der Verbindung explizit „zuletzt bekannt“; gültiges Signal spielt genau einmal; identisches, altes oder nicht zur angezeigten Sitzung passendes Signal spielt nicht. Status-Aktualisierung allein spielt nicht.
- [ ] Watch-Oberfläche durch eine lesbare, auf kleinen Displays geeignete reine Statusansicht ersetzen. Keine Vorlagen, Zeitberechnung, Start-/Pause-/Stoppaktionen oder Debug-Trainingsfixture mehr. System-/VoiceOver-Bedienbarkeit und klare deutsche Texte berücksichtigen.
- [ ] Den gemeinsam definierten Adapter an Watch-App-Einstieg aktivieren und Signale an den plattformspezifischen Player leiten. Fehler oder inaktive App dürfen nicht als erfolgreiches physisches Vibrationssignal ausgegeben werden.
- [ ] Watch-Unit- und UI-Tests isoliert im verfügbaren Watch-Simulator ausführen; iPhone-Build ergänzen. Den bereits beobachteten gelegentlichen Simulator-Startfehler offen dokumentieren, nicht durch automatisches Retry als behoben darstellen.

## Aufgabe 3: Endprüfung und dokumentierte Grenzen

- [ ] `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path Shared` ausführen; alle Package-Tests bestehen.
- [ ] iPhone- und Watch-Testschemes nacheinander auf verfügbaren Simulatoren ausführen und Exit-Codes/Testergebnisse festhalten; iPhone-Tests für Anlegen/Bearbeiten/Löschen und Timersteuerung sowie Watch-Statusanzeige abdecken.
- [ ] Falls reale Geräte nicht für einen Test zur Verfügung stehen: Haptik, Empfang bei gesperrter Watch sowie Hintergrundzustellung als **nicht geprüft** ausweisen. Keine Garantie für beide Signale im Hintergrund geben.
- [ ] Auf echter Hardware später bei offener Watch-App Phasenwechsel, Verbindungsabbruch und Rückkehr sowie gesperrte/inaktive Zustände separat testen. Signale auf beiden Geräten getrennt beobachten und alle Ausfälle dokumentieren.
