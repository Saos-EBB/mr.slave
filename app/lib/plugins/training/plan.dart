typedef Exercise = ({String name, int sets, String reps});
typedef TrainingDay = ({String title, List<Exercise> exercises});

/// Plan aus `KEVIN.md`, Schlüssel ist der Wochentag (Mo = 1).
const trainingPlan = <int, TrainingDay>{
  2: (
    title: 'Brust + Bizeps',
    exercises: [
      (name: 'Schrägbankdrücken Kurzhantel, 30°', sets: 4, reps: '10-15'),
      (name: 'Brustpresse flach', sets: 3, reps: '10-15'),
      (name: 'Kabel-Fly von unten', sets: 3, reps: '15-20'),
      (name: 'Bizepscurls', sets: 3, reps: '10-15'),
      (name: 'Hammercurls', sets: 2, reps: '12-15'),
      (name: 'Kabelcrunch', sets: 3, reps: '12-15'),
    ],
  ),
  4: (
    title: 'Rücken + Trizeps',
    exercises: [
      (name: 'Latzug', sets: 4, reps: '10-15'),
      (name: 'Rudern am Kabel', sets: 3, reps: '10-15'),
      (name: 'Face Pulls', sets: 3, reps: '15-20'),
      (name: 'Trizepsdrücken am Kabel', sets: 3, reps: '12-15'),
      (name: 'Trizeps über Kopf', sets: 2, reps: '12-15'),
      (name: 'Beinbeuger', sets: 3, reps: '12-15'),
    ],
  ),
  6: (
    title: 'Schultern + obere Brust',
    exercises: [
      (name: 'Schrägbankdrücken Maschine', sets: 3, reps: '10-15'),
      (name: 'Seitheben am Kabel', sets: 4, reps: '15-20'),
      (name: 'Fly auf der Schrägbank', sets: 3, reps: '12-15'),
      (name: 'Rudern mit Brustauflage', sets: 3, reps: '10-15'),
      (name: 'Reverse Fly', sets: 2, reps: '15-20'),
      (name: 'Beinheben', sets: 3, reps: 'max'),
    ],
  ),
};
