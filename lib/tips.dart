/// Kumpulan tips yang berputar di layar pembuka.
///
/// SENGAJA dipaku di kode, bukan disimpan sebagai data yang bisa disunting.
/// Isinya milik aplikasi:
/// menjelaskan aplikasi ini sendiri, jadi ia harus ikut berubah bersama
/// kodenya, bukan bersama isi kepala pemakainya.
///
/// Kalau suatu saat tergoda membuatnya bisa disunting: pertimbangkan bahwa
/// tips yang dihapus user berarti petunjuk fitur yang hilang selamanya, dan
/// tips yang dibiarkan basi akan menjelaskan fitur yang sudah tak ada.
library;

class Tips {
  /// Cara memakai Catatan.
  static const penggunaan = <String>[
    'Catatan bisa menjadi jurnal sekaligus kalkulator.',
    'Ketik `25rb + 30rb` di Catatan untuk menghitung nominal dengan cepat.',
    'Gunakan `#` untuk menulis judul di dalam hitungan.',
    'Gunakan `[]` untuk angka pembanding yang tidak ingin masuk total.',
    'Gunakan `=` di awal untuk memaksa satu baris dibaca sebagai rumus.',
    'Tidak perlu memasukkan angka ke kolom khusus. Tulis saja seperti manusia.',
    'Pin catatan yang sering kamu buka agar tetap berada di atas.',
    'Merekam sambil layar mati itu wajar. Notifikasinya yang jadi buktinya.',
    'Satu blok Catatan, satu folder. Isinya rekaman, foto, dan catatan.txt.',
    'Kamera di blok Catatan: papan tulis dulu, salin belakangan.',
  ];

  /// Halaman dari web dan sinkronnya (sejak 9.4.0).
  static const web = <String>[
    'Masuk sekali dengan kode WhatsApp, lalu semua halaman web ada di sidebar.',
    'Kalender punya dua muka: Event untuk rencana, Catatan untuk yang sudah terjadi.',
    'Usap Kalender ke kiri atau kanan untuk pindah minggu.',
    'Blok Catatan disamakan dengan web selama aplikasi terbuka.',
    'Satu blok ditulis di HP dan web sekaligus? Tidak ada yang ditimpa. Tulisan HP jadi blok baru.',
    'Tidak ada sinyal? Tulis saja. Dikirim begitu tersambung lagi.',
    'Rekaman, foto, dan dokumen menunggu Wi-Fi. Bisa diubah di Pengaturan web.',
    'Blok yang dihapus di web cuma ditandai di HP. Kamu yang memutuskan.',
    'Linimasa menggambar harimu di peta. Beri nama tempatnya sekali, hari lain ikut mengenali.',
    'Halaman yang pertama terbuka bisa kamu pilih di Pengaturan web.',
    'Berkas transkrip bisa dimasukkan dari halaman Rekaman.',
  ];

  static const harian = <String>[
    'Ada ide yang belum sempat kamu tulis? Buka Catatan.',
    'Jangan biarkan sesuatu yang penting hanya tinggal di kepala.',
    'Tulis apa yang harus dilakukan sebelum memikirkan bagaimana melakukannya.',
    'Rekaman kuliah tadi sudah diberi nama bloknya?',
    'Sudah lihat Kalender hari ini?',
    'Tutup harimu dengan satu menit di Evaluasi.',
  ];

  static const keamanan = <String>[
    'PIN adalah pintu, bukan brankas.',
    'Data aplikasi tidak dienkripsi oleh kunci aplikasi.',
    'Jangan gunakan PIN yang sama dengan PIN paling pentingmu.',
    'Aktifkan sidik jari kalau ingin membuka aplikasi lebih cepat.',
    'Backup data sebelum mengganti perangkat.',
    'Jangan anggap backup sebagai pengganti kewaspadaan.',
    'Bebaskan aplikasi ini dari penghemat baterai kalau sering merekam panjang.',
    'Autostart pabrikan tak bisa diperiksa dari dalam aplikasi. Cek sendiri di Settings.',
  ];

  static const cadangan = <String>[
    'Backup sebelum melakukan perubahan besar.',
    'Folder blok Catatan boleh kamu atur sendiri. Folder Data jangan disentuh.',
    'Simpan backup di tempat yang berbeda dari HP ini.',
    'Yang belum tersinkron dan belum dibackup tidak punya salinan di mana pun.',
    'Berkas yang kamu salin sendiri ke folder blok akan ikut terbaca.',
    'Entri yang berkasnya sudah kamu pindah tak akan tertinggal jadi baris mati.',
    'Folder Data/Arsip-lama boleh kamu hapus sendiri, atau lewat tombol Bersihkan file lama di Settings.',
    'Reset di Settings memindahkan datanya ke Data/Arsip-lama lebih dulu, jadi tak ada yang dihapus keras.',
    'Backup membawa teks catatan. Rekaman dan foto di Data/Catatan salin sendiri.',
  ];

  static const santai = <String>[
    'Catatan yang bagus lebih murah daripada mengandalkan ingatan.',
    'Satu langkah kecil tetap sebuah langkah.',
    'Kamu tidak harus menyelesaikan semuanya hari ini.',
    'Kalau layar ini terlalu lama, berarti sesuatu sedang dihitung.',
    'Tenang. Tulisanmu selalu disimpan di HP lebih dulu.',
    'Jangan khawatir, ini bukan loading Windows XP.',
    'Siap untuk hari ini?',
  ];

  /// Seluruh tips dalam satu daftar datar.
  static const semua = <String>[
    ...penggunaan,
    ...web,
    ...harian,
    ...keamanan,
    ...cadangan,
    ...santai,
  ];

  static int get jumlah => semua.length;
}
