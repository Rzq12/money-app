# Aplikasi Android & iOS

Kasku+ versi HP adalah aplikasi **Flutter** di folder [`mobile/`](mobile/README.md), untuk Android dan iOS. Datanya sama dengan versi web: tabel Supabase yang sama dan sinkron dua arah. Setiap fitur ada di web dan HP; statusnya di [docs/PARITY.md](docs/PARITY.md).

Sampai versi 1.0.2, aplikasi HP dibuat dengan Capacitor, yaitu kode web yang dibungkus jadi aplikasi. Mulai 1.1.0 aplikasinya Flutter, dengan app id (`com.kasku.plus`) dan kunci tanda tangan yang sama. Karena itu APK baru terpasang sebagai pembaruan di atas yang lama. Riwayat pindahnya ada di [rencana migrasi](docs/superpowers/plans/2026-11-19-flutter-mobile-migration.md).

## Persiapan dan perintah

Lihat [mobile/README.md](mobile/README.md): cara memasang Flutter, mengisi `env/dev.json`, lalu `flutter run`, `flutter test`, dan `flutter build apk`.

## Rilis APK lewat GitHub Releases

Setiap tag versi yang di-push otomatis menjadi rilis berisi APK yang siap diunduh dan dipasang:

```bash
git tag v1.1.0
git push origin v1.1.0
```

Workflow `.github/workflows/release.yml` membangun APK Flutter bertanda tangan, lalu membuat rilis **Kasku+ 1.1.0**. Rilis itu berisi `kasku-plus-1.1.0.apk` dan file `.sha256`. Unduh dari halaman **Releases** di GitHub. Saat pertama memasang, izinkan *Instal aplikasi tidak dikenal* untuk browser atau file manager di HP.

- **Versi** diambil dari tag: `v1.2.3` menjadi versi `1.2.3` dengan versionCode `10203`. Tag baru harus lebih tinggi dari sebelumnya, minor dan patch di bawah 100, dan versinya harus di atas rilis Capacitor terakhir (1.0.2). Jadi rilis Flutter pertama adalah **v1.1.0** atau lebih.
- **Catatan rilis** diambil dari [`.github/release-notes.md`](.github/release-notes.md). Isinya meminta pengguna versi lama membuka aplikasi lamanya sekali dalam keadaan online sebelum memperbarui. Aplikasi Flutter tidak bisa membaca perubahan yang belum terkirim di aplikasi Capacitor. Pertahankan catatan ini selama masih ada pengguna 1.0.x.
- **Pemeriksaan di workflow:** APK harus ditandatangani kunci rilis (bukan kunci debug), dan id serta versinya harus benar. Kalau tidak, rilis gagal.
- **Secret** yang dibutuhkan di repo (*Settings > Secrets and variables > Actions*):
  - `VITE_SUPABASE_URL` dan `VITE_SUPABASE_ANON_KEY`: DB yang dipakai APK rilis. Diteruskan ke Flutter sebagai `SUPABASE_URL` dan `SUPABASE_ANON_KEY`.
  - `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`: kunci tanda tangan.
- **Kunci tanda tangan (keystore) tidak boleh hilang atau diganti.** Android hanya mau memasang pembaruan yang ditandatangani kunci yang sama. Tanpa kunci lama, pengguna harus menghapus aplikasi (dan data lokalnya) dulu. Simpan file keystore dan kata sandinya di tempat aman di luar repo. `mobile/android/app/build.gradle.kts` membaca kunci dari variabel `KASKU_KEYSTORE_FILE`, `KASKU_KEYSTORE_PASSWORD`, `KASKU_KEY_ALIAS` dan `KASKU_KEY_PASSWORD`. Tanpa variabel itu, build release lokal memakai kunci debug.

## Rilis ke toko aplikasi

- **Android:** `flutter build appbundle --release` dengan variabel keystore yang sama dan `--dart-define-from-file=env/prod.json`, lalu unggah `.aab` ke Google Play Console.
- **iOS:** buka `mobile/ios/Runner.xcworkspace` di Xcode. Pilih Team di *Signing & Capabilities* (bundle id `com.kasku.plus`), lalu *Product > Archive* dan unggah ke App Store Connect. iOS tidak bisa dipasang dari file seperti APK.

## Ikon dan splash

Sumber ukuran penuhnya ada di `mobile/branding/`. File ini dibuat ulang oleh `scripts/icons.mjs` setiap `npm run build`. Ikon dan splash yang dipakai aplikasi berasal dari sana dan sama dengan aplikasi Capacitor:

- **Android:** `mobile/android/app/src/main/res/` berisi `mipmap-*` (ikon peluncur, termasuk adaptive icon) dan `drawable-*` (`splash.png` per kepadatan, orientasi, dan mode gelap).
- **iOS:** `mobile/ios/Runner/Assets.xcassets/` berisi `AppIcon` (satu gambar 1024 px) dan `LaunchImage` (logo di latar #171717).

Jika logo berubah, buat ulang ukuran-ukuran itu dari `mobile/branding/`, misalnya dengan [flutter_launcher_icons](https://pub.dev/packages/flutter_launcher_icons) dan [flutter_native_splash](https://pub.dev/packages/flutter_native_splash).

## CI

`.github/workflows/flutter.yml` berjalan untuk setiap PR dan setiap push ke `main` yang menyentuh `mobile/`. Isinya:

- `flutter analyze` dan `flutter test`.
- Cek ikon hasil generate.
- Build APK debug, yang bisa diunduh dari tab Actions.
- Build iOS untuk simulator.
