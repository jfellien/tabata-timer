# Tabata-Timer für iPhone und Apple Watch – Implementierungsplan

> **Für ausführende Agents:** REQUIRED SUB-SKILL: `subagent-driven-development` oder `executing-plans` für die schrittweise Umsetzung verwenden. Die Checkboxen markieren überprüfbare Arbeitsschritte.

**Ziel:** Frei konfigurierbare, gespeicherte Intervalltrainings auf iPhone und Watch starten, auf beiden Geräten anzeigen und Phasenwechsel signalisieren; bei Verbindungsverlust läuft die Watch lokal weiter.

**Architektur:** Ein gemeinsames Swift-Package enthält Trainingsmodell, Timerberechnung und Synchronisationsregeln. Native SwiftUI-Apps speichern ihren Zustand lokal und tauschen Sitzungen und Vorlagen über WatchConnectivity aus. Signale und Hintergrundausführung sind plattformspezifisch und werden vorab auf echten Geräten erprobt.

**Technik:** Swift, SwiftUI, Swift Package Manager, XCTest, WatchConnectivity; plattformspezifische Hintergrund- und Signalmechanismen erst nach Machbarkeitstest festlegen.

**Entwurf:** `docs/superpowers/specs/2026-12-05-tabata-timer-design.md`

## Übergreifende Vorgaben

- Kein Account, keine Cloud-Pflicht, keine Trainingshistorie oder Auswertung von Gesundheitsdaten in Version 1.
- Timersteuerung auf beiden Geräten; mindestens Phase und Restzeit auf beiden, Runde und Gesamtfortschritt zusätzlich auf dem iPhone.
- Konfiguration beim Start als unveränderliche Kopie übernehmen; letzte Trainingsphase ohne anschließende Pause.
- Beide Geräte signalisieren Wechsel und Ende: Watch haptisch, iPhone vorzugsweise akustisch und soweit unterstützt haptisch. Systemeinstellungen und Berechtigungen respektieren.
- Die Watch muss bei Trennung weiterlaufen; Aktionen auf dem anderen Gerät wirken während der Trennung nicht unmittelbar fern.
- iOS 17 und watchOS 10 als **Planungsannahme**, vor der Umsetzung anhand der Hardware und des gewählten Hintergrundmechanismus bestätigen. Keine externen Abhängigkeiten ohne begründete Notwendigkeit.
- Das Verzeichnis ist derzeit kein Git-Repository. Schritte mit Commits nur durchführen, falls der Nutzer Git eingerichtet hat oder dessen Einrichtung ausdrücklich wünscht; sonst Änderungen ungeachtet dessen schrittweise prüfen.
- Voraussetzung für Geräte-Builds: vollständiges Xcode mit ausgewähltem Entwicklerverzeichnis, Simulator-Runtimes und gekoppelte physische Geräte. Bei Planerstellung zeigte `xcodebuild -version` nur Command Line Tools; Geräteprüfungen sind hier noch nicht ausführbar.
- Eine aktive Watch-Workout-Sitzung ist ein zu prüfender Weg für Hintergrundhaptik; sie benötigt HealthKit und die Freigabe zum Schreiben von Workout-Daten. Ob und was tatsächlich gespeichert wird, muss transparent entschieden werden. Das ist keine Einwilligung in Gesundheitsauswertung.
- Eine vom iPhone gespiegelte Mitteilung ist kein Nachweis für gleichzeitige Signale auf beiden Geräten. `WatchConnectivity.sendMessage` vom iPhone weckt eine nicht laufende Watch-App nicht; ein über HealthKit ausgelöster Watch-Start ist gesondert zu prüfen und muss bestätigt werden.
- Quellen: [Workout-Sitzungen](https://developer.apple.com/documentation/healthkit/running-workout-sessions), [Watch-Haptik](https://developer.apple.com/documentation/watchkit/wkinterfacedevice/play(_:)), [Watch-App starten](https://developer.apple.com/documentation/healthkit/hkhealthstore/startwatchapp(with:completion:)), [WatchConnectivity sendMessage](https://developer.apple.com/documentation/watchconnectivity/wcsession/sendmessage(_:replyhandler:errorhandler:)), [Mitteilungen auf iPhone oder Watch](https://support.apple.com/en-us/108369).

## Besondere Prüffälle

1. Ungültige Eingaben (0, negative Werte, Überlauf) dürfen keine Trainings erzeugen – Aufgabe 2 und 4.
2. Exakte Phasengrenzen, letzte Runde und große Zeitsprünge dürfen keine zusätzliche Pause erzeugen – Aufgabe 2.
3. Ein gesperrtes oder zeitweise getrenntes Gerät darf keine stummen Zusagen über Hintergrundsignale vortäuschen – Aufgabe 1 und 6.
4. Duplizierte, verspätete oder umsortierte Nachrichten sowie getrennte gleichzeitige Starts dürfen keine Daten stillschweigend verlieren – Aufgabe 5.
5. Neustart, pausierter Zustand, Änderungen der Systemzeit und eine gelöschte Vorlage dürfen den aktiven Timer nicht unbemerkt verändern – Aufgaben 2, 3 und 5.

## Dateistruktur

- `TabataTimer.xcodeproj/`: iOS-App und zugehörige watchOS-App mit Schemes `TabataTimer` und `TabataTimer Watch App`.
- `Shared/Package.swift`: Package `TabataCore`, separat mit `swift test` testbar.
- `Shared/Sources/TabataCore/Workout.swift`, `Timeline.swift`, `Session.swift`: validiertes Modell, Zeitberechnung, Sitzungszustand.
- `Shared/Sources/TabataCore/WorkoutStore.swift`, `SyncEnvelope.swift`, `SyncReducer.swift`: persistente Vorlagen, Nachrichtenmodell, deterministischer Abgleich.
- `Shared/Tests/TabataCoreTests/`: Tests passend zu den jeweiligen Core-Dateien.
- `iOS/`: App-Einstieg, Trainingsverwaltung, Timeransicht und iOS-Signale.
- `Watch/`: App-Einstieg, Trainingsauswahl, Timeransicht und Watch-Signale.
- `DeviceShared/`: WatchConnectivity-Adapter, persistierter Sitzungszustand und gemeinsame App-Koordination; Zielmitgliedschaft für beide Apps.
- `docs/device-test-report.md`: reproduzierbare Geräteversuche, Systemversionen, Grenzen und Ergebnisse.

## Aufgabe 1: Hintergrund- und Signal-Machbarkeit auf Geräten

**Dateien:** Erstellen `docs/device-test-report.md`; Wegwerfprojekt außerhalb der Produkt-Dateistruktur. Keine Architektur auf ungeprüfte Hintergrundannahmen aufbauen.

**Schnittstelle:** Liefert eine dokumentierte Entscheidung zu benötigten APIs, Berechtigungen und real beobachteten Grenzen; spätere Signaladapter implementieren genau diese Entscheidung.

- [ ] Wegwerf-App mit wiederholtem 20-s-/10-s-Wechsel auf beiden Geräten erstellen. iPhone-Ton, iPhone-Haptik und Watch-Haptik je Gerät getrennt prüfen; App im Vordergrund, Bildschirm gesperrt und App im Hintergrund beobachten. Systemzustand, Stummschaltung, Berechtigungen und mögliche Grenzen notieren.
- [ ] Dieselben Prüfungen durchführen, während die Geräteverbindung nach gemeinsamem Start unterbrochen ist; Watch muss ohne iPhone weiterlaufen. Auch Start auf dem anderen Gerät bei dessen gesperrter bzw. nicht laufender App testen. Keine Zustellung oder Hintergrundstart als garantiert annehmen.
- [ ] Für jede Kombination Gerät/Zustand im Bericht App- und OS-Version, Schritte, erwartete und tatsächlich beobachtete Signale mit Zeitabweichung sowie verwendete API und Berechtigungen festhalten. Ohne angeschlossenen Debugger prüfen. Fokus, Stummschaltung, Energiesparmodus, verweigerte Berechtigungen und Unterbrechung durch eine andere Workout-App abdecken; auch Batterieverbrauch bei längeren Trainings beobachten. Ergebnis nur als bestanden werten, wenn die jeweils beobachteten Signale bei mehreren Wechseln reproduzierbar eintreffen.
- [ ] Ist ein geforderter Ablauf nicht zuverlässig möglich oder verlangt einen gesundheitsbezogenen Workout-Modus, dem der Nutzer nicht zustimmt: **anhalten**, konkrete Einschränkung und Alternativen vorlegen; vor Aufgabe 6 Zustimmung einholen. Die übrigen Aufgaben dürfen unabhängig davon vorbereitet werden, aber nicht mit einer unbelegten Zuverlässigkeitsbehauptung abgeschlossen werden.

## Aufgabe 2: Validiertes Training und zeitbasierter Ablauf

**Dateien:** `Shared/Package.swift`, `Shared/Sources/TabataCore/Workout.swift`, `Timeline.swift`, `Session.swift`; `Shared/Tests/TabataCoreTests/WorkoutTests.swift`, `TimelineTests.swift`, `SessionTests.swift`.

**Schnittstellen:** `Workout(id: UUID, name: String, workSeconds: Int, restSeconds: Int, rounds: Int) throws`; `Timeline.state(for: Workout, elapsed: TimeInterval) -> PhaseState`; `PhaseState` enthält `phase` (`work`, `rest`, `finished`), `round`, `remainingSeconds` und `totalRemainingSeconds`. `Session` hält ID, Konfigurationskopie, Status sowie Start-/Pause-Zeitdaten und unterstützt `pause(at:)`, `resume(at:)` und `state(at:)`.

- [ ] XCTest-Fälle schreiben: leere Namen, Werte kleiner 1 und arithmetischen Überlauf zurückweisen; 20/10/2 ergibt bei Sekunden 0, 19, 20, 29, 30, 49 und 50 die Phasen `work`, `work`, `rest`, `rest`, `work`, `work`, `finished`; Gesamtzeit beträgt 50 s. Bei 20/10/1 direkt nach 20 s beenden. Verstrichene Zeit jenseits des Endes bleibt `finished`.
- [ ] Tests für Pause bei Sekunde 7, unveränderte Restzeit während Pause und Fortsetzung mit 13 s Arbeitszeit schreiben. Testen, dass spätere Vorlagenänderungen die Session-Kopie nicht ändern und ein negativer Zeitversatz nicht zu negativer Restzeit führt.
- [ ] `cd Shared && swift test --filter 'WorkoutTests|TimelineTests|SessionTests'` ausführen; erwartungsgemäß fehlgeschlagen, solange die Implementierung fehlt.
- [ ] Modell und Sitzungszustand implementieren. Phasen ausschließlich aus Zeitdifferenzen berechnen, nicht aus gezählten UI-Ticks; für lokale Laufzeit monotone Zeit verwenden, persistierbare Wiederherstellungsdaten ergänzen. Systemzeitänderung und Neustart dürfen nicht still eine falsche Zeit vortäuschen: nicht zuverlässig rekonstruierbaren Zustand erkennbar machen und Bestätigung anbieten.
- [ ] `cd Shared && swift test --filter 'WorkoutTests|TimelineTests|SessionTests'` erneut ausführen; alle Tests bestehen.

## Aufgabe 3: Lokale Vorlagen und Wiederherstellung

**Dateien:** `Shared/Sources/TabataCore/WorkoutStore.swift`, `Shared/Tests/TabataCoreTests/WorkoutStoreTests.swift`, `DeviceShared/SessionPersistence.swift`.

**Schnittstellen:** `WorkoutStore.load() throws -> [Workout]`, `save(_ workout: Workout) throws`, `delete(id: UUID) throws`; `SessionPersistence.load() throws -> Session?`, `save(_ session: Session?) throws`. Speicherung lokal und dauerhaft, mit stabilen IDs und Versionierung; Löschmarkierungen für Aufgabe 5 erhalten.

- [ ] Tests schreiben: zwei Trainings speichern und nach Instanzneustart laden; eines bearbeiten und eines löschen; kaputte oder nicht unterstützte Datenversion führt zu sichtbarem Fehler statt stiller Datenlöschung. Persistierte aktive und pausierte Sitzungen bleiben nach erneutem Laden erhalten.
- [ ] `cd Shared && swift test --filter WorkoutStoreTests` ausführen; zunächst fehlgeschlagen. Den Session-Persistenztest im späteren App-Testtarget mit `xcodebuild test -project TabataTimer.xcodeproj -scheme TabataTimer -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:TabataTimerTests/SessionPersistenceTests` ausführen, sobald Aufgabe 4 das Projekt anlegt; verfügbaren Simulatornamen bei Bedarf ersetzen.
- [ ] Speicherung implementieren. Schreibvorgänge atomar durchführen; Bearbeiten/Löschen einer Vorlage darf eine bereits gestartete Sitzung nicht verändern. Nicht lesbare Daten dürfen nicht überschrieben werden.
- [ ] Package- und App-Tests erneut mit denselben Befehlen ausführen; alle bestehen. Falls Aufgabe 4 noch nicht abgeschlossen ist, App-Test explizit als ausstehend protokollieren und dort nachholen.

## Aufgabe 4: Native Oberflächen und lokale Bedienung

**Dateien:** `TabataTimer.xcodeproj/`, `iOS/TabataTimerApp.swift`, `iOS/WorkoutListView.swift`, `iOS/WorkoutEditorView.swift`, `iOS/TimerView.swift`, `Watch/TabataTimerWatchApp.swift`, `Watch/WorkoutPickerView.swift`, `Watch/TimerView.swift`, `DeviceShared/SessionCoordinator.swift`, iOS- und Watch-Testtargets.

**Schnittstellen:** `SessionCoordinator.start(workout:)`, `pause()`, `resume()`, `stop()` und lesbarer `currentSession`; verwendet `WorkoutStore`, `Session` und `SessionPersistence`. Die späteren Signal- und Synchronisationsadapter hängen sich an diesen Koordinator, nicht an einzelne Ansichten.

- [ ] Xcode-Projekt mit iOS-App, gekoppelter Watch-App und gemeinsamem Package sowie den genannten Schemes und Testtargets anlegen. Ein iOS-UI-Test legt zwei Trainings an, bearbeitet eines und löscht das andere; ein Watch-Test wählt ein lokal gespeichertes Training. Ungültige Eingaben zeigen Fehler und verhindern Speichern.
- [ ] UI-/Koordinator-Tests für Start, Pause, Fortsetzung und Stopp schreiben: Phase und Restzeit auf beiden Oberflächen, Runde und Gesamtfortschritt auf iPhone; nach dem Ende keine zusätzliche Pause. Zunächst mit fehlender Implementierung ausführen und Fehlschlag dokumentieren.
- [ ] Ansichten und Koordinator implementieren; Validierung aus Aufgabe 2 verwenden, keine eigenen Timer-Algorithmen in den Ansichten. Watch kann bereits synchronisierte Vorlagen ohne Verbindung auswählen.
- [ ] `xcodebuild test -project TabataTimer.xcodeproj -scheme TabataTimer -destination 'platform=iOS Simulator,name=iPhone 16'` und `xcodebuild test -project TabataTimer.xcodeproj -scheme 'TabataTimer Watch App' -destination 'platform=watchOS Simulator,name=Apple Watch Series 10 (46mm)'` ausführen; vorhandene Simulatornamen mit `xcrun simctl list devices available` ermitteln und gegebenenfalls ersetzen. Beide Testläufe müssen bestehen. Den ausstehenden Persistenztest aus Aufgabe 3 nachholen.

## Aufgabe 5: Geräteabgleich und Konflikte

**Dateien:** `Shared/Sources/TabataCore/SyncEnvelope.swift`, `SyncReducer.swift`, `Shared/Tests/TabataCoreTests/SyncReducerTests.swift`, `DeviceShared/ConnectivityAdapter.swift` und dazugehörige Adaptertests.

**Schnittstellen:** `SyncEnvelope` enthält Protokollversion, Nachrichten-ID, Geräte-ID, monotone gerätelokale Sequenznummer und typisierten Inhalt; `SyncReducer.apply(_ envelope: SyncEnvelope, to: SyncState) -> SyncResult`. `SyncResult` enthält neuen Zustand, zu bestätigende Nachrichten und gegebenenfalls einen sichtbar aufzulösenden Konflikt. Adapter speichert ausgehende Änderungen vor dem Senden und bestätigt sie nach Anwendung.

- [ ] Reducer-Tests schreiben: doppelt zugestellte Nachricht wirkt nur einmal; ältere Revision überschreibt keine neuere; offline geänderte Vorlage und Löschung werden synchronisiert, wobei eine ältere Änderung eine Löschung nicht wiederbelebt; unbekannte Protokollversion liefert sichtbaren Fehler. Zwei unabhängige Offline-Starts erzeugen einen sichtbaren Konflikt, aus dem eine Sitzung gewählt werden kann. Widersprüchliche Offline-Aktionen an derselben Sitzung werden nicht still überschrieben, sondern als Konflikt aufgelöst.
- [ ] `cd Shared && swift test --filter SyncReducerTests` ausführen; zunächst Fehlschlag dokumentieren.
- [ ] Reducer mit stabilen IDs, Revisionen, Löschmarkierungen und idempotenter Verarbeitung implementieren. Bei nicht eindeutig geordneten konkurrierenden Änderungen Nutzerentscheidung statt stiller Datenverluste; die konkrete Auswahl bleibt dauerhaft gespeichert. Auflösungsaktion selbst synchronisieren.
- [ ] WatchConnectivity-Adapter implementieren: Erreichbarkeit ist nicht gleich Zustellgarantie; dauerhafte Änderungen mit persistierter Warteschlange und Bestätigung übertragen, Nachrichten nach Neustart erneut versuchen, vollständigen Zustand beim Wiederverbinden abgleichen. Keine Übertragung pro Sekunde. Die Verarbeitung später oder umsortiert eingetroffener Nachrichten muss den Reducer-Regeln entsprechen.
- [ ] `cd Shared && swift test --filter SyncReducerTests` und fokussierte Adaptertests im iOS-Testtarget ausführen; alle bestehen. Auf gekoppelten Geräten beide Startrichtungen, Unterbrechung/Wiederverbindung, Pause während Trennung und konkurrierende Starts samt Konfliktauflösung prüfen und im Gerätebericht dokumentieren.

## Aufgabe 6: Signale und Plattformintegration

**Dateien:** `iOS/PhoneSignalService.swift`, `Watch/WatchSignalService.swift`, `DeviceShared/SessionCoordinator.swift`, Signal-Adaptertests und ggf. durch Aufgabe 1 begründete Plattformkonfiguration.

**Schnittstellen:** `PhaseSignalService.signal(transition: PhaseTransition)`; Koordinator erkennt den Übergang anhand der Session und gibt für jeden tatsächlich erreichten Übergang höchstens ein Signal pro Gerät aus. Die konkrete Hintergrundausführung und eventuelle Berechtigung folgen der dokumentierten Entscheidung aus Aufgabe 1.

- [ ] Mit Fake-Signalservice Tests schreiben: Arbeitsbeginn → Pause und Pause → Arbeit lösen je ein Signal aus, Ende ein eigenes Signal; wiederholte Auswertung derselben Phase erzeugt kein zweites Signal. Nach Wiederaufnahme werden vergangene Übergänge nicht nachträglich als Salve abgespielt.
- [ ] Fokussierte Tests über die betroffenen App-Testtargets ausführen; zunächst Fehlschlag dokumentieren.
- [ ] Auf dem iPhone unterstützte Ton-/Haptiksignale, auf der Watch Haptik und die in Aufgabe 1 geprüfte Hintergrundstrategie integrieren. Fehlende Berechtigungen und nicht unterstützte Zustände klar anzeigen; keine Berechtigungen für Gesundheitsdaten ohne Erklärung und Zustimmung erbitten.
- [ ] Tests wiederholen und auf echten Geräten die Matrix aus Aufgabe 1 mit Produkt-App erneut durchführen. Alle vereinbarten Fälle müssen bestehen; andernfalls mit konkretem Ergebnis und Alternativen stoppen.

## Aufgabe 7: Endabnahme

**Dateien:** `docs/device-test-report.md` aktualisieren; keine neuen Produktfunktionen.

- [ ] `cd Shared && swift test` ausführen; alle Package-Tests bestehen. Beide `xcodebuild test`-Befehle aus Aufgabe 4 erneut ausführen und Ausgaben sowie Exit-Codes festhalten.
- [ ] Auf realem iPhone und realer Watch ein gespeichertes Training in beide Startrichtungen testen: Phasen, Restzeit, Runde, Signale, Pause/Fortsetzen/Stopp, App-Neustart, Sperrbildschirm, Trennung und Wiederverbindung. Zusätzlich zwei Offline-Starts und konkurrierende Aktionen auflösen; Vorlagenänderung und Löschung auf beiden Geräten kontrollieren.
- [ ] Bei verbundenen Geräten als vorläufiges Messziel maximal 1 s Abweichung der angezeigten Restzeit bei synchronisierten Geräteuhren prüfen; Messmethode und Abweichungen protokollieren. Bei größerer Abweichung oder Systemzeitänderung sichtbaren Warn-/Korrekturpfad statt falscher Präzisionsgarantie prüfen. Dieses Ziel ist eine technische Planungsannahme, keine Zusage ohne Messung.
- [ ] Bekannte Einschränkungen, Berechtigungen und nicht bestandene Tests im Bericht aufführen. Nur nach bestandenen vereinbarten Fällen und erfolgter Nutzerentscheidung zu verbleibenden Einschränkungen als abgenommen markieren.
