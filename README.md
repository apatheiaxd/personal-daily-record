# Personal Daily Record

Catatan harian pribadi: tulis, rekam suara, foto, dan simpan dokumen dalam satu tempat. Aplikasi Android (Flutter + Kotlin).

Semua catatan tersimpan di HP sebagai berkas biasa, satu folder per blok, jadi bisa dibuka dan disalin tanpa aplikasi ini. Tidak ada iklan atau pelacak, dan catatan jalan penuh tanpa akun maupun internet.

## Fitur

- **Blok catatan** berisi tulisan, rekaman, foto, dan dokumen, masing-masing di foldernya sendiri.
- **Rekaman panjang** yang tetap jalan saat layar mati, dan diselamatkan kalau aplikasinya terputus.
- **Hitungan di dalam catatan**: `belanja 25rb + bensin 30k` langsung dijumlahkan.
- **Kunci aplikasi** dengan PIN dan sidik jari.
- **Cadangan** satu berkas, dan pemulihannya.
- **AI dengan kunci API sendiri** (opsional).
- **Rekam lokasi** ke server sendiri (opsional).
- **Halaman harian dan sinkron** dengan server sendiri (opsional): hari, kalender, tugas, kebiasaan, evaluasi, ringkasan, jurnal, transkrip, dan chat.
- **Linimasa**: tempat yang disinggahi dan perjalanan di antaranya, di peta dan sebagai daftar (butuh server dan rekam lokasi).

## Memakai AI

Buka **Settings → AI**, lalu isi:

| Kolom | Isi |
|---|---|
| Alamat API | Alamat dasar penyedia yang mengikuti bentuk API OpenAI, misalnya `https://api.openai.com/v1` |
| Kunci API | Kunci milikmu dari penyedia itu |
| Model teks | Untuk merapikan dan meringkas catatan (`/chat/completions`) |
| Model suara | Untuk mentranskrip rekaman (`/audio/transcriptions`) |

Model di komputer sendiri juga bisa, lewat alamat `http://` di jaringan rumah.

- Tidak ada yang dikirim sebelum kamu menekannya, dan nama tujuannya selalu ditampilkan dulu.
- Hasilnya ditinjau lebih dulu dan ditambahkan di bawah tulisanmu. Tulisan asli tidak diubah.
- Kunci disimpan tersandi lewat Android Keystore dan tidak ikut berkas cadangan.
- Banyak penyedia membatasi rekaman 25 MB, kira-kira 34 menit di aplikasi ini.

## Yang butuh server

Halaman harian, sinkron, rekam lokasi, dan pembaruan mati sampai kamu masuk ke server milikmu, dan servernya **tidak termasuk di repo ini**. Yang dipanggil aplikasi bisa dibaca di [`server.dart`](lib/server.dart), [`sinkron.dart`](lib/sinkron.dart), [`lokasi.dart`](lib/lokasi.dart), [`LokasiInti.kt`](android/app/src/main/kotlin/com/hadi/workspace/LokasiInti.kt), dan [`Pembaru.kt`](android/app/src/main/kotlin/com/hadi/workspace/Pembaru.kt). Tanpa server itu, bagian lain aplikasi tetap berfungsi penuh.

Cara sinkronnya:

- Blok catatan disamakan dua arah selama aplikasi terbuka.
- Isi yang ditulis di dua tempat tidak ditimpa: tulisan HP jadi blok baru berakhiran "(HP)".
- Blok yang dihapus di web hanya ditandai di HP.
- Rekaman, foto, dan dokumen dikirim lewat Wi-Fi, kecuali diubah.

Gambar peta Linimasa diambil dari [OpenStreetMap](https://www.openstreetmap.org/copyright). Server mereka tahu potongan peta yang diminta HP, bukan titik lokasi atau nama tempatmu. Kalau kamu membagikan versi sendiri, ganti nama aplikasi di User-Agent ([`ubin.dart`](lib/ubin.dart)).

## Membangun

Butuh Flutter (Dart 3.12 ke atas) dan Android SDK.

```bash
flutter pub get
flutter build apk --release --split-per-abi
```

APK-nya ada di `build/app/outputs/flutter-apk/`. Untuk menanam alamat server lokasi, tambahkan `--dart-define=ALAMAT_LOKASI=https://alamat-servermu`.

Rilisnya ditandatangani dengan kunci debug di komputermu. Ganti dengan kunci sendiri kalau mau membagikannya, dan simpan kunci itu: Android menolak pembaruan yang tanda tangannya berbeda.

## Menguji

```bash
flutter analyze
flutter test
# halaman web dan sinkron diuji terhadap server aslinya; tanpa PDR_SERVER bagian itu dilewati
cd android && ./gradlew :app:testDebugUnitTest --tests "com.hadi.workspace.*"   # sesudah sekali membangun APK
```
