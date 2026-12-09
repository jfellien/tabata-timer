# Sperrbildschirm: Workout-Hintergrund und Live Activity

## Ziel

Auch bei gesperrtem iPhone läuft das Training weiter: Phasen, Pieptöne und Signale wie im Vordergrund, und Sperrbildschirm sowie Dynamic Island zeigen den aktuellen Stand.

## Bestätigte Entscheidung

Variante 1 vom Nutzer gewählt: Die App startet zum Training eine Workout-Session (HealthKit, `HKWorkoutSession` auf dem iPhone, ab iOS 26) und darf damit legitim im Hintergrund laufen. Verworfen: Hintergrund-Audio als Trick (Akku, Unterbrechungen) und reine Benachrichtigungen (Phase veraltet, Banner-Flut).

## Verhalten (meine Calls, dem Nutzer vorgestellt)

- Workout-Session beginnt mit dem Start-Countdown und endet bei Stopp, Abbruch oder „Fertig“. Pause/Fortsetzen pausiert/setzt die Session fort.
- Training wird **nicht** in Apple Health gespeichert. Abgefragt wird nur das für die Session nötige Minimum (Schreiben von Workouts), mit verständlichem deutschem Begründungstext.
- Ohne Health-Freigabe, auf iOS < 26 oder bei Fehlern läuft alles wie bisher im Vordergrund; die App zeigt einmalig einen dezenten Hinweis, dass Sperrbildschirm-Betrieb dann nicht möglich ist. Das Training selbst startet trotzdem.
- Im Hintergrund laufen Timer, Phasenwechsel, Pieptöne (letzte 3 Sekunden), iPhone-Signale und Watch-Signale wie im Vordergrund. Der Ablauf wird vom Coordinator getaktet, nicht von der Ansicht.
- Live Activity (Sperrbildschirm und Dynamic Island) im gediegenen Stil: Trainingsname, Phase als Text und Farbe, Restzeit der Phase (systemseitig weiterlaufend), Runde und – bei mehreren Zyklen – Zyklus. Countdown-Phase „Gleich geht's los“. Pausiert: eingefrorene Zeit mit „Pausiert“. Nach dem Ende kurz „Geschafft“, dann verschwindet sie. Keine Bedienknöpfe in der Live Activity.
- Bildschirm-wach-Verhalten im Vordergrund bleibt unverändert.

## Grenzen

Funktioniert nur, wenn das kostenlose Apple-Konto HealthKit erlaubt und iOS die Session im Hintergrund hält – das wird zuerst auf dem iPhone des Nutzers geprüft. Fällt das aus, folgt Variante 2 (Hintergrund-Audio) als neue Entscheidung. Die systemseitige Restzeit-Anzeige der Live Activity kann sich um bis zu eine Sekunde von der App-Anzeige (19 … 0) unterscheiden. Watch-App unverändert.
