# iPhone-geführter Tabata-Timer – bestätigter Entwurf

Dieser Entwurf ersetzt hinsichtlich Watch-Rolle und Synchronisation den Entwurf `2026-12-05-tabata-timer-design.md`.

## Ziel und Umfang

Das iPhone verwaltet mehrere gespeicherte Trainings mit frei einstellbarer Trainingszeit, Pausenzeit und Rundenzahl. Es startet, pausiert, setzt fort und beendet den Timer, zeigt Phase, Restzeit und Fortschritt und signalisiert Phasenwechsel sowie Trainingsende. Die letzte Trainingsphase hat keine abschließende Pause.

Die Watch ist eine einfache Anzeige und Empfängerin für Live-Signale. Sie zeigt an, ob ein Training läuft. Sie startet oder steuert das Training nicht und führt keinen eigenen Timer. Bei Phasenwechsel und Trainingsende versucht das iPhone, ein Signal an die Watch zu senden. Die Watch soll daraufhin vibrieren oder einen Ton abspielen, soweit Systemzustand und Gerätemöglichkeiten dies erlauben.

Ist die Watch nicht erreichbar oder die App nicht empfangsbereit, darf ein Signal ausbleiben. Verspätete Signale werden nicht nachgeholt. Ein fehlgeschlagenes Signal beeinträchtigt den iPhone-Timer nicht. Anzeige-Updates dürfen getrennt von Signalen den letzten Zustand wiedergeben, müssen aber einen alten oder unbestätigten Zustand erkennen lassen und dürfen keine verspätete Vibration auslösen.

## Ansätze und Entscheidung

- **Direkte Live-Nachrichten:** Das iPhone ist die einzige Autorität; erreichbare Watch-App empfängt Status und kurzlebige Phasensignale. Gewählt, weil zwei unabhängige Timer und Konfliktauflösung nicht mehr nötig sind.
- **Systemmitteilungen als Hauptmechanismus:** Hintergrundzustellung kann nützlich sein, aber iPhone- und Watch-Ausgabe hängt von Systemeinstellungen und der Verteilung durch das System ab. Nicht als Hauptansatz gewählt; Hintergrundverhalten kann später gesondert geprüft werden.

Die bereits untersuchte, noch nicht in die App integrierte bidirektionale Sync-/Konfliktlogik ist für diesen Entwurf nicht erforderlich. Der vorhandene iPhone-Timer und die lokale Trainingsverwaltung bleiben erhalten.

## Grenzen und Überprüfung

WatchConnectivity-Live-Nachrichten setzen erreichbare Gegenstelle voraus und wecken eine geschlossene Watch-App nicht zuverlässig. Die iPhone-App kann beim Hintergrundbetrieb nicht als durchgehend ausführend vorausgesetzt werden. Deshalb ist die erfolgreiche Ausgabe eines Phasensignals auf beiden Geräten im Hintergrund nicht garantiert. Keine künstliche Hintergrundausführung oder unklare HealthKit-Berechtigung einsetzen.

Automatisierte Tests prüfen Statusabbildung, Live-Signale, unerreichbare Gegenstelle, keine Nachholung verpasster Signale und den unveränderten iPhone-Timer. Simulatoren reichen für Logik und UI, aber nicht als Nachweis physischer Vibration oder zuverlässigen Hintergrundverhaltens. Diese Prüfungen bleiben für echte Geräte offen.

## Festgestellte Grenzen der Umsetzung

Ein bereits unterwegs befindliches Live-Signal kann kurz nach einem Stopp eintreffen, solange die Watch den neueren Stopp-Status noch nicht kennt; die implementierte Frischeprüfung begrenzt das Annahmefenster auf weniger als drei Sekunden bei plausiblen Geräteuhren. Verlorene Signale werden nicht gespeichert oder erneut gesendet. Bei mehrdeutigen iPhone-App-Generationen zeigt die Watch „Stand unsicher“ und gibt bis zum erneuten Öffnen der Watch-App keine Signale aus. Der Nutzer hat diese Einschränkungen akzeptiert.
