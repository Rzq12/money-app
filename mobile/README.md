# Kasku+ (Flutter)

Aplikasi Android dan iOS Kasku+ dalam Flutter. Datanya sama dengan versi web (tabel Supabase yang sama). Rencana migrasinya ada di [docs/superpowers/plans/2026-11-19-flutter-mobile-migration.md](../docs/superpowers/plans/2026-11-19-flutter-mobile-migration.md).

## Persiapan

1. Pasang [Flutter](https://docs.flutter.dev/get-started/install) versi stable.
2. Salin `env/example.json` menjadi `env/dev.json` (DB dev) dan, nanti, `env/prod.json` (DB prod). Isi `SUPABASE_URL` dan `SUPABASE_ANON_KEY`. Kedua file ini tidak ikut di-commit.

## Perintah

Jalankan dari folder `mobile/`:

| Perintah | Fungsi |
| --- | --- |
| `flutter test` | Semua test |
| `flutter analyze` | Cek kode |
| `flutter run --dart-define-from-file=env/dev.json` | Jalankan di emulator/HP dengan DB dev |
| `flutter build apk --dart-define-from-file=env/prod.json` | Build APK dengan DB prod |

## Isi folder

- `lib/data/`: penyimpanan lokal (`store.dart`), file di perangkat (`disk.dart`), data awal, format uang
- `lib/sync/`: REST ke Supabase (`api.dart`), login (`session.dart`), pemetaan tabel (`kinds.dart`), sinkron dua arah (`sync.dart`)
- `lib/screens/`, `lib/widgets/`: tampilan
- `lib/data/notif.dart`, `lib/data/notif_reader.dart`, `android/.../Notif*.kt`: transaksi dari notifikasi bank/e-wallet (lihat di bawah)
- `test/sync/fake_postgrest.dart`: server Supabase tiruan untuk test sinkron

## Transaksi dari notifikasi (Android)

Lainnya → Notifikasi transaksi. `NotifService.kt` menangkap notifikasi dari aplikasi yang dipilih, `NotifParser.kt` membacanya dengan parser Dart (`notifMain` di `lib/main.dart`) walau aplikasinya ditutup, lalu `NotifNotice.kt` menampilkan notifikasi dengan tombol Tambahkan dan Tidak. Yang disetujui masuk ke buku saat aplikasi berjalan atau dibuka lagi; hanya aplikasi itu sendiri yang menulis buku. Saat Android menyambungkan lagi pembacanya (setelah aplikasi diperbarui atau dimatikan), notifikasi yang masih tampil di layar ikut diperiksa.

- Kalimat notifikasi bank yang belum terbaca: tambahkan contohnya di `test/data/notif_test.dart`, lalu sesuaikan `lib/data/notif.dart`.
- Coba di emulator tanpa aplikasi bank: tautkan aplikasi apa pun, ganti nama paketnya menjadi `com.android.shell` di `shared_prefs/notif_reader.xml` (build debug, lewat `run-as`), lalu `adb shell "cmd notification post -t BCA uji 'Pembayaran Rp 25.000 di KOPI berhasil'"`.
