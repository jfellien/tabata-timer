# Tabata-Timer für iPhone und Apple Watch – Entwurf

## Ziel

Eine App unterstützt Intervalltrainings auf iPhone und Apple Watch gleichzeitig. Das iPhone zeigt den Trainingsfortschritt; beide Geräte signalisieren den Wechsel zwischen Training und Pause. Ein Training kann auf beiden Geräten gestartet werden.

## Erste Version

- Mehrere benannte Trainings dauerhaft anlegen, bearbeiten, löschen und auswählen. Jedes Training hat frei einstellbare Trainingsdauer, Pausendauer und Rundenzahl; alle Werte müssen für einen sinnvollen Ablauf gültig sein.
- Ein Training besteht aus wiederholten Trainings- und Pausenphasen. Vorschlag: Nach der letzten Trainingsphase endet es ohne weitere Pause. Die Gesamtzeit ergibt sich entsprechend.
- Start auf iPhone oder Watch. Beide Geräte zeigen mindestens aktuelle Phase und verbleibende Zeit; das iPhone zusätzlich Runde und Gesamtfortschritt.
- Beide Geräte signalisieren jeden Phasenwechsel und das Trainingsende. Vorschlag: Auf der Watch haptisch, auf dem iPhone akustisch und, soweit vom Gerät und Systemzustand unterstützt, haptisch. Systemeinstellungen und Berechtigungen werden beachtet; die Zuverlässigkeit im Hintergrund wird auf echten Geräten geprüft.
- Ein laufendes Training kann auf beiden Geräten pausiert, fortgesetzt und beendet werden; Aktionen werden bei bestehender Verbindung synchronisiert.
- Gespeicherte Trainings sollen auch auf der Watch auswählbar und startbar sein. Änderungen an Vorlagen werden bei Verbindung übertragen und lokal gespeichert.
- Keine Benutzerkonten, Cloud-Pflicht, Trainingshistorie oder Auswertung von Gesundheitsdaten in der ersten Version. Ob eine Systemberechtigung oder eine Workout-Sitzung für verlässliche Hintergrundsignale erforderlich ist, wird technisch geprüft und transparent gemacht.

## Ansätze und Entscheidung

1. **Timer auf beiden Geräten:** Beide erhalten dieselbe Trainingskonfiguration und den Zeitbezug und berechnen ihren Zustand lokal. Aktionen und Status werden synchronisiert, nicht sekündliche Tick-Nachrichten. Dies ist der gewählte Ansatz: Die Watch kann bei Verbindungsverlust weiterlaufen.
2. **Fernsteuerung eines einzigen Timers:** Weniger lokale Logik, aber stärkere Abhängigkeit von der Verbindung. Wegen der gewünschten unabhängigen Watch-Signale nicht gewählt.

## Ablauf und Synchronisation

- Im Normalfall gibt es eine gemeinsame aktive Sitzung pro Geräte-Paar. Bei gleichzeitigem Start während einer Verbindungstrennung können vorübergehend zwei unabhängige Sitzungen entstehen. Nach Wiederverbindung wird der Konflikt angezeigt und eine Sitzung ausgewählt, statt eine Sitzung stillschweigend zu verwerfen. Ein gemeinsamer Sitzungszustand enthält eine eindeutige ID, die unveränderliche Kopie der beim Start gewählten Konfiguration und den für die Berechnung benötigten zeitlichen Zustand.
- Die Geräte berechnen die aktuelle Phase anhand vergangener Zeit statt anhand gezählter Sekunden. Verzögerte Hintergrundausführung soll den angezeigten Timer nicht nach und nach verschieben. Zeitänderungen, Sperrbildschirm und Wiederaufnahme sind zu testen.
- Bei einer Unterbrechung läuft die Watch lokal weiter und signalisiert Phasenwechsel soweit watchOS dies ermöglicht. Auch das iPhone zeigt seinen lokal berechneten Stand. Nicht zugestellte Aktionen werden nach Wiederverbindung abgeglichen; es gibt keinen Anspruch auf unmittelbare Fernsteuerung ohne Verbindung.
- Für die erste Version muss der Implementierungsplan nachvollziehbare Regeln für widersprüchliche Aktionen und den Abgleich von Vorlagenänderungen festlegen. Ein gelöschter Datensatz darf nicht stillschweigend wiederhergestellt werden; nicht automatisch auflösbare Konflikte werden angezeigt. Eine während der Trennung auf einem Gerät ausgelöste Pause oder ein Stopp wirkt auf dem anderen erst nach dem Abgleich.
- Ein auf der Watch gestartetes Training wird auf dem iPhone sichtbar, sobald die Übertragung möglich ist. Vorlagenänderungen während eines laufenden Trainings ändern nicht dessen Konfiguration.

## Technischer Vorschlag

Native Apps mit Swift und SwiftUI für iOS und watchOS, gemeinsamer plattformübergreifender Timer- und Datenlogik sowie lokaler Speicherung. WatchConnectivity übernimmt den geräteübergreifenden Austausch. Die benötigten watchOS-Hintergrundmechanismen und ihre Grenzen werden vor der eigentlichen Umsetzung auf realer Hardware geprüft; die konkrete Methode und eventuelle Berechtigungen hängen von diesem Ergebnis ab.

## Abnahme

- Unterschiedliche gespeicherte Konfigurationen lassen sich wiederfinden und auf beiden Geräten starten.
- Phase, Runde und Restzeit stimmen nach Start, Pause, Fortsetzung und Wiederverbindung innerhalb einer für den Timer sinnvollen Toleranz überein.
- Beide Geräte signalisieren Phasenwechsel und Trainingsende unter den tatsächlich unterstützten Hintergrundbedingungen. Die Watch setzt ein laufendes Training auch bei unterbrochener Verbindung fort und signalisiert die Wechsel.
- Ein Test deckt die letzte Runde ohne abschließende Pause, ungültige Eingaben, App-Neustart und Synchronisationskonflikte ab. Das Zusammenspiel wird auf echtem iPhone und echter Watch geprüft.

## Offene technische Punkte

Unterstützte Betriebssystemversionen, konkrete Speichertechnik, Synchronisationskonflikte und die zuverlässige watchOS-Hintergrundausführung sind im Umsetzungsplan zu klären. Der Entwurf verspricht keine uneingeschränkten Signale, bevor die Plattformgrenzen überprüft wurden.
