# Zeiteinheiten im Trainingseditor

## Ziel

„Belastung“ im Trainingseditor in „Trainieren“ umbenennen. Für Trainings- und Pausenzeit jeweils unabhängig Sekunden oder Minuten auswählen. Beim Wechsel wird die Zahl umgerechnet, die eingestellte Dauer bleibt sekundengenau erhalten. Minutenwerte werden bei Bedarf auf zwei Nachkommastellen angezeigt; 20 Sekunden erscheinen beispielsweise als 0,33 Minuten. Auf- und Abrunden der Anzeige darf die gespeicherte Dauer nicht unbeabsichtigt verändern. Der Timer arbeitet weiterhin mit ganzen Sekunden.

## Ansatz und Grenzen

Die bisherige permanente Beschriftung und das bestehende Datenmodell bleiben erhalten. Für jede Zeit eine eigene Einheitenwahl ergänzen; Runden bleiben unverändert. Nach manueller Eingabe einer Minuten-Dezimalzahl wird auf die nächste volle Sekunde gerundet und ein nichtpositiver bzw. zu großer Wert weiterhin abgelehnt. Dezimaltrennzeichen sollen der Gerätesprache entsprechen. Bestehende gespeicherte Trainings behalten ihre exakten Zeiten; bei erneutem Öffnen darf eine passende Anzeigeeinheit aus der vorhandenen Dauer abgeleitet werden. Die Auswahl der Anzeigeeinheit muss nicht separat gespeichert werden.

Alternative ganzzahlige Minuten wären zwar einfacher, könnten aber bereits gespeicherte Sekundenwerte beim Umschalten nicht unverändert darstellen und wurden daher verworfen.

## Prüfung

Unabhängige Einheitenwahl; 20 Sekunden → 0,33 Minuten → 20 Sekunden; 60 Sekunden → 1 Minute; Minutenwerte speichern und erneut öffnen; vorhandene Trainings, Rundenzahl und Validierung unverändert. UI-Beschriftung und Einheitenwahl auch nach Eingaben sichtbar.
