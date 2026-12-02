/// Bir gecenin evrelerinin nereden geldiği. Öncelik (ISKELET V9):
/// [health] > [movement] > [diary] > [duration].
enum StageSource {
  /// Eski davranış: evreler yatakta geçen süreden tahmin edilir.
  duration,

  /// Sabah günlüğü girildi: evreler toplam uykudan (TST) tahmin edilir.
  diary,

  /// Uyku modunda telefon hareketinden tahmin edildi.
  movement,

  /// Sağlık uygulamasından okunan, cihazın ölçtüğü evreler.
  health,
}
