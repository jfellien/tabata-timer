# Zyklen mit Erholungspause

## Ziel

Ein ganzes Training (Runden aus Trainieren und Pause) lässt sich mehrfach als **Zyklen** wiederholen. Zwischen zwei Zyklen liegt eine eigene, einstellbare **Erholungspause**.

## Bestätigtes Verhalten

- Editor: Felder **Zyklen** (Standard 1, ganze Zahl ≥ 1) und **Erholungspause** (Standard 60 Sekunden, Einheit Sekunden/Minuten wie bei Trainieren/Pause, sekundengenau gespeichert). Bei 1 Zyklus ist die Erholungspause ausgegraut, bleibt aber gespeichert.
- Ablauf je Zyklus wie bisher: Runden aus Trainieren und Pause, ohne Pause nach der letzten Runde des Zyklus. Zwischen zwei Zyklen folgt die Erholungspause statt der Rundenpause. Nach dem letzten Zyklus endet das Training direkt.
- Gesamtdauer = Zyklen × (Rundenzeit) + (Zyklen − 1) × Erholungspause.
- Timer: zeigt „Runde r von n · Zyklus z von m“; die Erholungspause ist eine eigene Phase „Erholung“ in ruhigem Blaugrau, immer auch als Text.
- Signale: Beginn und Ende der Erholung lösen wie andere Phasenwechsel Ton/Haptik auf dem iPhone aus und werden bestmöglich an die Watch gesendet. Die Watch zeigt zusätzlich den Zyklus.
- Bestehende gespeicherte Trainings erhalten automatisch 1 Zyklus und 60 Sekunden Erholung und verhalten sich unverändert.
- Liste und Editor-Vorschau berücksichtigen Zyklen und Erholung in Ablaufleiste und Gesamtdauer.

## Ansatz

Bestehendes Modell und Zeitachse um Zyklen und die Phase „Erholung“ erweitern. Verworfen: Runden einfach vervielfachen – keine Zyklusanzeige und keine eigene Erholungspause möglich.

## Grenzen

iPhone bleibt alleinige Steuerung; Watch bleibt reine Anzeige mit bestmöglichen Signalen. Bisherige Watch-Einschränkungen gelten unverändert. Signalwechsel dürfen über Zyklusgrenzen nicht doppelt oder gar nicht erkannt werden, auch wenn sich Rundennummern wiederholen.
