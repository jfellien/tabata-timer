# Veröffentlichung im App Store

Diese Unterlage sammelt alles, was App Store Connect für Tabata Timer verlangt. Die Texte können direkt übernommen werden.

## Stand der Projektkonfiguration

Geprüft mit einem signierten Release-Archive und einem lokalen Export für App Store Connect.

| Punkt | Wert |
| --- | --- |
| Bundle-ID iPhone-App | `com.JanekFellien.TabataTimer` |
| Bundle-ID Watch-App | `com.JanekFellien.TabataTimer.watchkitapp` |
| Bundle-ID Live Activity | `com.JanekFellien.TabataTimer.LiveActivity` |
| Team | `DJQ4X92P84`, automatische Signierung |
| Version und Build | `MARKETING_VERSION` 1.0, `CURRENT_PROJECT_VERSION` 1 |
| Mindestversion | iOS 17.0, watchOS 10.0 |
| Geräte | iPhone und iPad, Apple Watch als Begleit-App |
| Sprache | Deutsch (Entwicklungssprache `de`) |
| Verschlüsselung | `ITSAppUsesNonExemptEncryption = NO`, daher keine Exportfrage beim Upload |
| Datenschutz-Manifest | `iOS/PrivacyInfo.xcprivacy` in iPhone- und Watch-App, kein Tracking, keine erfassten Daten |
| Berechtigungen | HealthKit (Workout-Sitzung), Hintergrundmodus `audio`, Live Activities |
| App-Icon | 1024 × 1024 ohne Transparenz, für iOS und watchOS |

Vor jedem weiteren Upload muss die Build-Nummer (`CURRENT_PROJECT_VERSION`) erhöht werden, bei einem Update zusätzlich die Version (`MARKETING_VERSION`).

## Schritte bis zur Einreichung

1. In App Store Connect unter „Apps“ eine neue App anlegen. Plattform iOS, Primärsprache Deutsch, Bundle-ID `com.JanekFellien.TabataTimer`, SKU zum Beispiel `tabata-timer`.
2. Die Datenschutzerklärung aus [datenschutz.md](./datenschutz.md) unter einer öffentlichen Adresse veröffentlichen, zum Beispiel über GitHub Pages. Vorher Name und Kontaktadresse ergänzen.
3. Eine Support-Seite bereitstellen. Eine einfache Seite mit Kontaktadresse genügt.
4. In Xcode „Product > Archive“ ausführen, im Organizer „Validate App“ und danach „Distribute App > App Store Connect“ wählen.
5. Texte, Screenshots, Datenschutzangaben und Altersfreigabe wie unten eintragen.
6. Den hochgeladenen Build der Version zuordnen und zur Prüfung einreichen.

## App-Informationen

**Name** (max. 30 Zeichen)
Tabata Timer

Falls der Name schon vergeben ist, zum Beispiel „Tabata Timer · Intervalle“ verwenden.

**Untertitel** (max. 30 Zeichen)
Intervalltraining mit Watch

**Kategorie**
Primär „Gesundheit und Fitness“, sekundär optional „Sport“.

**Inhaltsrechte**
Die App enthält keine Inhalte Dritter.

**Altersfreigabe**
Alle Fragen mit „Nein“ bzw. „Keine“ beantworten. Ergebnis 4+.

## Texte für die Version

**Werbetext** (max. 170 Zeichen, jederzeit änderbar)
Trainingszeit, Pause, Runden und Zyklen frei festlegen und los. Töne, Live Activity auf dem Sperrbildschirm und Vibration auf der Apple Watch führen dich durchs Training.

**Beschreibung**

Tabata Timer führt dich klar und ohne Ablenkung durch dein Intervalltraining.

Lege beliebig viele Trainings als Vorlagen an. Für jedes bestimmst du Trainingszeit, Pausenzeit und Rundenzahl. Wer mehr will, wiederholt das Ganze in mehreren Zyklen mit eigener Erholungspause dazwischen. Nach der letzten Runde endet das Training ohne überflüssige Pause.

Während des Trainings siehst du auf einen Blick die aktuelle Phase, die verbleibende Zeit, die Runde und den Gesamtfortschritt. Ein kurzer Countdown gibt dir Zeit, dich in Position zu bringen. Pausieren, fortsetzen und beenden geht jederzeit.

Jeder Phasenwechsel und das Ende des Trainings werden mit einem Ton angekündigt, auch bei gesperrtem iPhone. Auf dem Sperrbildschirm und in der Dynamic Island zeigt eine Live Activity den aktuellen Stand.

Mit der Apple Watch hast du das Training am Handgelenk. Sie zeigt an, ob ein Training läuft, und vibriert bei jedem Phasenwechsel.

Tabata Timer kommt ohne Konto, ohne Werbung und ohne Tracking aus. Deine Trainings bleiben auf deinem Gerät.

**Schlüsselwörter** (max. 100 Zeichen, durch Kommas getrennt, ohne Leerzeichen)
tabata,hiit,intervall,timer,workout,fitness,training,stoppuhr,runden,pause,zirkel,watch

**Support-URL**
Adresse der Support-Seite eintragen.

**Datenschutz-URL**
Adresse der veröffentlichten Datenschutzerklärung eintragen.

**Copyright**
2026 Janek Fellien

## App-Datenschutz

Unter „App-Datenschutz“ die Frage, ob Daten erfasst werden, mit „Nein, wir erfassen keine Daten von dieser App“ beantworten. Die Trainingsvorlagen werden nur lokal gespeichert, es gibt keinen Server, keine Analyse und kein Tracking. Die HealthKit-Workout-Sitzung dient nur dem Hintergrundbetrieb, es werden keine Gesundheitsdaten gelesen oder an den Entwickler übertragen.

## Hinweise für das App-Review

Dieser Text gehört in das Feld „Notizen“ unter „App-Prüfungsinformationen“. Eine Anmeldung ist nicht nötig, „Anmeldung erforderlich“ bleibt deaktiviert.

> Tabata Timer is an interval training timer. No account is required.
>
> HealthKit: On iOS 26 and later the app starts an HKWorkoutSession while a training is running. This keeps the timer and its audio cues running reliably while the iPhone is locked. The app does not read any health data and does not store workouts in Health. If the user declines the permission, the timer still works in the foreground and the app shows a short hint.
>
> Background mode: "audio" is used to play the phase change tones (work, rest, finish) while the device is locked during an active training. Audio playback stops when the training ends.
>
> Live Activity: Shows the current phase and remaining time on the Lock Screen and in the Dynamic Island during a training.
>
> Apple Watch: The watch app is a companion display. It shows whether a training is running on the iPhone and vibrates on each phase change. Training is started and controlled on the iPhone.
>
> To test: tap "+" (Neu) to create a training, save it and tap "Starten".

## Screenshots

App Store Connect verlangt Screenshots für jede unterstützte Geräteklasse. Die größte Größe wird automatisch für kleinere Geräte übernommen.

| Gerät | Größe in Pixeln (Hochformat) | Simulator |
| --- | --- | --- |
| iPhone 6,9 Zoll | 1320 × 2868 oder 1290 × 2796 | iPhone 17 Pro Max oder 15 Pro Max |
| iPad 13 Zoll | 2064 × 2752 oder 2048 × 2732 | iPad Pro 13 Zoll |
| Apple Watch | 422 × 514 oder 410 × 502 | Apple Watch Ultra 3 oder Series 11 |

Je Gerät sind mindestens ein und höchstens zehn Bilder erlaubt. Sinnvolle Motive sind die Trainingsliste, der Editor, der laufende Timer in Trainings- und Pausenphase, die Live Activity auf dem Sperrbildschirm und die Watch-Anzeige.

Im Simulator entsteht ein Screenshot mit `Cmd + S` oder im Terminal mit

```sh
xcrun simctl io booted screenshot ~/Desktop/screenshot.png
```

Wer auf das iPad verzichten möchte, setzt `TARGETED_DEVICE_FAMILY` der iPhone-App auf `1`. Dann entfallen die iPad-Screenshots und die iPad-Ausrichtungen.
