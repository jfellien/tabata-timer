# Bildschirm wach halten und Start-Countdown

Nutzer hat die Gestaltung freigegeben („Du kannst frei entscheiden“); folgende Entscheidungen sind meine Calls.

## 1. Bildschirm bleibt während des Trainings an

- Solange ein Training aktiv ist (Countdown, läuft, pausiert, oder Wiederherstellungsfrage), verhindert die iPhone-App die automatische Bildschirmsperre.
- Sobald kein Training mehr aktiv ist (gestoppt, „Fertig“ gewählt) oder das Training beendet ist (Phase „Geschafft“), gilt wieder die normale Sperre des Systems.
- Gilt nur, solange die App im Vordergrund ist; keine Hintergrund-Tricks. Die Watch ist nicht betroffen.

## 2. Countdown vor dem Start

- Nach „Starten“ läuft zuerst ein 3-Sekunden-Countdown „Gleich geht's los“ mit großer 3 · 2 · 1 im Timer-Design (gediegen, Kupfer-Akzent, Reduce Motion beachten).
- Bei 3, 2 und 1 ertönt jeweils ein kurzer, heller Piepton (plus leichte Haptik); bei 0 beginnt das Training mit dem bestehenden Startsignal für „Trainieren“. Dieses Startsignal geht wie jeder Phasenwechsel bestmöglich auch an die Watch.
- Jeder Piepton erklingt genau einmal; verpasste Töne (z. B. App kurz im Hintergrund) werden nicht nachgeholt.
- Während des Countdowns ist „Abbrechen“ möglich: dann startet kein Training, kein Signal. Pause gibt es im Countdown nicht.
- Der Countdown wird nicht gespeichert: Wird die App in diesen 3 Sekunden beendet, startet kein Training.
- Countdown-Dauer fest 3 Sekunden, nicht einstellbar.

## Grenzen

Timerzählung des eigentlichen Trainings, Zyklen, Speicherung und Watch-Protokoll bleiben unverändert. Töne folgen den Systemeinstellungen (Stumm/Lautstärke).
