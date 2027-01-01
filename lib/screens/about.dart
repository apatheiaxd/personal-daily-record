import 'package:flutter/material.dart';

import 'faq.dart';
import '../theme.dart';

const kVersi = '9.7.0';

/// Riwayat versi, terbaru di atas.
///
/// Ditulis tangan, bukan dihasilkan dari commit: aplikasi ini tak punya repo
/// git, dan daftar yang menyalin pesan commit apa adanya selalu berisi hal yang
/// tak berarti apa-apa bagi pemakainya. Yang dicatat di sini adalah apa yang
/// BERUBAH DARI SISI PEMAKAI — termasuk bug, karena bug yang disembunyikan
/// membuat orang mengira dirinya yang salah pakai.
const kRiwayat = <(String, String, List<String>)>[
  // 9.7.0: Timeline Google Maps, menyusul yang sudah ada di web.
  (
    '9.7.0',
    'Timeline seperti Google Maps',
    [
      'Linimasa membedakan jenis perjalanan: naik motor, mobil, kereta, feri, '
          'dan seterusnya, juga tempat di dalam tempat',
      'impor dan ekspor Timeline.json di Pengaturan, bagian Lokasi. Bentuknya '
          'sama dengan yang dikeluarkan Google Maps',
      'daftar Tempat tetap ringan walau isinya ratusan tempat. Pin yang '
          'bertumpuk muncul saat petanya didekatkan',
      'tempat yang belum kamu beri nama bisa memakai nama dari peta, '
          'misalnya kantor, hotel, atau bandara. Muncul begitu servermu '
          'mengirimkannya; kamu tinggal menyetujui atau menggantinya',
      'tempat yang dikenal Google bisa dibuka di Google Maps dari dialog '
          'namanya',
    ],
  ),
  // 9.6.0: dua fitur, menyusul yang sudah ada di web.
  (
    '9.6.0',
    'Tempat yang kamu kunjungi, dan kapan saja',
    [
      'Linimasa punya tampilan Tempat: semua tempat yang pernah kamu '
          'singgahi, yang paling sering di atas. Ketuk angkanya untuk melihat '
          'hari, jam, dan tanggal tiap kunjungan. Ketuk kunjungannya untuk '
          'membuka hari itu di peta',
      'batas singgah bisa dipilih di Pengaturan, bagian Lokasi: sesudah diam '
          '5, 10, 15, atau 30 menit. Mengubahnya menghitung ulang yang sudah '
          'terekam',
    ],
  ),
  // 9.5.1: satu perbaikan.
  (
    '9.5.1',
    'Kabar versi baru tidak terlewat lagi',
    [
      'perbaikan: versi baru sekarang juga diperiksa saat kamu kembali ke '
          'aplikasi, bukan hanya saat aplikasinya dibuka dari keadaan tertutup',
      'pembaruan cukup dengan masuk ke web. Rekam lokasi tidak harus '
          'tersambung, dan tombol Periksa pembaruan selalu ada di Settings',
    ],
  ),
  // 9.5.0: satu fitur sejak 9.4.2.
  (
    '9.5.0',
    'Linimasa: harimu di peta',
    [
      'halaman Linimasa: tempat yang kamu singgahi dan perjalanan di '
          'antaranya, di peta dan sebagai daftar. Ketuk barisnya untuk melihat '
          'letaknya, ketuk pensil untuk memberi nama tempat',
      'kotak Lokasi di Hari ini punya tombol Peta',
      'menghapus riwayat lokasi ikut membuang peta dan salinan halaman yang '
          'tersimpan di HP',
    ],
  ),
  // 9.4.2: teks yang ketinggalan dari 9.4.0. 9.4.1 hanya sempat jadi berkas.
  (
    '9.4.2',
    'Teks layar pembuka mengikuti isi aplikasi yang sekarang',
    [
      'tips di layar pembuka sekarang juga menjelaskan halaman web, sinkron, '
          'dan menulis tanpa sinyal. Dua tips yang sudah tidak benar diganti',
      'penjelasan di About ikut diperbarui',
    ],
  ),
  // 9.4.0: sebelas fitur sejak 8.3.2 (8.3 ke 8.9, lalu 9.0 sampai 9.4).
  (
    '9.4.0',
    'Semua halaman web masuk ke aplikasi, dan catatan tersinkron',
    [
      'masuk sekali dengan kode WhatsApp, lalu sepuluh halaman web ada di '
          'sidebar: Hari, Kalender, Tugas, Kebiasaan, Evaluasi, Ringkasan, '
          'Jurnal, Rekaman, Chat, dan pengaturan web',
      'pencarian isi rekaman dan jurnal, dan transkrip bisa dimasukkan dari '
          'berkas di HP',
      'sinkron: blok Catatan jalan dua arah dengan web. Kalau satu blok '
          'ditulis di dua tempat, tulisan HP jadi blok baru, tidak ada yang '
          'ditimpa',
      'blok yang dihapus di web cuma ditandai di HP. Kamu yang memilih: hapus '
          'juga, atau kirim lagi',
      'rekaman, foto, dan dokumen dikirim lewat Wi-Fi kecuali kamu mengubahnya. '
          'Yang besar dilanjutkan dari potongan terakhir',
      'tanpa jaringan, halaman web menampilkan salinan terakhir dan tulisanmu '
          'antre sampai tersambung',
      'rekam lokasi memakai masuk yang sama, tidak perlu kode kedua',
      'Catatan tetap jalan penuh tanpa masuk ke web',
    ],
  ),
  // 8.3.2: tiga fitur sejak 8.0.0, lalu dua perbaikan.
  (
    '8.3.2',
    'Rekam lokasi, AI dengan kunci sendiri, dan pembaruan lewat server',
    [
      'rekam lokasi: mencatat di mana kamu berada, juga saat aplikasi ditutup '
          'dan sesudah HP dinyalakan ulang, lalu mengirimnya ke servermu. '
          'Mati sampai HP disambungkan di Settings. Jeda dan selangnya bisa '
          'diubah dari HP maupun dari web',
      'AI: isi alamat, kunci API, dan nama model milikmu sendiri di Settings, '
          'lalu transkrip rekaman, rapikan, atau ringkas catatan. Hasilnya '
          'ditinjau dulu dan ditambahkan di bawah, tulisan aslinya tidak '
          'diubah',
      'pembaruan: HP yang sudah tersambung bisa mengambil versi baru dari '
          'server. Catatan dicadangkan ke folder Download sebelum dipasang',
      'perbaikan: menghapus blok dari dalam catatan sekarang ikut menghapus '
          'rekaman, foto, dan dokumennya. Sebelumnya berkasnya tertinggal '
          'dan bisa muncul lagi di blok lain',
      'perbaikan: blok baru tidak lagi memakai nama yang sudah ada. Dua blok '
          'bernama sama dulu berbagi satu folder. Yang terlanjur kembar '
          'dipisah saat aplikasi dibuka, tanpa menghapus berkas',
    ],
  ),
  // 8.0.0: rilis matang ke-8. Bukan fitur baru, tapi pemangkasan besar atas
  // perintah Hadi (21 Nov 2026): yang dipakai tinggal Catatan.
  (
    '8.0.0',
    'Tinggal Catatan: Workspace, Koleksi, Sholat, dan Personalitas dihapus',
    [
      'aplikasi tinggal satu halaman, Catatan. Usap antarhalaman dan titik '
          'penunjuk halaman ikut hilang',
      'Workspace, Koleksi (task, daftar, Quote, FYI, Self Affirmation), '
          'Sholat, dan Personalitas dihapus. Tema yang sudah kamu pilih '
          'tetap dipakai, tapi tak bisa diubah lagi',
      'semua notifikasi dan alarm dihapus: pengingat task, alarm koleksi, '
          'pengingat berkala, dan alarm sholat',
      'data fitur yang dihapus ikut dihapus saat update: folder Data/Todo, '
          'Data/Koleksi, snapshot harian, dan setelan sholat. Data/Catatan '
          'dan Data/Arsip-lama tidak disentuh',
      'tutorial pemasangan pertama dan impor teks lewat lembar berbagi '
          'dihapus. Menitipkan dokumen ke blok catatan tetap ada',
      'Backup tinggal membawa catatan dan setelan. Cadangan lama tetap bisa '
          'dipulihkan, tapi task, koleksi, dan snapshot di dalamnya '
          'dilewati',
    ],
  ),
  // Sepuluh fitur dan satu perbaikan sejak 6.6.2 (rilis sungguhan terakhir),
  // dihitung satu per satu: 6.7.0, 6.8.0, 6.9.0, lalu 7.0.0 (tak ada digit
  // 10), terus sampai 7.6.0, lalu satu perbaikan jadi 7.6.1. Konvensi butir
  // sama seperti di bawah.
  //
  // Dua hal yang SENGAJA tidak dihitung terpisah: Saldo berjalan di Settings
  // yang kini ikut transaksi hari ini (akibat saldo awal akun, ditulis sebagai
  // butir lanjutan), dan Ke Financial di Catatan yang tak lagi buntu tanpa
  // block Financial (akibat form Catat transaksi). Tak ada fitur ke-11 di
  // sini: Reset hanyalah satu bagian Settings walau tombolnya tiga, dan
  // pemindahan data keuangan lama adalah bagian dari butir catat transaksi.
  (
    '7.6.1',
    'Financial punya akun, kategori, dan grafik; task bisa dipindah, '
        'diurutkan, dan diingatkan',
    [
      'ubah jenis task: menu task punya baris Ubah jenis. Once bisa jadi '
          'Loop dengan frekuensi Setiap hari atau Hari tertentu, dan Loop '
          'bisa jadi Once. ID, teks, dan Riwayat task tidak berubah. Loop '
          'yang sudah dicentang untuk siklus ini dianggap selesai saat jadi '
          'Once: dialognya memperingatkan lebih dulu dan tombolnya berlabel '
          'Ubah dan selesaikan, tanpa menghitung penyelesaiannya dua kali. '
          'Pesan di bawah layar menawarkan Batalkan selama empat detik',
      'pindah task antar block: menu task punya Pindah ke block lain, yang '
          'menampilkan To Do Block aktif lainnya. Status task ikut pindah '
          '(terbuka atau tertutup, siklus, jumlah penyelesaian, dan '
          'pengingatnya), tetapi Riwayat penyelesaian lamanya tetap di block '
          'asal. Urutan manual dan semat dikosongkan di tempat baru. Berkas '
          'block tujuan ditulis lebih dulu, jadi kalau aplikasi mati di '
          'tengah, task tidak hilang. Ada Batalkan',
      'urutan manual dan semat: Atur urutan di menu task atau menu block '
          'membuka halaman Urutan task. Tekan lama sebuah task lalu seret '
          'untuk mengubah urutannya di tampilan Daftar. Semat menaruh task di '
          'atas daftar block dan menandainya, dan Lepas semat mengembalikannya '
          'ke tempat urutannya. Task baru masuk di bawah. Timeline tetap '
          'menurut umur, dan widget layar utama tidak berubah',
      'pengingat per block dan per task: menu block punya Pengingat block, '
          'menu task punya Pengingat task. Kamu memilih Jam pengingat, lalu '
          'Setiap hari atau Hari tertentu. Notifikasi hanya berbunyi kalau '
          'masih ada task terbuka (untuk block) atau task itu sendiri masih '
          'terbuka. Pengingat tidak mencentang dan tidak mengubah apa pun. '
          'Kalau HP mati tepat di jamnya, pengingat disusul begitu HP menyala, '
          'tetapi hanya bila terlambat paling lama sepuluh menit. Sakelar '
          'Pengingat task di Settings, bagian Workspace, mematikan semuanya '
          'tanpa menghapus setelan tiap pengingat',
      'akun di Financial: tombol Kelola akun menambah akun Cash, Bank, atau '
          'Kartu kredit, lengkap dengan saldo awal yang boleh negatif untuk '
          'utang kartu. Saldo awal bukan pemasukan, dan saldo gabungan tetap '
          'satu angka yang sama dengan jumlah saldo semua akun. Akun hanya '
          'bisa diarsipkan kalau saldonya nol, dan bisa dipulihkan dari Akun '
          'arsip. Kalau belum ada akun, Dompet (Cash) dibuat otomatis saat '
          'transaksi pertama dicatat',
      'Transfer antar akun belum didukung, jadi yang ada hanya Pengeluaran '
          'dan Pemasukan',
      'kategori dan sub-kategori: tombol Kelola kategori mengatur kategori '
          'Pengeluaran dan Pemasukan, masing-masing dengan sub-kategori. '
          'Daftar awalnya (Food, Car/Motor, Education, Living, Social, Income, '
          'dan Others, berbahasa Inggris) bisa ditambah, diganti nama, dan '
          'diarsipkan. Yang diarsipkan tidak dihapus, jadi transaksi lama '
          'tetap punya nama kategorinya, dan bisa dipulihkan dari Kategori '
          'arsip',
      'catat transaksi: tombol Catat transaksi di Financial, ikon cepat di '
          'bilah atas, dan Ke Financial di Catatan membuka form yang sama: '
          'Pengeluaran atau Pemasukan, kategori, akun, catatan, jam, dan '
          'nominal. Nominal boleh ditulis seperti 10K + 23.500; satu potongan '
          'yang tak terbaca menolak seluruhnya, dan nominal di atas '
          '999.999.999.999.999 ditolak. Tanggalnya hari di Workspace dan tak '
          'bisa diganti. Sesudah Simpan, pesan Tercatat menawarkan Batalkan. '
          'Log transaksi serta ekspor CSV dan JSON kini memuat akun dan '
          'kategori. Transaksi yang sudah tercatat belum bisa disunting',
      'Data keuangan lama dipindahkan sekali saja ke Data/Arsip-lama, bukan '
          'dihapus: salinan state.json (state-sebelum-keuangan.json) dan '
          'transaksi, saldo, serta ringkasan hari yang berisi uang '
          '(financial-lama.json), dengan README.txt. Sesudahnya Financial '
          'mulai dari nol: saldo 0, tanpa transaksi, dan akun Dompet dibuat '
          'saat transaksi pertama. Hari yang sudah dibekukan tetap utuh di '
          'History dan di snapshotnya, tetapi tidak lagi ditampilkan di '
          'Financial. Wishlist tidak ikut dipindahkan. Kalau pemindahan '
          'gagal, tidak ada yang berubah dan pencatatan dikunci dengan '
          'penjelasan sampai aplikasi dibuka lagi',
      'Saldo berjalan di Settings, bagian Data, kini ikut transaksi hari ini, '
          'sama dengan angka di Financial',
      'grafik pie dan batang: pie per kategori untuk Pengeluaran atau '
          'Pemasukan, dengan legenda berisi nominal dan persen (paling banyak '
          'enam kategori, sisanya digabung jadi Lainnya). Batang masuk lawan '
          'keluar tampil Per hari dalam satu bulan atau Per bulan dalam satu '
          'tahun. Periodenya Bulan ini, Bulan lalu, atau Pilih bulan, dan '
          'bulannya mengikuti hari di Workspace. Panelnya ada di Statistics '
          'dan di lipatan Per kategori di Financial',
      'Rincian kategori untuk pie dibaca dari snapshot hari yang berisi uang. '
          'Hari yang snapshot-nya tak terbaca dilaporkan di bawah pie, tidak '
          'dilewati diam-diam',
      'halaman Statistics dirombak: kartu bacaan Quote, FYI, dan Self '
          'Affirmation tetap di puncak, disusul bagian To Do dengan pilihan '
          'rentang 7 hari, 30 hari, atau Semua, lalu bagian Keuangan dengan '
          'ringkasan Masuk, Keluar, dan Selisih, pie, dan batang. Judul kartu '
          'yang terlalu panjang dipersingkat (Per hari, Menganggur) supaya '
          'tidak meluber di layar sempit atau huruf besar',
      'reset data di Settings: bagian Reset data punya tiga tombol, Reset '
          'Financial, Reset Workspace, dan Reset Catatan. Masing-masing '
          'meminta kata RESET diketik persis dan hanya menyentuh satu jenis '
          'data. Sebelum apa pun dikosongkan, isinya dipindahkan dulu ke '
          'Data/Arsip-lama/<waktu>-reset-<jenis> bersama salinan state.json, '
          'jadi tidak ada yang dihapus keras. Reset Financial mengosongkan '
          'transaksi, saldo, akun, dan kategori; Wishlist tidak ikut',
      'Reset Catatan ditolak selagi ada rekaman yang sedang berjalan. Kalau '
          'folder Data/Todo atau Data/Catatan gagal dipindahkan, pesan di '
          'puncak Settings menyebutnya dan foldernya tetap di tempatnya',
      'Tutorial punya slide Financial, dan FAQ, tips, serta About diperbarui '
          'mengikuti semua ini',
      'perbaikan: blok Catatan yang foldernya dihapus atau dipindah lewat '
          'file manager kini ikut hilang dari aplikasi, dan isinya (judul, '
          'teks, serta daftar rekaman, foto, dan lampirannya) diarsipkan ke '
          'Data/Arsip-lama/<waktu>/catatan-hilang.json. Sebelumnya blok itu '
          'tetap tampil di aplikasi padahal foldernya sudah tidak ada, jadi '
          'daftar di aplikasi berbeda dari isi penyimpanan. Ada pengaman: '
          'pemeriksaan tidak berjalan kalau penyimpanan tampak belum siap, '
          'dan blok yang baru dibuat atau sedang direkam dilewati',
    ],
  ),
  // Delapan fitur dan dua perbaikan sejak 5.8.6 (rilis sungguhan terakhir),
  // dihitung satu per satu: 5.9.0, lalu 5.9 + 1 = 6.0.0 (tak ada digit 10),
  // terus sampai 6.6.0, lalu dua perbaikan jadi 6.6.2. Butir fitur ditulis
  // berawal huruf kecil, lanjutannya berawal huruf besar, perbaikan berawal
  // "perbaikan:"; uji menghitung ulang nomornya dari butir-butir ini.
  //
  // Yang TIDAK dihitung sebagai fitur: Koleksi, widget layar utama, History,
  // Kalender, dan Cadangan yang menyesuaikan diri ke task per block. Di sana
  // tak ada kemampuan baru, hanya sumber datanya yang pindah.
  (
    '6.6.2',
    'Workspace hanya To Do Block, dengan Once, Loop, dan Timeline '
        'umur',
    [
      'satu block satu folder: Workspace kini hanya berisi To Do Block, dan '
          '"+ Block" cukup menanyakan nama. Tiap block punya folder sendiri di '
          'Data/Todo, dinamai dengan ID-nya, berisi belum.json, selesai.json, '
          'dan README.txt yang menyebut nama block. Task milik tepat satu '
          'block dan tidak dipakai bersama. Block bisa diganti namanya, dan '
          'diarsipkan setelah kamu setujui: yang diarsipkan hanya '
          'disembunyikan, foldernya tetap ada',
      'task Once dan Loop: Once dicentang sekali, lalu pindah ke Riwayat '
          'block dan hilang dari daftar. Loop punya frekuensi Setiap hari atau '
          'Hari tertentu, misalnya Senin dan Kamis. Loop yang dicentang tertutup '
          'sampai siklus berikutnya, dan siklus berganti hanya saat Next Day, '
          'tidak pernah karena jam HP',
      'Loop yang tak sempat dicentang tidak menumpuk: task yang sama tetap '
          'terbuka, satu saja. Kalau Next Day tidak ditekan beberapa hari, Loop '
          'yang sudah dicentang baru muncul lagi sesudah hari-hari itu ditutup',
      'riwayat tiap block, dengan Kembalikan dan Batalkan centang: isinya '
          'setiap penyelesaian dan setiap task yang dihapus, terbaru di atas. '
          'Menghapus task berarti mengarsipkannya ke sana, dan ia tidak '
          'dihitung selesai. Kembalikan memulihkan Once yang sudah selesai atau '
          'task yang dihapus. Batalkan centang berlaku untuk penyelesaian '
          'terakhir sebuah Loop, pada hari yang sama. Sesudah mencentang, '
          'tombol Batalkan juga muncul sebentar di bawah layar',
      'umur task di Timeline: tombol Daftar dan Timeline di atas Workspace '
          'menukar tampilan. Timeline menyusun task per block menurut berapa '
          'lama sejak terakhir dikerjakan, yang paling lama menunggu di atas, '
          'dengan dua umur tiap task: sejak dibuat dan sejak terakhir '
          'dikerjakan. Task terbuka yang menunggu tujuh hari atau lebih diberi '
          'tanda Menganggur. Ambangnya diatur di Settings, bagian Workspace, '
          'dari satu sampai tiga puluh hari',
      'Loop diukur dari hari siklusnya dibuka, jadi Loop mingguan tidak '
          'langsung bertanda Menganggur pada hari ia muncul',
      'dialog Next Day yang meringkas, bukan halaman: per block ia menyebut '
          'berapa task selesai hari ini, berapa yang masih terbuka, dan berapa '
          'Loop yang terbuka lagi besok. Batal tidak mengubah apa pun, Tutup '
          'hari membekukan tepat satu hari',
      'Peringatan jadwal dicabut bersama Scheduled Block. Penjaga lama tetap '
          'jalan: Next Day ditekan dua kali, hari yang mendahului tanggal HP, '
          'dan hari yang sudah pernah dibekukan. Next Day tidak pernah '
          'menghapus block atau task, dan task yang belum dicentang tidak '
          'dianggap gagal',
      'impor To Do dari berkas: tombol Impor di Workspace dan di kartu To Do '
          'Koleksi membuka pemilih berkas, tidak lagi kotak tempel teks. Tiap '
          'butir boleh menyebut block tujuan, jenis once atau loop, dan '
          'frekuensi. Sebelum apa pun ditulis, layar impor menampilkan '
          'rencananya: task baru, penyelesaian yang dicatat, kembar yang '
          'dilewati, dan block baru yang akan dibuat',
      'Butir tanpa block memilih tujuannya di layar itu. Impor Wishlist, '
          'Quote, FYI, dan Self Affirmation tidak berubah',
      'statistik To Do yang dirombak: angka penyelesaian dalam rentang 7 hari, '
          '30 hari, atau Semua, kurva dan pola per hari, streak, task '
          'menganggur di tiap block, dan Loop yang paling sering dijalankan. '
          'Task yang dihapus tidak dihitung selesai, dan yang tak dicentang '
          'tidak dihitung gagal',
      'pembaruan data otomatis, sekali saja: saat pertama dibuka, Workspace '
          'lama dipindahkan ke bentuk To Do Block dan tak ada yang dihapus. '
          'Sebelum apa pun berubah, state.json lama disalin utuh ke '
          'Data/Arsip-lama. Task di To Do Pool yang dipakai sebuah To Do Block '
          'jadi task Once di block itu, dan yang sudah selesai masuk ke '
          'Riwayat-nya. Task yang dipakai lebih dari satu block disalin '
          'terpisah ke tiap block',
      'Task Pool yang tak dipakai To Do Block aktif mana pun disimpan di '
          'pool-lama.json, dan block Checklist, Note, Hybrid, dan Schedule di '
          'blocks-lama.json, dengan README.txt yang menjelaskan isinya. Folder '
          'Arsip-lama tak pernah dibaca, diubah, atau dihapus aplikasi: hapus '
          'sendiri lewat file manager kalau tak diperlukan',
      'Satu efek yang diterima: angka "selesai hari ini" pada hari pembaruan '
          'tidak lagi memuat task Pool yang tak dipakai To Do Block aktif mana '
          'pun. Datanya tetap ada di pool-lama.json',
      'Scheduled Block, penempatan jadwal, Timeline berjam, dan Pool bersama '
          'dicabut dari Workspace. Block Financial juga tidak lagi tampil di '
          'sana, jadi kartu Masuk dan Keluar-nya di Workspace tak ada lagi. '
          'Block-nya tetap ada di balik layar untuk saldo: saldo, log di '
          'Financial Room, dan Wishlist bekerja seperti sebelumnya. Uang tetap '
          'bisa dicatat dari Catatan lewat tombol Ke Financial selama block '
          'Financial-nya ada, dan lewat membeli keinginan di Wishlist',
      'Koleksi dan widget layar utama ikut memakai task To Do Block: kartu To '
          'Do di Koleksi menampilkan lima task yang paling lama menunggu dan '
          'bisa dicentang langsung, Daftar membuka semua To Do Block, dan '
          'centang dari widget masuk ke Riwayat block. Kalender tak lagi '
          'menampilkan tugas bertanggal',
      'History menampilkan hari yang sudah dibekukan menurut isinya waktu itu, '
          'per block: Selesai, Dihapus, dan Masih terbuka. Hari-hari lama '
          'tetap terbaca seperti dulu',
      'Cadangan kini membawa isi folder Data/Todo. Memulihkan cadangan dari '
          'versi sebelumnya tetap bisa: datanya dimigrasikan saat dimuat, dan '
          'folder Data/Todo yang sudah ada digeser ke Arsip-lama, bukan '
          'ditimpa. Tutorial, FAQ, tips, dan About diperbarui mengikuti semua '
          'ini',
      'perbaikan: teks task di To Do Block kini ikut ukuran huruf yang kamu '
          'setel di Personalitas. Sebelumnya teks tugas di kartu To Do dipatok '
          'dan tetap kecil saat huruf dibesarkan',
      'perbaikan: state.json yang tak terbaca sebagai JSON kini disalin dulu '
          'ke Data/Arsip-lama/<waktu>/state-rusak.json sebelum aplikasi mulai '
          'dari keadaan kosong. Sebelumnya berkasnya ditimpa penyimpanan '
          'berikutnya dan isinya hilang tanpa jejak',
    ],
  ),
  (
    '5.8.6',
    'Jadwal berjam, Timeline, dan Next Day yang meninjau',
    [
      'jam pada Scheduled Block: tiap hari jadwal boleh diberi jam mulai dan '
          'jam selesai lewat pemilih jam, dan rentangnya tampil di kartu. Jam '
          'selesai yang tidak sesudah jam mulai ditolak dengan alasannya, dan '
          'jam yang lama tetap utuh',
      'pilihan berulang seperti Google Calendar: Tidak berulang (satu '
          'tanggal), Setiap hari, atau Hari tertentu tiap minggu. Jadwal Tidak '
          'berulang diarsipkan sesudah tanggalnya lewat, bukan dihapus',
      'Setiap hari menyamakan isi ketujuh hari hanya sesudah kamu setujui. '
          'Gerakan yang tergeser diarsipkan, bukan dibuang, jadi riwayatnya '
          'tetap terbaca',
      'peringatan tumpang tindih: jadwal yang jamnya bertabrakan diberi tanda '
          'merah beserta nama lawannya, di kartu maupun di Timeline. Tetap '
          'boleh disimpan, karena aplikasi ini memberi tahu, bukan melarang. '
          'Jadwal yang cuma bersambung (selesai 09.00, lalu mulai 09.00) tidak '
          'dianggap bertabrakan',
      'hasil Scheduled Block: Terjadi, Tidak terjadi, Dibatalkan, Terlewat, '
          'atau Diubah jadwal, boleh ditambah catatan. Diberi dari kartu block, '
          'dari kotak di Timeline, atau dari halaman Next Day',
      'Jam yang sudah lewat bukan bukti sesuatu terjadi, jadi aplikasi tak '
          'pernah mengisi hasil sendiri. Hasil hari itu ikut dibekukan, lalu '
          'hari baru mulai tanpa hasil',
      'Timeline harian di Workspace, seperti tampilan harian Google Calendar: '
          'kolom jam di kiri, kotak jadwal setinggi lamanya, yang bertabrakan '
          'berdampingan membagi lebar, dan garis merah di jam sekarang. Pilihan '
          'Daftar atau Timeline diingat, bawaannya tetap Daftar',
      'Block tanpa jam dan block jenis lain tetap tampil di atas Timeline '
          'seperti biasa. Garis merah hanya muncul kalau hari di Workspace sama '
          'dengan tanggal HP; hari yang tertinggal dianggap sudah lewat '
          'seluruhnya',
      'Next Day jadi halaman tinjauan penuh, bukan popup. Bagian Hari ini '
          'berisi ringkasan, To Do yang deskriptif ("1 selesai dari 3", bukan '
          'skor gagal), peringatan tugas yang menunggu lebih dari tujuh hari, '
          'dan setiap Scheduled Block hari itu',
      'Bekukan & lanjut baru aktif sesudah setiap Scheduled Block hari itu '
          'diberi hasil, dan kaki halaman menyebut berapa yang belum. Hari yang '
          'sudah beku tak bisa dilengkapi belakangan',
      'bagian Besok di halaman yang sama: jadwal besok urut jam beserta tanda '
          'tabrakannya, dan tiap jadwal bisa diketuk untuk disunting sebelum '
          'hari ditutup. Suntingannya baru dipakai sesudah hari ini dibekukan, '
          'jadi catatan hari ini tetap memuat jadwal hari ini. Pilihan paling '
          'banyak tiga tugas untuk meja tetap ada di bawahnya, dan tugas lain '
          'di Pool dilipat',
      'penanda hari belum ditutup di atas Workspace ("2 hari belum ditutup") '
          'saat hari di aplikasi tertinggal dari tanggal HP. Mengetuknya sama '
          'dengan menekan Next Day',
      'pengingat hari belum ditutup: notifikasi sekali sehari pada jam '
          'pilihanmu, hanya kalau harinya memang tertinggal. Mati secara '
          'bawaan, dinyalakan di Settings. Ia cuma menegur, tak pernah menutup '
          'hari sendiri',
      'Teguran yang isinya sudah tak benar dicabut sendiri, misalnya sesudah '
          'hari ditutup atau pengingatnya dimatikan. Kalau HP mati saat jam '
          'pengingat tiba, tegurannya menyusul begitu HP menyala lagi, dan '
          'jamnya tetap jam pilihanmu walau jam atau zona waktu HP berubah. '
          'Mengetuknya membuka Workspace, juga saat aplikasi masih terbuka di '
          'belakang. Kalau aplikasi terkunci, Workspace dibuka sesudah PIN',
      'Next Day kini bertanya dulu sebelum membekukan hari yang tanggalnya '
          'mendahului HP. Kalau hari itu sudah pernah dibekukan, misalnya '
          'sesudah memulihkan cadangan lama atau Next Day yang terputus, ia '
          'menjelaskannya dan menawarkan menutup hari tanpa menulis ulang '
          'berkas yang sudah ada',
      'perbaikan: menu Schedule kini mengikuti hari di Workspace, bukan '
          'tanggal HP. Yang terasa: sesudah menutup hari di malam hari, jadwal '
          'langsung menampilkan menu besok. Sebelumnya hari yang tertinggal '
          'menampilkan, lalu membekukan, menu hari yang salah',
      'perbaikan: snapshot harian ditulis lewat berkas sementara, dan Next '
          'Day tak pernah lagi menimpa hari yang sudah dibekukan. Sebelumnya '
          'memulihkan cadangan lama lalu menekan Next Day bisa mengganti '
          'catatan satu hari tanpa kabar apa pun',
      'perbaikan: tugas yang tampil di dua To Do block tak lagi terhitung dua '
          'kali di persentase hari itu',
      'perbaikan: menu block To Do tak lagi menawarkan Tambah item. Item yang '
          'ditambahkan di sana tak pernah tampil di mana pun',
      'perbaikan: maju satu hari dihitung per tanggal kalender, bukan '
          'ditambah 24 jam, jadi tak meleset di zona yang memakai jam musim '
          'panas. Rekor hari beruntun di Statistics juga tak lagi terputus di '
          'hari jam musim panas dimulai',
      'perbaikan: teks basi dibetulkan. About dan kartu To Do masih '
          'menjanjikan tugas yang belum dicentang menempel di meja, padahal '
          'sejak 3.2.1 ia kembali ke Pool. About juga masih menyebut sembilan '
          'halaman, padahal ada sepuluh',
      'Sekalian: nama gerakan yang panjang di kartu Schedule, judul riwayat '
          'versi, dan tautan "Kenapa begini?" di dialog sempit kini turun ke '
          'baris berikut di huruf besar, bukan meluber atau terpotong',
      'Pemilih jam dan tanggal kini memakai tombol Batal dan Pilih, dan label '
          'serta pesan galat di mode ketiknya berbahasa Indonesia',
      'Mengetuk widget layar utama saat aplikasi masih terbuka di belakang '
          'kini langsung pindah ke halaman widget itu. Sebelumnya halamannya '
          'bisa tak berpindah, lalu aplikasi melompat ke sana sendiri saat '
          'dibuka lagi lain kali',
      'Tutorial dan faq diperbarui untuk jadwal berjam, Timeline, dan halaman '
          'Next Day. Berkas lama tetap terbaca, dan dimuat lalu disimpan tanpa '
          'berubah bentuk sedikit pun',
    ],
  ),
  (
    '5.0.3',
    'Angka grafik yang bisa dipercaya',
    [
      'Angka di bawah garis nol pada grafik arus kas kini bertanda minus. '
          'Sebelumnya "293rb" di atas dan "293rb" di bawah tertulis persis '
          'sama, padahal yang satu uang masuk dan yang satu uang keluar. Dua '
          'label kembar pada grafik yang justru dibuat untuk membedakan '
          'keduanya',
      'Angka saldo tak lagi menabrak angka sumbu. Keduanya sama-sama menempel '
          'di tepi kanan, dan saat saldo hari terakhir berada dekat puncak '
          'grafik keduanya digambar di tempat yang sama sampai saling menimpa '
          'jadi coretan yang tak terbaca',
      'Angka saldo sekarang mundur ke kiri titiknya kalau ruang di kanan tak '
          'cukup, dan tak pernah lagi menyeberang ke lajur angka sumbu',
      'Grafik arus kas kini punya dua sumbu: angka biru di tepi kiri milik '
          'garis saldo, angka abu di tepi kanan milik batang. Sebelumnya cuma '
          'ada satu, dan titik saldo terbaca pada angka yang bukan miliknya. '
          'Angka yang salah lebih berbahaya daripada angka yang tak ada',
      'Warna tiap sumbu disamakan dengan yang diwakilinya, jadi sumbu mana '
          'milik siapa terbaca tanpa satu kata penjelasan pun',
      'Lebar lajur angka mengikuti panjang angkanya dan ukuran huruf yang kamu '
          'setel, bukan dipatok. Saldo jutaan tak lagi terpotong di tepi',
    ],
  ),
  (
    '5.0.2',
    'Aplikasi untuk dipakai siapa saja',
    [
      'Self Affirmation, gudang isi kelima. Kalimat yang kamu tujukan ke diri '
          'sendiri, ditulis sebagai "aku", bukan kutipan orang lain. Ikut '
          'berputar bersama Quote dan FYI',
      'Quote, FYI, dan Self Affirmation pindah dari puncak Workspace ke puncak '
          'Statistics. Workspace dibuka untuk mengerjakan sesuatu, dan kartu '
          'bacaan di sana mendorong block yang sesungguhnya dituju ke bawah '
          'layar tiap kali halaman dibuka',
      'Halaman faq baru di dalam About. Penjelasan panjang yang dulu tersebar '
          'di tiap halaman dikumpulkan di sana: benar dan berguna, tapi dibaca '
          'sekali lalu menempati ruang selamanya',
      'Setelan yang punya alasan panjang menyisakan tautan kecil "Kenapa '
          'begini?" yang membuka jawabannya langsung, bukan mendaratkanmu di '
          'daftar panjang untuk mencari sendiri',
      'Halaman Personalitas turun dari 1.900 jadi 874 karakter penjelasan. '
          'Setelan yang ingin disentuh tak lagi terdorong jauh ke bawah layar',
      'bahasa dirapikan menyeluruh: 203 tanda pisah panjang dibuang dari teks '
          'yang tampil, dan 83 baris huruf besar penekanan diturunkan. Yang '
          'tersisa cuma pola yang membaca tulisanmu, bukan yang menulis '
          'kalimat',
      'Istilah tetap bahasa Inggris (Quote, FYI, Workspace, block), kalimat '
          'penjelasnya bahasa Indonesia. Itu aturan tetap sekarang, dijaga uji, '
          'supaya tak ada yang harus menghafal dua nama untuk satu hal',
      'pemilih warna bebas di Personalitas: bidang warna, penggeser rona, dan '
          'kode hex yang berjalan dua arah. Warna kesukaanmu tak lagi harus '
          'kebetulan ada di daftar',
      'angka pada grafik arus kas: sumbu di tepi kanan dengan garis bantu '
          'bergradien. Sumbunya hanya mewakili batang; saldo diberi angkanya '
          'sendiri di ujung garis, karena keduanya memang beda skala',
      'layar pembuka bisa diatur di Settings: lama jedanya, tips nyala atau '
          'mati, dan kalimat sendiri. Isi 0 kalau ingin dilewati sama sekali',
      'widget layar utama punya tujuh bentuk, dari empat: tambah Tugas hari '
          'ini, Saldo, dan Sholat berikutnya. Setelannya pindah ke Settings',
      'Menekan widget membuka aplikasi DI halaman yang sesuai isinya. Widget '
          'saldo membuka Financial Room, widget sholat membuka halaman Sholat',
      'Tugas bisa dicentang langsung dari widget. Centangnya dicatat dulu lalu '
          'diterapkan saat aplikasi dibuka, karena data aplikasi hanya boleh '
          'ditulis satu pihak; dua penulis tanpa penengah bisa menghilangkan '
          'seluruh isi berkas',
      'Jam centangnya diambil dari saat diketuk, bukan saat diterapkan. Tugas '
          'yang dicentang tadi malam terhitung sebagai pekerjaan tadi malam',
      'Riwayat versi di About kini melipat yang lama. Hanya versi yang sedang '
          'dipakai yang tergelar',
      'Daftar wilayah sholat dilipat. Tiga puluh empat kota yang tergelar '
          'sekaligus mendorong jadwal hari ini jauh ke bawah layar',
      'perbaikan: catatan transaksi tak lagi terpotong jadi titik-titik. '
          '"Dengan uang jajan bulan ini" dulu tampil sebagai "Deng..." tanpa '
          'satu pun jalan membaca sisanya',
      'perbaikan: dua baris angka di Settings dan Statistics diam-diam meluber '
          'di layar sempit. Luberan begitu tak menampilkan galat apa pun di '
          'aplikasi rilis, yang terlihat cuma teks terpotong di tepi layar',
      'Nama block boleh turun dua baris. Dua block yang awalannya sama terbaca '
          'persis sama kalau keduanya dipotong di satu baris',
      'Tutorial diperbarui, termasuk dua bagian baru untuk widget dan faq',
      'Berkas quote.txt dan fyi.txt tidak berubah nama maupun bentuknya. '
          'Tulisan yang sudah ada di perangkatmu tetap terbaca apa adanya',
    ],
  ),
  (
    '3.9.0',
    'Ceklis dari Koleksi, kalkulator & ekspor di Financial',
    [
      'ceklis langsung di kartu To Do halaman Koleksi, lima tugas, tinggal '
          'ketuk. Tak perlu membuka halaman pool dulu',
      'Urutannya yang paling lama menganggur dulu, bukan yang terbaru. Tugas '
          'yang baru ditulis masih segar di ingatan dan tak perlu diingatkan; '
          'yang sudah lama tergeletak justru yang paling mungkin terlupakan',
      'peringatan tugas menganggur di kartu yang sama: yang lewat tujuh hari '
          'diberi penanda oranye beserta umurnya. Penanda di halaman, bukan '
          'notifikasi, pemberitahuan harian untuk tugas yang sengaja ditunda '
          'akan dimatikan orang, dan sesudah itu ia tak berguna lagi',
      'hitungan tugas selesai dirombak. Dulu hanya menghitung tugas yang ada di '
          'meja; tugas yang dicentang dari Koleksi tanpa pernah dipilih ke meja '
          'dianggap tak pernah terjadi. Sekarang dihitung dari kapan ia '
          'diselesaikan, jadi semua pekerjaan nyata ikut terhitung',
      'Persentase harian sengaja tidak ikut terangkat: angka itu menjawab '
          '"berapa persen rencana hari ini beres", dan rencana memang isi meja',
      'impor JSON bisa memuat "done": true, pekerjaan yang sudah terlanjur '
          'dikerjakan langsung tercatat selesai tanpa masuk daftar tunggu. '
          'Berguna untuk yang dikerjakan spontan dan tak pernah ada di daftar',
      'Tak ada pencocokan dengan tugas lama, dan itu disengaja: mencocokkan '
          'lewat teks yang mirip akan menandai selesai tugas yang cuma serupa, '
          'dan salah-tandai lebih menyakitkan daripada gagal-tandai',
      'rekor rantai hari produktif di Statistics, muncul saat rantai yang '
          'berjalan belum menyamainya. Rantai yang putus kembali ke nol, dan '
          'layar yang cuma menunjukkan nol seolah bilang tak pernah ada hari '
          'baik, padahal rekornya masih berdiri',
      'kalkulator menumpang di kartu saldo berjalan, ikon kecil di sudutnya. '
          'Letaknya bukan kebetulan: yang dihitung di ruangan ini hampir selalu '
          'soal "kalau beli ini, sisa berapa", jadi angka acuannya ada di kartu '
          'yang sama',
      'Tombol saldo sekarang memasukkan saldo berjalan ke dalam hitungan. Angka '
          'yang diketik ulang dari ingatan adalah angka yang bisa salah',
      'Ada 00 dan 000 supaya nol tak diketik satu per satu. Satu nol kurang '
          'atau lebih menggeser hasilnya sepuluh kali lipat tanpa terlihat '
          'mencurigakan',
      'Hasilnya sudah terlihat sambil kamu mengetik, tapi redup. Menekan = '
          'membuatnya besar dan rumusnya naik jadi riwayat, jadi = bukan '
          '"hitung", melainkan "inilah yang kucari"',
      'Kurung, kali, bagi, dan persen tersedia. Ada juga tab Baris untuk daftar '
          'belanja yang dijumlah, tiap barang satu baris',
      'Kalkulatornya murni menghitung, tak mencatat transaksi. Pencatatan '
          'tetap lewat block Financial, dan yang di halaman Catatan tetap punya '
          'tombol Ke Financial-nya sendiri',
      'ekspor keuangan ke CSV dan JSON, lewat tombol di kanan atas Financial '
          'Room, tempat yang sama dengan Next Day di meja kerja. Ekspor '
          'menyangkut seluruh halaman, dan tombol yang duduk di antara grafik '
          'dan ringkasan terbaca seolah milik salah satunya',
      'CSV untuk dibaca di Excel, JSON untuk dipulihkan kalau HP berganti. '
          'Keduanya membaca seluruh hari, bukan cuma yang kebetulan sudah '
          'tergulir di layar',
      'Tanggal ikut ditulis di kepala kartu "Hari ini", supaya kartunya masih '
          'bisa ditempatkan di waktu tertentu saat dibaca lagi lewat tangkapan '
          'layar atau ekspor',
      'entri hantu dibuang: rekaman, foto, atau dokumen yang berkasnya sudah '
          'kamu pindah sendiri tak lagi tertinggal sebagai baris yang cuma bisa '
          'gagal saat ditekan',
      'Penghapusan itu hanya berjalan kalau foldernya ada tapi berkasnya tidak. '
          'Folder yang tak terbaca (kartu SD belum siap, izin sedang dicabut) '
          'berarti aplikasi sedang tak tahu apa-apa, dan tak tahu bukan alasan '
          'untuk menghapus',
      'jam transaksi dipindah ke kolom depan log, bukan lagi teks kecil abu-abu '
          'di ujung kanan baris. Ia sebenarnya sudah selalu dicatat, tapi di '
          'ujung baris yang berisi catatan melebar dan nominal tebal, ia tak '
          'pernah terbaca sampai dikira memang tak ada',
      'Teks di layar pembuka diperbarui: yang menjanjikan perilaku lama dibuang, '
          'dan fitur-fitur baru dapat gilirannya sendiri. Satu di antaranya '
          'masih bilang tugas yang tak selesai menempel di meja, padahal '
          'aturannya sudah dibalik beberapa rilis lalu',
      'bug berat diperbaiki: rekaman bisa jadi dua berkas yang tumpang tindih. '
          'Malam 27 Agustus ada empat rekaman saling menimpa sampai sepuluh '
          'menit. Penyebabnya bukan rekaman yang berhenti diam-diam, justru '
          'sebaliknya, ia terus jalan, tapi aplikasi lupa bahwa ia jalan lalu '
          'memulai perekam kedua di atas yang pertama',
      'Sekarang layar Catatan menyambung kembali ke rekaman yang masih hidup '
          'saat aplikasi dibuka, lengkap dengan durasi berjalannya. Menekan '
          'rekam di blok lain ditolak dengan menyebut nama bloknya, mikrofon '
          'cuma satu, dan menghentikan yang lama diam-diam bisa memutus kuliah '
          'dua puluh menit yang tak terlihat dari layar',
    ],
  ),
  (
    '3.8.0',
    'Grafik arus kas, dan aplikasi yang lebih keras kepala',
    [
      'grafik arus kas di Financial Room: batang hijau ke atas untuk pemasukan, '
          'merah ke bawah untuk pengeluaran, dan garis biru saldo di atasnya, '
          '30 hari terakhir, termasuk hari ini yang masih berjalan',
      'Ketiganya sengaja dalam satu gambar. Yang ingin dilihat bukan berapa '
          'pemasukannya (itu sudah jadi angka di bawahnya), tapi hubungannya: '
          'saldo naik karena pemasukan besar, atau karena pengeluaran berhenti',
      'Garis saldo punya skalanya sendiri. Saldo kumulatif hampir selalu jauh '
          'lebih besar dari arus harian, kalau diskalakan sama, batang '
          'hariannya rata jadi garis dan justru itulah yang dibaca tiap hari',
      'log transaksi sekarang terlipat, seperti kelompok pilihan di '
          'Personalisasi. Ia tumbuh tiap hari dan mendorong saldo serta daftar '
          'keinginan keluar layar, padahal dua itu yang dilihat setiap membuka. '
          'Jumlah transaksi hari ini terbaca tanpa perlu membukanya',
      'Aplikasi tak lagi ikut mati saat dihapus dari daftar aplikasi terbaru '
          'selama merekam. Sebelumnya menggeser kartu aplikasi, yang orang '
          'lakukan tanpa berpikir untuk merapikan layar, memutus rekaman '
          'yang sedang berjalan',
      'peringatan sebelum merekam kalau aplikasi belum dibebaskan dari '
          'penghemat baterai. Datangnya sebelum, bukan sesudah: pemberitahuan '
          'yang tiba setelah rekaman terputus tak ada gunanya, kuliahnya sudah '
          'lewat. Tetap boleh dilanjutkan, rekaman pendek biasanya aman',
      'Berkas yang kamu taruh sendiri ke dalam folder blok kini ikut terbaca '
          'saat aplikasi dibuka: audio, foto, maupun dokumen. Susunan '
          'satu-folder-per-blok memang dibuat supaya bisa dibuka dan disalin '
          'manusia, kalau aplikasinya lalu pura-pura tak melihat, susunannya '
          'cuma setengah jujur',
    ],
  ),
  (
    '3.7.4',
    'Rekaman panjang tidak lagi hilang',
    [
      'bug berat: rekaman 30 menit yang terputus di tengah jalan dihapus oleh '
          'aplikasi sendiri. Aplikasi menganggap semua kegagalan penutupan '
          'berkas berarti "rekamannya terlalu pendek", lalu membuangnya, '
          'padahal berkasnya berisi seluruh audio yang sudah terekam',
      'Sekarang yang dibuang hanya berkas di bawah 8 KB (benar-benar kosong). '
          'Yang berisi tetap disimpan walau penutupannya gagal, masih bisa '
          'diselamatkan di komputer, dan itu satu-satunya jalan yang tadinya '
          'ikut tertutup',
      'Rekaman yang terputus karena aplikasi dimatikan paksa kini didaftarkan '
          'kembali saat aplikasi dibuka lagi, beserta durasi perkiraannya. '
          'Sebelumnya berkasnya tergeletak di folder tanpa ada yang menunjuknya',
      'Ditambahkan penahan CPU selama merekam. Layanan latar depan menjaga '
          'aplikasi tak dibunuh, tapi tak menjamin CPU tetap bangun saat layar '
          'mati, dan encoder yang ikut tertidur menghasilkan berkas terpotong',
      'Halaman izin baru di Settings: mikrofon, notifikasi, alarm tepat waktu, '
          'pembebasan penghemat baterai, dan autostart pabrikan, lengkap '
          'dengan keadaannya sekarang dan tombol langsung ke setelan '
          'masing-masing',
      'Autostart diberi tombol khusus karena itu penyebab paling sering rekaman '
          'panjang terputus di HP Xiaomi/Oppo/Vivo/Realme, dan justru yang '
          'paling tak terlihat, tak ada dialog, tak ada peringatan apa pun',
    ],
  ),
  (
    '3.7.1',
    'Simpan dokumen dari WhatsApp ke blok Catatan',
    [
      'Bagikan PDF, DOCX, PPT, atau XLS dari WhatsApp ke aplikasi ini, muncul '
          'tindakan "Simpan ke Catatan", lalu kamu tinggal pilih bloknya. '
          'Berkasnya mendarat di folder blok itu, bersama rekaman dan fotonya',
      'Isinya tak pernah dibaca. Aplikasi cuma menaruhnya di folder yang tepat; '
          'menekannya membuka pembaca PDF/Word yang sudah ada di HP-mu',
      'Tidak ada tebak-tebakan blok. Nama berkas dari dosen hampir tak pernah '
          'memuat nama mata kuliahnya, jadi menebak akan salah lebih sering '
          'daripada benar, dan berkas yang mendarat di blok keliru baru '
          'ketahuan berminggu-minggu kemudian',
      'Nama yang bentrok diberi akhiran angka, bukan ditimpa: dua "Slide.pdf" '
          'dari pertemuan berbeda itu wajar',
      'Ganti nama blok dan hapus blok kini ikut mengurus foto dan lampiran, '
          'bukan cuma rekaman',
    ],
  ),
  (
    '3.6.1',
    'Satu folder per blok Catatan',
    [
      'Isi tiap blok Catatan kini berkumpul di satu folder: '
          'Data/Catatan/<nama blok>/. Sebelumnya terpecah dua, Data/Rekaman/ '
          'dan Data/Foto/, jadi mengambil satu topik keluar berarti '
          'mengunjungi dua tempat dan menggabungkan sendiri',
      'Di dalamnya: catatan.txt, rekaman .m4a, dan foto .jpg. Buka folder yang '
          'kamu butuhkan, salin ke mana pun, selesai',
      'catatan.txt berisi judul lalu isi catatannya, teks biasa, bisa dibuka '
          'editor apa pun tanpa aplikasi ini. Catatan yang dikosongkan membuat '
          'berkasnya ikut terhapus, bukan disisakan kosong',
      'Nama berkas cukup cap waktu (2026-08-23 09.05.07.m4a), nama bloknya '
          'sudah jadi nama foldernya',
      'Rekaman dan foto yang sudah ada dipindah sendiri ke susunan baru saat '
          'aplikasi dibuka, beserta jalurnya. Tak ada yang perlu kamu rapikan '
          'manual',
      'Halaman Storage menampilkan susunan folder ini apa adanya',
    ],
  ),
  (
    '3.5.1',
    'Bank foto di blok Catatan',
    [
      'Tiap blok Catatan kini bisa menyimpan foto selain rekaman suara, papan '
          'tulis, slide, halaman buku. Lewat kamera, atau menyalin dari galeri',
      'Fotonya duduk di folder sendiri per blok, sama seperti rekaman. Jadi satu '
          'mata kuliah bisa disalin keluar utuh: suara dan gambarnya sekaligus',
      'Ketuk untuk melihat besar dan mencubit untuk memperbesar, papan tulis '
          'yang difoto dari kursi belakang hampir selalu perlu itu. Tekan-tahan '
          'petaknya untuk menghapus',
      'Halaman Storage sekarang menyebutkan lokasi rekaman dan foto, beserta '
          'peringatan yang sebelumnya tak pernah tertulis: menyalin state.json '
          'saja tidak membawa suara dan gambar, salin seluruh folder Data',
    ],
  ),
  (
    '3.4.1',
    'Log transaksi bertanggal, dan dua bug berat',
    [
      'log transaksi kini menampilkan hari-hari sebelumnya, bukan cuma hari ini. '
          'Tiap hari punya kartunya sendiri beserta subtotal masuk & keluar, '
          'dimuat tujuh hari sekaligus lewat tombol di bawahnya',
      'Rinciannya selalu ada di berkas harian, cuma tak pernah ditampilkan, '
          'ini yang seharusnya ada sejak Financial Room dibuat',
      '🐞 berat: sesudah menekan Next Day, mencatat uang gagal sampai aplikasi '
          'ditutup dan dibuka lagi. Daftar transaksi block yang baru disalin '
          'untuk hari baru terkunci dan menolak isian baru. Tak pernah terlihat '
          'kalau kamu menutup aplikasi dulu, dan tak menampilkan pesan apa pun',
      'Hal yang sama juga mengenai tag di block Hybrid',
      'Grafik saldo memasukkan hari ini, bukan berhenti di kemarin',
    ],
  ),
  (
    '3.3.4',
    'Saldo selalu cocok dengan masuk & keluar',
    [
      'Menghapus (mengarsipkan) block Financial yang sudah punya transaksi hari '
          'itu membuat saldo berhenti sama dengan masuk dikurangi keluar, di '
          'layar yang menampilkan ketiganya berdampingan. Uangnya tetap terhitung '
          'di saldo, tapi hilang dari ringkasan dan dari log',
      'Lebih buruk lagi, selisihnya ikut dibekukan saat Next Day, jadi hari yang '
          'sudah lewat tak bisa diperbaiki lagi',
      'Sekarang block yang diarsipkan berhenti dihitung, sama seperti item '
          'habit yang diarsipkan berhenti membebani persentase hari itu',
      'Grafik saldo kini memasukkan hari ini. Sebelumnya batang terakhirnya '
          'berhenti di kemarin, padahal ia duduk persis di bawah angka saldo '
          'hari ini, dua hal bersebelahan yang menunjukkan angka berbeda',
    ],
  ),
  (
    '3.3.3',
    'Perbaikan impor di halaman Koleksi',
    [
      'Menutup dialog impor dengan Batal bisa membuat aplikasi tersendat atau '
          'berhenti di HP tertentu. Sebabnya kotak ketiknya dibuang saat dialog '
          'baru mulai menutup, padahal animasinya masih memakainya, dan di '
          'release build kegagalan itu tak menampilkan pesan apa pun',
      'Perbaikannya kena ke lima dialog sekaligus: impor tugas, impor keinginan, '
          'tambah Quote/FYI, tambah tugas di Pool, dan ganti nama blok Catatan',
      'Kabar "sekian tugas ditambahkan" kini muncul sebagai pesan mengambang di '
          'bawah, bukan di puncak halaman, tombol Impor kartu terakhir ada jauh '
          'di bawah, dan kabar di tempat yang tak sedang dilihat sama saja '
          'dengan tak ada kabar',
    ],
  ),
  (
    '3.3.2',
    'Perbaikan layar impor',
    [
      'Tombol impor dulu ikut tergulir bersama isinya, jadi di berkas berisi '
          'belasan entri ia terdorong ke luar layar, tindakan utamanya harus '
          'dicari dulu dengan menggulir. Sekarang tombolnya dipaku di bawah',
    ],
  ),
  (
    '3.3.1',
    'Rekam suara per blok di halaman Catatan',
    [
      'Halaman Catatan kini berbentuk blok. Satu blok untuk satu mata kuliah, '
          'masing-masing punya catatan dan rekaman suaranya sendiri',
      'Tekan "Rekam suara" untuk mulai, tekan lagi untuk berhenti, rekamannya '
          'masuk ke koleksi blok itu, yang bisa dibuka dan ditutup',
      'Nama rekaman = nama blok + tanggal-jam, dan berkasnya duduk di folder '
          'sendiri per blok. Saat diambil keluar lewat file manager, tak ada '
          'yang tercampur antar mata kuliah',
      'Rekaman terus berjalan saat layar mati atau kamu pindah aplikasi, ada '
          'notifikasi selama mikrofon hidup. Tanpa itu Android memutus rekaman '
          'di tengah kuliah dan berkasnya tak bisa diputar sama sekali',
      'Ganti nama blok ikut memindahkan folder rekamannya',
      'Personalitas dirombak tampilannya: tiap kelompok jadi kartu dengan ikon '
          'penanda, bukan sembilan baris teks yang cuma berbeda katanya',
    ],
  ),
  (
    '3.2.1',
    'Impor dari WhatsApp, statistik tugas, dan meja yang dikosongkan',
    [
      'bagikan berkas ke aplikasi ini dari WhatsApp (atau file manager) dan ia '
          'langsung menawarkan impor, jenisnya ditebak sendiri dari isi '
          'berkasnya, dan kalau tak bisa dipastikan kamu yang memilih gudangnya',
      'Layar konfirmasi menampilkan jumlah entri dan contoh isinya sebelum apa '
          'pun masuk, impor diam-diam bisa salah gudang atau masuk dua kali, '
          'dan keduanya tak terlihat sampai terlambat',
      'Statistics: jumlah tugas yang benar-benar diselesaikan, dipisah dari '
          'capaian umum. Capaian 80% bisa berarti sepuluh centang habit tanpa '
          'satu pun tugas dikerjakan',
      'Streak tugas, hari beruntun dengan minimal 3 tugas selesai. Hari yang '
          'sedang berjalan tak memutus rantai kalau belum tercapai',
      'To Do yang tidak dikerjakan kini kembali ke pool dan lepas dari meja. '
          'Sebelumnya ia sengaja dibiarkan menempel, dan meja pelan-pelan '
          'berubah jadi daftar sisa yang tak pernah ditinjau ulang',
      'Tugasnya sendiri tetap aman di pool, yang dilepas cuma tampilannya di '
          'meja. Di dialog Next Day ia ditandai "tadi di meja, belum selesai" '
          'dan berada paling atas supaya gampang dipilih ulang',
    ],
  ),
  (
    '3.0.0',
    'Rilis matang ke-3: Financial Room, Wishlist, To-do bisa diimpor',
    [
      'Halaman baru financial room: saldo, log transaksi hari ini beserta jamnya, '
          'ringkasan 30 hari, dan keinginan yang sudah terjangkau, semuanya di '
          'satu ruangan',
      'Bagian Keuangan dipindah dari Statistics ke sana. Statistics sekarang '
          'murni soal capaian habit; saldo menjawab pertanyaan yang lain, dan '
          'dua-duanya di satu layar cuma bikin mata bolak-balik',
      'wishlist: barang yang diinginkan beserta harga dan tujuannya. Yang sudah '
          'tertutup saldo jadi hijau, yang belum merah beserta kurang berapa',
      'Membeli wajib ditegaskan dulu, ia tak pernah berpindah sendiri walau '
          'saldonya cukup. Di jeda itulah pertimbangan terjadi; tanpa jeda, '
          'daftar ini berubah jadi tombol belanja',
      'Sekali ditegaskan, harganya jadi pengeluaran sungguhan dan saldo turun. '
          'Yang diurungkan tetap tercatat, itu satu-satunya bukti bahwa '
          'pertimbangannya pernah ada',
      'To Do Pool kini bisa diimpor: tempel JSON atau satu tugas per baris. '
          'Penanda daftar markdown ikut dibersihkan, dan tugas kembar ditolak',
      'Personalitas dilipat. Kesembilan kelompok pilihan tertutup di awal dan '
          'menampilkan ringkasannya, seluruh halaman muat sekali lihat, tak '
          'lagi digulir berlayar-layar',
      'Arti nomor versi dilengkapi: tak ada digit 10 (lihat bagian di bawah)',
    ],
  ),
  (
    '2.6.1',
    'Warna pilihan sendiri, dan tutorial yang benar-benar bisa ditutup',
    [
      'Latar halaman, badan kartu, dan garis tepi sekarang bisa diberi warna '
          'sendiri di Personalitas. Yang lain (teks, aksen, bayangan) tetap '
          'ikut gaya, supaya tulisan tak pernah hilang di atas latar pilihanmu',
      'Tutorial yang dibuka lewat "Ulangi tutorial" di menu tidak bisa ditutup: '
          'tombol Lewati dan Selesai sama sekali tak menanggapi. Sekarang '
          'keduanya bekerja',
      'Tombol Lanjut / Selesai / Kembali di tutorial berbentuk baru, dulu '
          'labelnya menempel ke tepi wadahnya tanpa jarak sama sekali',
      'Menekan Selesai kini menutup tutorial lebih dulu, baru pesan penutupnya '
          'muncul di atas aplikasimu yang sebenarnya, bukan di atas slide '
          'terakhir tutorial',
      'Tombol di pesan penutup tak bisa ditekan kalau ukuran huruf disetel besar: '
          'ia terdorong keluar dari kotaknya. Sekarang tombolnya dipaku, dan '
          'tulisannya yang digulir',
      'Layar pembuka muncul lagi tiap kali aplikasi ditinggalkan, bukan cuma '
          'saat benar-benar ditutup',
      'Layar pembuka ditambah waktunya sedetik, tipsnya sering tak sempat '
          'terbaca',
    ],
  ),
  (
    '2.5.1',
    'Tutorial dirombak & layar pembuka',
    [
      'Tutorial tak lagi menyorot lubang di atas aplikasi sungguhan. Ia jadi '
          'tur tersendiri berisi tiga belas kartu, masing-masing dengan peraga '
          'kecil yang bergerak, bukan lingkaran yang menunjuk tombol lalu '
          'meninggalkanmu menebak apa yang harus ditekan',
      'Tiap kartu menyebutkan prinsip di balik fiturnya, bukan cuma cara '
          'memakainya. Yang berdasar penelitian orang lain disebutkan sumbernya; '
          'yang tidak, tidak dikarang-karang',
      'Titik penunjuk halaman di bawah, tombol Kembali yang ruangnya selalu '
          'dipesan, dan Lewati yang benar-benar langsung keluar',
      'Layar pembuka dengan seratus tips yang berganti tiap kali aplikasi '
          'dibuka. Bilahnya jujur: penuhnya berarti benar-benar selesai',
      'Halaman tak lagi melompat ke paling atas saat digeser sedikit. Bug ini '
          'paling terasa di Personalitas, gulir sejauh apa pun hilang begitu '
          'jari bergerak mendatar, bahkan sebelum diangkat',
    ],
  ),
  (
    '2.3.1',
    'Perbaikan besar: tugas tak lagi hilang',
    [
      'To Do Block dulu memindahkan tugas dari pool: begitu dipilih untuk besok, '
          'tugasnya langsung ditandai selesai, padahal belum dikerjakan. Kalau '
          'besoknya tak sempat dicentang, ia lenyap dari meja dan dari pool '
          'sekaligus, tanpa pemberitahuan apa pun',
      'Sekarang block cuma menampilkan dari pool. Yang dicentang dilepas dari '
          'meja saat Next Day; yang belum tidak diapa-apakan, tetap di meja dan '
          'tetap di pool sampai kamu sendiri yang menutupnya',
      'Mencentang dari meja kerja = mencentang tugas itu sendiri, jadi meja dan '
          'halaman Koleksi tak pernah berselisih',
      'Dialog Next Day menyebutkan berapa tugas yang tetap di meja, dan tak lagi '
          'menawarkan tugas yang sudah ada di sana',
    ],
  ),
  (
    '2.3.0',
    'Susunan halaman bisa diatur',
    [
      'Urutan halaman disusun sendiri dengan tekan-tahan lalu seret',
      'Halaman pembuka bisa dipilih, tak harus Workspace',
      'Tutorial kini menunjuk halaman lewat identitas, jadi tetap benar '
          'walau urutannya kamu acak',
    ],
  ),
  (
    '2.2.0',
    'Halaman Koleksi',
    [
      'To Do Pool, Quote, dan FYI jadi satu halaman berisi tiga kartu',
      'Tiap kartu punya tiga pintu yang sama: Tambah, Daftar, Impor',
      'Sebelas halaman menyusut jadi sembilan, tiga usap lebih pendek',
    ],
  ),
  (
    '2.1.0',
    'Rasa usap bisa dipilih',
    [
      'Enam gaya perpindahan halaman: Geser, Pudar, Tumpuk, Kartu, Buku, Tenggelam',
    ],
  ),
  (
    '2.0.1',
    'Perbaikan',
    [
      'Saldo Financial berubah minus setelah memasukkan angka belasan digit '
          'lalu menambah satu lagi. Nominal di luar batas kini ditolak dengan '
          'pemberitahuan, bukan diterima diam-diam lalu merusak seluruh saldo',
      'Tombol Lewati / Kembali / Lanjut di tutorial tak lagi bergeser tiap '
          'langkah, posisinya sekarang tetap',
      'Tutorial tak lagi kaku: kartunya muncul dengan gerak, tingginya '
          'berubah halus, dan tombolnya menanggapi sentuhan',
    ],
  ),
  (
    '2.0.0',
    'Rilis matang ke-2',
    [
      'Halaman Sholat: jadwal, wilayah, alarm per waktu, dan nada pilihan sendiri',
      'Jadwal sholat dihitung di HP, tak menyentuh internet sama sekali',
      'Impor Quote & FYI dari berkas .txt / .md, bukan cuma JSON',
      'Tombol "Lihat contoh" di layar impor, bisa disimpan jadi berkas',
      'Arti nomor versi ditetapkan (lihat bagian di bawah)',
    ],
  ),
  (
    '1.8.0',
    'Sholat masuk aplikasi',
    [
      'Rumus jadwal sholat dipindah utuh dari bot WhatsApp lama',
      'Bot lama dipensiunkan: gym, sholat, fokus harian, FYI, quote semua pindah ke sini',
    ],
  ),
  (
    '1.7.0',
    'Impor lebih longgar',
    [
      'Quote: satu baris satu kutipan',
      'FYI: judul di baris sendiri, butir diawali tanda hubung',
    ],
  ),
  ('1.6.0', 'Jadwal sholat', ['Perhitungan offline, 33 kota bawaan']),
  (
    '1.5.0',
    'Gerak tak lagi kaku',
    [
      'Gulir memantul di ujung daftar',
      'Perpindahan layar bergeser-dan-memudar, bukan meluncur penuh',
      'Tombol menyusut saat ditekan; halaman menyusut saat digeser keluar',
      'Durasi pindah halaman ikut jarak, lompatan jauh tak lagi seperti kedipan',
    ],
  ),
  (
    '1.4.2',
    'Perbaikan',
    ['Peraga tutorial meluber saat ukuran huruf dibesarkan'],
  ),
  (
    '1.4.1',
    'Perbaikan',
    [
      'Sidik jari looping: buka kunci → terkunci lagi → minta sidik jari lagi, '
          'tanpa henti. Penyebabnya bukan sidik jarinya, tapi dialog sistem yang '
          'terbaca sebagai "user meninggalkan aplikasi"',
    ],
  ),
  (
    '1.4.0',
    'Kalender',
    [
      'Petak bulan + agenda harian',
      'Titik tanggal dari tiga sumber: acara, tugas Pool bertanggal, hari tercatat',
      'Acara beralarm yang tetap berbunyi walau aplikasi ditutup',
    ],
  ),
  (
    '1.3.0',
    'Catatan yang berhitung',
    [
      'Tulis "belanja 25rb + bensin 30k", angkanya dijumlahkan sendiri',
      'Papan angka bisa dibuka-tutup; total bisa dikirim ke Financial Block',
    ],
  ),
  (
    '1.2.0',
    'Kunci aplikasi',
    [
      'PIN 4–6 angka, sidik jari opsional',
      'Jeda sebelum mengunci ulang, supaya buka galeri sebentar tak menuntut PIN',
    ],
  ),
  (
    '1.1.0',
    'Tutorial yang menunjukkan',
    [
      'Sorotan berpindah menempuh jarak, tidak hilang lalu muncul',
      'Delapan peraga hidup, memperagakan fitur, bukan menceritakannya',
    ],
  ),
  (
    '1.0.3',
    'Perbaikan',
    ['Halaman Pengingat menggambar dua bilah judul bertumpuk'],
  ),
  ('1.0.2', 'Perbaikan', ['Latar ikut menggeser bersama halaman saat diusap']),
  (
    '1.0.1',
    'Perbaikan',
    ['Menekan sebagian pola latar melempar balik ke halaman pertama'],
  ),
  (
    '1.0.0',
    'Rilis pertama',
    [
      'Enam jenis block, Next Day, snapshot harian',
      'Statistik, History, To Do Pool, Quote & FYI',
      'Personalitas: 13 gaya × 7 sudut × 4 kepadatan',
      'Mesin Pengingat, widget layar utama, cadangan satu berkas',
    ],
  ),
];
const kDeveloper = 'Hadi';

/// Bilangan kecil dalam kata, untuk judul yang menyebut jumlah.
///
/// Judul seksi halaman dulu ditulis tangan ("Sembilan halaman") dan basi
/// begitu Financial Room datang: judulnya menyebut sembilan, sementara cap di
/// atasnya, yang dihitung dari daftar halaman, menyebut sepuluh. Sekarang
/// keduanya membaca daftar yang sama. Di luar dua belas jatuh ke angka biasa,
/// bukan ke kata yang salah.
String sebutJumlah(int n) {
  const kata = [
    'Nol', 'Satu', 'Dua', 'Tiga', 'Empat', 'Lima', 'Enam', 'Tujuh', //
    'Delapan', 'Sembilan', 'Sepuluh', 'Sebelas', 'Dua belas',
  ];
  return n >= 0 && n < kata.length ? kata[n] : '$n';
}

/// About — apa aplikasi ini, dan apa yang SENGAJA tidak dilakukannya.
///
/// Bagian "Yang sengaja tidak ada" bukan basa-basi merendah. Setiap batas yang
/// tak dinyatakan akan ditemukan sendiri oleh user pada saat yang paling tidak
/// enak — biasanya saat ia sudah terlanjur mengandalkannya.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(
      backgroundColor: C.bg2,
      surfaceTintColor: Colors.transparent,
      title: Text('About', style: kSub),
    ),
    body: Latar(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
        children: [
          Paper(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Personal Daily Record', style: kJudul),
                const SizedBox(height: 6),
                Text(
                  'Catatan harian pribadi. Blok Catatan tersimpan '
                  'di HP ini dan jalan tanpa internet. Halaman web, sinkron, '
                  'rekam lokasi, dan pembaruan mulai bekerja sesudah kamu '
                  'masuk, dan AI sesudah kamu mengisi kuncinya di Settings.',
                  style: kIsi,
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Cap('Versi $kVersi', C.biru),
                    Cap('HP dan web', C.hijau),
                    Cap('Catatan', C.ungu),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          // Pintu ke FAQ ditaruh DI ATAS, bukan di dasar halaman.
          //
          // Yang membuka About biasanya sedang mencari jawaban, bukan
          // sedang ingin membaca profil aplikasi. Menaruhnya di dasar
          // berarti ia harus melewati seluruh halaman ini lebih dulu untuk
          // sampai ke tempat yang sebenarnya ia tuju.
          Tombol(
            'Pertanyaan yang sering muncul',
            ikon: Icons.help_outline_rounded,
            utama: true,
            onTap: () => bukaFaq(context),
          ),

          jarakSeksi,
          Seksi('Fitur'),
          _Fitur(
            ikon: Icons.edit_note_rounded,
            warna: C.hijau,
            judul: 'Catatan yang berhitung',
            isi:
                'Tulis "belanja 25rb + bensin '
                '30k" dengan bahasamu sendiri; kata diabaikan, angka '
                'dijumlahkan. Baris berawalan # jadi judul, baris dalam '
                'kurung siku tak ikut total, dan angka di kanan tanda '
                'sama-dengan tidak dipercaya karena bisa basi. Ada papan '
                'angka yang bisa dibuka.',
          ),
          _Fitur(
            ikon: Icons.mic_none_rounded,
            warna: C.biru,
            judul: 'Rekaman, foto, dan lampiran',
            isi:
                'Tiap blok catatan punya folder sendiri di Data/Catatan: '
                'teksnya, rekaman suara, foto, dan dokumen yang dititipkan '
                'ada di satu tempat, terbaca dari file manager tanpa '
                'aplikasi ini.',
          ),
          _Fitur(
            ikon: Icons.sync_rounded,
            warna: C.biru,
            judul: 'Tersambung ke web',
            isi:
                'Masuk sekali, lalu Hari, Linimasa, Kalender, Tugas, Kebiasaan, Evaluasi, '
                'Ringkasan, Jurnal, Rekaman, dan Chat ada di sidebar. Blok '
                'Catatan tersinkron dua arah selama aplikasi terbuka. Tanpa '
                'masuk, Catatan tetap jalan seperti biasa.',
          ),
          _Fitur(
            ikon: Icons.lock_rounded,
            warna: C.merah,
            judul: 'Kunci aplikasi',
            isi:
                'PIN empat sampai enam angka, dengan sidik jari sebagai '
                'jalan pintas kalau HP-mu punya. PIN tidak pernah disimpan '
                'sebagai angka, yang tersimpan sidiknya, diaduk puluhan ribu '
                'kali dengan garam acak.',
          ),
          _Fitur(
            ikon: Icons.backup_outlined,
            warna: C.hijau,
            judul: 'Cadangan satu berkas',
            isi:
                'Isi catatan dan setelan digabung jadi satu file JSON yang '
                'kamu simpan sendiri lewat pemilih file Android. Kalau kamu '
                'tidak masuk ke web, ini satu-satunya salinan yang selamat '
                'saat aplikasi dihapus.',
          ),

          jarakSeksi,
          Seksi('Prinsip'),
          Paper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                _Prinsip(
                  'Mulai dari kosong',
                  'Tak ada contoh bawaan yang harus dihapus dulu. Isi '
                      'bawaan selalu jadi beban.',
                ),
                SizedBox(height: 14),
                _Prinsip(
                  'Catatan berdiri sendiri',
                  'Halaman lain datang dari web dan butuh masuk. Catatan '
                      'tidak bergantung pada itu semua.',
                ),
                SizedBox(height: 14),
                _Prinsip(
                  'Catatan tidak hilang diam-diam',
                  'Blok yang foldernya hilang dan isi yang kamu Reset di '
                      'Settings dipindah ke Data/Arsip-lama lebih dulu.',
                ),
                SizedBox(height: 14),
                _Prinsip(
                  'Digambar, bukan digambari',
                  'Pola latar dan papan angka semuanya kode. Nol byte di '
                      'aplikasi, tajam di layar apa pun.',
                ),
              ],
            ),
          ),

          jarakSeksi,
          Seksi('Yang sengaja tidak ada'),
          Paper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                _Prinsip(
                  'Kunci aplikasi itu pintu, bukan brankas',
                  'Ia menahan orang yang memegang HP-mu. Ia tidak '
                      'menyandikan berkasmu: catatan tetap berkas biasa, '
                      'dan siapa pun yang bisa membaca penyimpanan aplikasi, '
                      'HP di-root, cadangan yang disalin keluar, bisa '
                      'membacanya tanpa menyentuh PIN. Simpanlah dengan '
                      'pengetahuan itu.',
                ),
                SizedBox(height: 14),
                _Prinsip(
                  'Tidak ada sinkron di latar belakang',
                  'Catatan dan web disamakan selama aplikasi terbuka. '
                      'Yang ditulis sebelum aplikasi ditutup dikirim saat '
                      'dibuka lagi.',
                ),
                SizedBox(height: 14),
                _Prinsip(
                  'Menghapus aplikasi menghapus semuanya',
                  'Yang selamat hanya yang sudah terkirim ke web dan berkas '
                      'cadangan yang kamu simpan sendiri.',
                ),
              ],
            ),
          ),

          jarakSeksi,
          Seksi('Arti nomor versi'),
          Paper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nomor versi di sini bukan semver. Di semver, digit '
                  'pertama naik kalau ada yang rusak dari versi lama, di '
                  'sini artinya lain, dan ini dicatat supaya tak jadi '
                  'teka-teki sendiri enam bulan lagi.',
                  style: kRedup,
                ),
                const SizedBox(height: 14),
                ...const [
                  (
                    'Digit ke-1',
                    'Rilis ke-berapa yang sudah dimatangkan. '
                        'Naik hanya saat sebuah versi dinyatakan siap pakai, '
                        'bukan saat ada fitur baru.',
                  ),
                  (
                    'Digit ke-2',
                    'Uji fitur sejak rilis itu. Tiap fitur '
                        'yang masuk menaikkannya satu.',
                  ),
                  ('Digit ke-3', 'Perbaikan bug sejak fitur terakhir.'),
                  (
                    'Naik',
                    'Tak ada digit 10. Sepuluh perbaikan bug '
                        'berubah jadi satu fitur; sepuluh fitur berubah jadi '
                        'satu rilis matang. 2.9.9 -> 3.0.0.',
                  ),
                ].map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 74,
                          child: Text(
                            e.$1,
                            style: TextStyle(
                              fontSize: uk(13),
                              fontWeight: FontWeight.w700,
                              color: C.utama,
                            ),
                          ),
                        ),
                        Expanded(child: Text(e.$2, style: kRedup)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Jadi 2.0.0 berarti: rilis matang kedua, belum ada fitur '
                  'baru dan belum ada bug diperbaiki sesudahnya. Yang '
                  'pertama adalah 1.0.0, 6 Agustus 2026.',
                  style: kLabel,
                ),
              ],
            ),
          ),

          jarakSeksi,
          Seksi('Riwayat versi'),
          // Hanya versi terbaru yang tergelar.
          //
          // Riwayat ini tumbuh tiap rilis dan tak pernah menyusut. Yang
          // dicari orang saat membukanya hampir selalu satu hal: apa yang
          // berubah di versi yang barusan ia pasang. Menggelar seluruhnya
          // membuat jawaban itu tenggelam di antara tiga puluh entri yang
          // sudah tak berlaku lagi.
          //
          // Yang lama tetap ada, lengkap, di balik satu ketukan.
          const _RiwayatVersi(),

          jarakSeksi,
          Paper(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text('Dibuat oleh', style: kLabel),
                const SizedBox(height: 6),
                Text(
                  kDeveloper,
                  style: TextStyle(
                    fontSize: uk(20),
                    fontWeight: FontWeight.w700,
                    color: C.teks,
                  ),
                ),
                const SizedBox(height: 14),
                Text('Versi $kVersi', style: kRedup),
                const SizedBox(height: 4),
                Text('Tutorial bisa diulang lewat sidebar', style: kLabel),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Fitur extends StatelessWidget {
  final IconData ikon;
  final Color warna;
  final String judul;
  final String isi;

  const _Fitur({
    required this.ikon,
    required this.warna,
    required this.judul,
    required this.isi,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Paper(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: warna.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(C.radius * 0.6),
            ),
            child: Icon(ikon, size: 18, color: warna),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(judul, style: kBlockNama),
                const SizedBox(height: 4),
                Text(isi, style: kRedup),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Satu baris riwayat versi.
///
/// Yang sedang dipakai diberi pita dan cap, bukan sekadar dicetak tebal: di
/// daftar panjang berisi angka-angka mirip, tebal saja tak cukup menonjol untuk
/// menjawab "aku yang mana?" dalam sekali lirik.
class _Versi extends StatelessWidget {
  final String versi;
  final String judul;
  final List<String> butir;
  final bool sekarang;

  const _Versi({
    required this.versi,
    required this.judul,
    required this.butir,
    required this.sekarang,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Paper(
      pita: sekarang ? C.utama : null,
      angkat: sekarang ? Angkat.sedang : Angkat.rendah,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                versi,
                style: angka(
                  15.5,
                  sekarang ? C.utama : C.teks,
                  FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              // Judul rilis dibungkus, tidak dipotong. Dulu dipaksa satu
              // baris, dan judul yang agak panjang terbaca "Jadwal berjam,
              // Timeline, da..." di layar sempit atau huruf besar, tanpa
              // jalan membaca sisanya.
              Expanded(
                child: Text(
                  judul,
                  style: TextStyle(
                    fontSize: uk(13.5),
                    fontWeight: FontWeight.w600,
                    color: C.redup,
                  ),
                ),
              ),
              if (sekarang) Cap('terpasang', C.utama, padat: true),
            ],
          ),
          const SizedBox(height: 8),
          ...butir.map(
            (b) => Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 6, right: 9),
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: C.samar,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Expanded(child: Text(b, style: kRedup)),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Prinsip extends StatelessWidget {
  final String judul;
  final String isi;
  const _Prinsip(this.judul, this.isi);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        judul,
        style: TextStyle(
          fontSize: uk(14.5),
          fontWeight: FontWeight.w600,
          color: C.teks,
        ),
      ),
      const SizedBox(height: 3),
      Text(isi, style: kRedup),
    ],
  );
}

/// Riwayat versi: yang terbaru tergelar, sisanya di balik lipatan.
class _RiwayatVersi extends StatefulWidget {
  const _RiwayatVersi();

  @override
  State<_RiwayatVersi> createState() => _RiwayatVersiState();
}

class _RiwayatVersiState extends State<_RiwayatVersi> {
  bool buka = false;

  @override
  Widget build(BuildContext context) {
    // Versi sekarang dicari lewat nomornya, bukan diambil yang pertama:
    // urutan daftar bisa saja tak sesuai dugaan, dan yang tergelar harus
    // benar-benar versi yang sedang dipakai.
    final i = kRiwayat.indexWhere((v) => v.$1 == kVersi);
    final terbaru = i >= 0 ? i : 0;
    final lama = [
      for (var k = 0; k < kRiwayat.length; k++)
        if (k != terbaru) kRiwayat[k],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (kRiwayat.isNotEmpty)
          _Versi(
            versi: kRiwayat[terbaru].$1,
            judul: kRiwayat[terbaru].$2,
            butir: kRiwayat[terbaru].$3,
            sekarang: true,
          ),
        if (lama.isNotEmpty) ...[
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => setState(() => buka = !buka),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      buka
                          ? 'Sembunyikan versi sebelumnya'
                          : 'Tampilkan versi sebelumnya',
                      style: TextStyle(
                        fontSize: uk(13),
                        fontWeight: FontWeight.w600,
                        color: C.utama,
                      ),
                    ),
                  ),
                  Text('${lama.length} versi', style: kLabel),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: buka ? 0.5 : 0,
                    duration: Gerak.sedang,
                    curve: Gerak.luwes,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: C.utama,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (buka)
            ...lama.map(
              (v) => _Versi(
                versi: v.$1,
                judul: v.$2,
                butir: v.$3,
                sekarang: false,
              ),
            ),
        ],
      ],
    );
  }
}
