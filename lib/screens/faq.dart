import 'package:flutter/material.dart';

import '../theme.dart';

/// FAQ — satu tempat untuk semua penjelasan panjang.
///
/// ## Kenapa ada
///
/// Sampai 5.0.2 keterangan tersebar di halamannya masing-masing: alasan sebuah
/// setelan dibuat begitu, apa akibatnya kalau dimatikan, kenapa sesuatu
/// sengaja tidak ada. Isinya benar dan berguna, tapi ia dibaca **sekali** lalu
/// menempati ruang selamanya, dan mendorong setelan yang sesungguhnya ingin
/// disentuh sampai jauh ke bawah layar.
///
/// Di sini penjelasannya tetap ada dan tetap lengkap, tapi dibuka saat DICARI,
/// bukan dipaksa terbaca tiap kali halamannya dibuka.
///
/// ## Kenapa berupa daftar terlipat, bukan satu halaman panjang
///
/// FAQ yang tergelar seluruhnya sama saja memindahkan masalah: teks yang tadi
/// menumpuk di banyak halaman jadi menumpuk di satu halaman. Yang terlipat
/// bisa dipindai judulnya dulu, dan itu cara orang benar-benar mencari jawaban.
///
/// ## Tautan dari halaman asalnya
///
/// Tiap butir punya [FaqButir.id] yang stabil. Halaman yang penjelasannya
/// pindah ke sini menyisakan tautan kecil "Kenapa begini?" yang membuka FAQ
/// dengan butir itu **diangkat ke paling atas dan sudah terbuka**.
///
/// Diangkat, bukan digulir. Percobaan pertama memakai `Scrollable.ensureVisible`
/// atas [GlobalKey] milik butirnya, dan itu gagal diam-diam: daftar ini hanya
/// membangun butir yang terlihat, jadi butir yang jauh di bawah tak pernah
/// punya konteks untuk digulir ke arahnya. Halamannya terbuka di puncak seolah
/// tak terjadi apa-apa. Mengangkatnya ke atas tak bergantung pada apakah
/// sesuatu sudah dibangun, jadi ia tak bisa gagal dengan cara yang sama.
class FaqButir {
  /// Penanda stabil untuk ditautkan dari halaman lain.
  ///
  /// JANGAN diubah sesudah dipakai: tautan yang menunjuk id yang tak ada tidak
  /// gagal dengan galat, ia cuma membuka FAQ di puncak seolah tak terjadi apa-
  /// apa. Kegagalan yang paling mudah lolos dari pemeriksaan.
  final String id;
  final String kategori;
  final String tanya;
  final String jawab;

  const FaqButir({
    required this.id,
    required this.kategori,
    required this.tanya,
    required this.jawab,
  });
}

/// Seluruh isi FAQ.
///
/// Ditulis di kode, bukan disimpan sebagai data yang bisa disunting: isinya
/// menjelaskan aplikasi ini sendiri, jadi ia harus ikut berubah bersama
/// kodenya. Aturan yang sama dengan [Tips].
const kFaq = <FaqButir>[
  FaqButir(
    id: 'data-di-mana',
    kategori: 'Data',
    tanya: 'Data saya disimpan di mana?',
    jawab:
        'Catatan ada di perangkat ini saja, di folder '
        'Android/data/com.hadi.workspace, selama kamu belum masuk ke web.\n\n'
        'Sesudah masuk, blok Catatan beserta rekaman, foto, dan dokumennya '
        'dikirim ke servermu dan disamakan dengan web. Kalender, tugas, '
        'kebiasaan, jurnal, evaluasi, transkrip, dan chat memang tinggal di '
        'server itu; HP hanya menyimpan salinan terakhirnya.\n\n'
        'Selain itu internet hanya dipakai untuk rekam lokasi, AI, dan '
        'pembaruan. Semuanya mati sampai kamu masuk atau mengaturnya.\n\n'
        'Folder itu bisa kamu buka sendiri lewat kabel ke komputer. Tiap blok '
        'catatan punya folder di Data/Catatan, bernama sama dengan nama '
        'bloknya: teksnya berkas biasa, rekaman dan foto tersimpan apa adanya.',
  ),
  FaqButir(
    id: 'data-hilang',
    kategori: 'Data',
    tanya: 'Kalau aplikasi dihapus, data ikut hilang?',
    jawab:
        'Ya, kecuali yang sudah sampai ke web: sesudah pasang ulang dan '
        'masuk lagi, bloknya ditarik kembali dan berkasnya bisa diunduh satu '
        'per satu.\n\n'
        'Sebelum mengganti HP atau memasang ulang, buat cadangan lewat '
        'Settings, lalu simpan berkasnya di tempat yang bukan HP ini.',
  ),
  FaqButir(
    id: 'arsip-lama',
    kategori: 'Data',
    tanya: 'Apa isi folder Arsip-lama?',
    jawab:
        'Data/Arsip-lama berisi apa pun yang disingkirkan aplikasi tanpa '
        'dihapus. Blok Catatan yang foldernya hilang disimpan ke '
        'Data/Arsip-lama/<waktu>/catatan-hilang.json. Reset Catatan di '
        'Settings membuat Data/Arsip-lama/<waktu>-reset-catatan/ berisi '
        'state-sebelum-reset.json, catatan-lama.json, README.txt, dan folder '
        'Catatan/ yang dipindahkan. Memulihkan cadangan juga menyalin '
        'state.json lama ke sini lebih dulu.\n\n'
        'Arsip dari versi lama (task, block, pool) tetap ada kalau dulu '
        'pernah dibuat. Aplikasi tidak pernah membaca atau mengubah folder '
        'ini; hanya tombol Bersihkan file lama di Settings yang bisa '
        'menghapusnya.\n\n'
        'Backup di aplikasi tidak membawa folder ini. Salin sendiri lewat '
        'file manager kalau ingin menyimpannya di tempat lain.',
  ),
  FaqButir(
    id: 'reset-data',
    kategori: 'Data',
    tanya: 'Apa yang terjadi saat saya menekan Reset?',
    jawab:
        'Reset Catatan mengosongkan semua blok Catatan. Sebelum tombol Reset '
        'di dialog bisa ditekan, kamu harus mengetik kata RESET persis: huruf '
        'besar semua dan tanpa spasi.\n\n'
        'Tidak ada yang dihapus. Sebelum apa pun dikosongkan, aplikasi '
        'membuat folder Data/Arsip-lama/<waktu>-reset-catatan, menyalin '
        'state.json utuh ke state-sebelum-reset.json, menulis isinya ke '
        'catatan-lama.json, menulis README.txt, dan memindahkan folder '
        'Data/Catatan ke dalam Catatan/. Kalau foldernya gagal dipindahkan, '
        'pesan di puncak Settings menyebutnya dan foldernya tetap di '
        'tempatnya.\n\n'
        'Reset ditolak selagi ada rekaman yang sedang berjalan.',
  ),
  FaqButir(
    id: 'bersihkan-file',
    kategori: 'Data',
    tanya: 'Apa yang dihapus tombol Bersihkan file lama?',
    jawab:
        'Dua hal, dan keduanya hilang permanen. Pertama, file harian lama di '
        'Data/<tahun>/<bulan>/, sisa hari-hari yang dulu dibekukan oleh '
        'versi lama. Versi ini tidak menulisnya lagi. Kedua, seluruh isi '
        'Data/Arsip-lama: arsip pembaruan data, arsip tiap Reset, dan '
        'catatan-hilang.json.\n\n'
        'Berbeda dari Reset, tidak ada yang diarsipkan lebih dulu, karena '
        'tempat arsipnya sendiri yang dibersihkan. Sebelum menghapus, '
        'aplikasi menyebut jumlah file dan ukurannya, lalu kamu harus '
        'mengetik RESET persis.\n\n'
        'Catatan, setelan, dan state.json tidak tersentuh. Kalau ada '
        'yang masih ingin disimpan, salin foldernya lewat file manager '
        'dulu.',
  ),
  FaqButir(
    id: 'catatan-folder-hilang',
    kategori: 'Data',
    tanya: 'Kenapa catatan saya hilang setelah folder dihapus?',
    jawab:
        'Karena folder Data/Catatan/<nama blok> adalah rumah sebuah blok '
        'Catatan. Kalau foldernya dihapus atau dipindah lewat file manager, '
        'blok itu ikut hilang dari aplikasi. Sebelum dikeluarkan, judul, '
        'teks, dan daftar rekaman, foto, serta lampirannya disimpan ke '
        'Data/Arsip-lama/<waktu>/catatan-hilang.json. Berkas rekaman, foto, '
        'dan lampiran aslinya tidak ikut, karena sudah tidak ada di '
        'tempatnya.\n\n'
        'Pemeriksaannya berjalan saat aplikasi dibuka dan saat halaman '
        'Catatan dibuka.\n\n'
        'Ada beberapa pengaman. Pemeriksaan tidak berjalan kalau penyimpanan '
        'tampak belum siap, misalnya state.json tidak terbaca atau folder '
        'Data tidak ada. Blok yang cuma berjudul dilewati karena belum pernah '
        'menulis berkas apa pun. Blok yang diubah kurang dari sepuluh menit '
        'lalu dan blok yang sedang direkam juga dilewati. Kalau salah satu '
        'folder yang dipakai blok itu masih ada, blok itu dianggap utuh.\n\n'
        'Kalau catatan sudah terlanjur keluar, buka catatan-hilang.json di '
        'arsipnya: teksnya ada di sana.',
  ),
  FaqButir(
    id: 'rekam-latar',
    kategori: 'Rekaman',
    tanya: 'Rekaman berhenti kalau saya keluar aplikasi?',
    jawab:
        'Tidak. Rekaman berjalan di layanan latar depan, jadi ia terus '
        'merekam saat layar mati, saat kamu membuka aplikasi lain, bahkan saat '
        'kartu aplikasi digeser dari daftar aplikasi terkini.\n\n'
        'Notifikasi yang muncul selama merekam bukan gangguan, melainkan '
        'bagian dari aturan Android: kamu berhak melihat bahwa mikrofonmu '
        'sedang hidup.',
  ),
  FaqButir(
    id: 'rekam-terputus',
    kategori: 'Rekaman',
    tanya: 'Rekaman panjang saya terputus di tengah. Kenapa?',
    jawab:
        'Hampir selalu karena penghemat baterai bawaan HP, terutama di '
        'Xiaomi, Oppo, Vivo, dan Realme. Sistem membunuh aplikasi tanpa '
        'peringatan apa pun.\n\n'
        'Buka Settings lalu halaman Izin, dan bebaskan aplikasi ini dari '
        'penghemat baterai. Autostart pabrikan juga perlu dinyalakan, dan itu '
        'tidak bisa diperiksa dari dalam aplikasi, jadi harus kamu pastikan '
        'sendiri.',
  ),
  FaqButir(
    id: 'kunci-jeda',
    kategori: 'Keamanan',
    tanya: 'Kenapa ada jeda sebelum aplikasi mengunci lagi?',
    jawab:
        'Supaya keluar sebentar tidak berarti mengetik PIN lagi.\n\n'
        'Membuka galeri untuk memilih gambar, atau menjawab satu pesan, '
        'membuat aplikasi ini berhenti jadi yang terdepan. Tanpa jeda, semua '
        'itu menuntut PIN diketik ulang, dan kunci yang terlalu sering '
        'menghalangi akhirnya dimatikan orang sama sekali.',
  ),
  FaqButir(
    id: 'susunan-folder',
    kategori: 'Data',
    tanya: 'Kenapa rekaman dan foto tidak disimpan di dalam berkas data?',
    jawab:
        'Karena ukurannya jauh berbeda. Rekaman kuliah 90 menit sekitar '
        '65 MB, dan satu foto 2 sampai 5 MB.\n\n'
        'Berkas data utama dibaca utuh tiap aplikasi dibuka dan ditulis ulang '
        'tiap satu catatan berubah. Kalau rekaman ikut di dalamnya, aplikasi '
        'akan melambat sebanding dengan banyaknya rekaman yang kamu simpan.\n\n'
        'Akibatnya menyalin berkas data saja tidak membawa suara dan foto. '
        'Salin seluruh folder Data untuk cadangan yang utuh, atau satu folder '
        'blok saja kalau cuma butuh satu topik.',
  ),
  FaqButir(
    id: 'folder-terhapus',
    kategori: 'Data',
    tanya: 'Kenapa aplikasi ini tidak meminta izin penyimpanan?',
    jawab:
        'Karena semua datanya tinggal di folder milik aplikasi sendiri, dan '
        'folder itu tidak butuh izin apa pun.\n\n'
        'Konsekuensinya menghapus aplikasi ikut menghapus foldernya. Salin '
        'dulu isinya sebelum uninstall.',
  ),
  FaqButir(
    id: 'pulihkan-mengganti',
    kategori: 'Data',
    tanya: 'Memulihkan cadangan itu menggabung atau mengganti?',
    jawab:
        'Mengganti seluruh catatan dan setelan, bukan menggabung.\n\n'
        'Menggabung dua isi yang bertabrakan menghasilkan data yang tidak '
        'bisa dipercaya, dan tidak ada yang menyadarinya sampai isinya '
        'dipakai.\n\n'
        'Yang ada di HP tidak ditimpa begitu saja: state.json disalin utuh ke '
        'satu folder baru di Data/Arsip-lama lebih dulu. Kalau pemulihan '
        'gagal di tengah jalan, semuanya dikembalikan seperti semula.\n\n'
        'Cadangan dari versi sebelum 8.0.0 tetap bisa dipulihkan. Task, '
        'koleksi, dan snapshot di dalamnya dilewati karena fiturnya sudah '
        'dihapus.',
  ),
  FaqButir(
    id: 'izin-senyap',
    kategori: 'Rekaman',
    tanya: 'Kenapa ada halaman Izin sendiri?',
    jawab:
        'Karena rekaman gagal tanpa suara kalau izinnya kurang: ia cuma '
        'terputus, tanpa pesan apa pun.\n\n'
        'Kegagalan yang tidak terlihat tidak bisa ditunggu sampai terjadi. '
        'Karena itu keadaan tiap izin ditampilkan terus di satu tempat, '
        'lengkap dengan jalan pintas ke setelannya masing-masing.',
  ),
  FaqButir(
    id: 'sinkron',
    kategori: 'Internet',
    tanya: 'Bagaimana Catatan disamakan dengan web?',
    jawab:
        'Otomatis selama aplikasinya terbuka: sesaat sesudah kamu mengubah '
        'sesuatu, saat aplikasi dibuka, dan tiap beberapa menit. Rekaman, '
        'foto, dan dokumen hanya dikirim lewat Wi-Fi; ini bisa diubah di '
        'Pengaturan web.\n\n'
        'Kalau blok yang sama ditulis di HP dan di web sebelum sempat '
        'disamakan, tulisan HP menjadi blok baru berakhiran "(HP)" dan yang di '
        'web dibiarkan. Tidak ada tulisan yang ditimpa.\n\n'
        'Yang kamu hapus di HP ikut terhapus di web. Yang terhapus di web '
        'hanya ditandai di HP, dan kamu yang memilih: hapus juga, atau kirim '
        'lagi. Berkas yang ditambahkan lewat web diunduh saat diketuk.\n\n'
        'Tanpa internet, halaman lain menampilkan salinan terakhir. Yang kamu '
        'ubah di sana disimpan dan dikirim saat tersambung.',
  ),
  FaqButir(
    id: 'rekam-lokasi',
    kategori: 'Internet',
    tanya: 'Apa yang dikirim oleh rekam lokasi?',
    jawab:
        'Hanya titik lokasi: waktu, lintang, bujur, dan ketelitiannya, '
        'ditambah selisih zona waktu HP. Tujuannya server tempat HP ini '
        'disambungkan, tidak ke tempat lain.\n\n'
        'Selama tidak ada internet, titiknya menunggu di HP dan dihapus '
        'sesudah terkirim. Jeda menghentikan perekaman seketika. Putuskan HP '
        'ini menghapus sambungannya beserta titik yang belum terkirim.\n\n'
        'Saat kamu diam di satu tempat, pencarian lokasinya dimatikan supaya '
        'hemat baterai, dan menyala lagi begitu HP bergerak. Karena itu titik '
        'pertama sesudah berangkat bisa terlambat beberapa menit.',
  ),
  FaqButir(
    id: 'linimasa-peta',
    kategori: 'Internet',
    tanya: 'Siapa yang tahu daerah yang kubuka di Linimasa?',
    jawab:
        'Gambar petanya diambil dari OpenStreetMap, jadi server mereka tahu '
        'potongan peta mana yang diminta HP-mu. Titik lokasi, nama tempat, dan '
        'akunmu tidak ikut dikirim ke sana.\n\n'
        'Potongan yang sudah diambil disimpan di HP supaya tidak diminta '
        'berulang. Hapus riwayat lokasi di Pengaturan web ikut membuangnya.\n\n'
        'Tombol Lihat di Google Maps, kalau kamu ketuk, membuka tempat itu di '
        'Google Maps, jadi Google tahu letak yang kamu lihat.',
  ),
  FaqButir(
    id: 'timeline-google',
    kategori: 'Internet',
    tanya: 'Bagaimana memindahkan Timeline dari Google Maps?',
    jawab:
        'Di Pengaturan web bagian Lokasi, ketuk Impor Timeline lalu pilih '
        'Timeline.json hasil ekspor dari HP Android. Berkasnya dikirim ke '
        'servermu, tidak ke tempat lain. Mengimpor ulang tidak membuat isinya '
        'dobel.\n\n'
        'Ekspor Timeline menyimpan seluruh riwayatmu dalam bentuk yang sama. '
        'Google tidak menyertakan nama tempat, jadi yang belum kamu beri nama '
        'tampil dengan nama dari peta kalau servermu mengirimkannya, '
        'selain itu Tanpa nama.',
  ),
  FaqButir(
    id: 'ai-kunci',
    kategori: 'Internet',
    tanya: 'Apa yang dikirim ke AI?',
    jawab:
        'Hanya yang kamu minta, saat kamu menekannya: isi satu catatan untuk '
        'Rapikan atau Ringkas, atau satu rekaman untuk Transkrip. Tujuannya '
        'penyedia yang alamatnya kamu isi sendiri, dan namanya ditampilkan '
        'sebelum dikirim. Lokasi tidak pernah dikirim ke AI.\n\n'
        'Kunci API disimpan tersandi di HP ini dan tidak ikut berkas Backup, '
        'jadi perlu diisi lagi sesudah pindah HP.\n\n'
        'Jawaban AI bisa salah. Karena itu hasilnya ditampilkan dulu dan '
        'hanya ditambahkan di bawah tulisanmu.',
  ),
  FaqButir(
    id: 'pembaruan',
    kategori: 'Internet',
    tanya: 'Apa yang terjadi saat memperbarui aplikasi?',
    jawab:
        'Berkas barunya diunduh dari servermu dan dicocokkan dulu. Lalu '
        'catatan dan setelan disalin ke Download/Personal Daily Record, '
        'supaya tetap ada walau aplikasinya dicopot. Baru sesudah itu layar '
        'Pasang milik Android dibuka.\n\n'
        'Salinan itu teks biasa yang bisa dibuka dari pengelola berkas, tanpa '
        'rekaman, foto, dan dokumen. Berkas-berkas itu tetap di tempatnya '
        'saat memperbarui, tetapi ikut hilang kalau aplikasinya dicopot.',
  ),
  FaqButir(
    id: 'kunci-aplikasi',
    kategori: 'Keamanan',
    tanya: 'Seberapa aman kunci aplikasi?',
    jawab:
        'Kunci ini pintu, bukan brankas. Ia menghalangi orang yang '
        'meminjam HP-mu membuka aplikasinya.\n\n'
        'Data di dalam folder tidak dienkripsi oleh kunci ini. Siapa pun yang '
        'bisa membuka folder data lewat komputer tetap bisa membacanya. '
        'Karena itu jangan memakai PIN yang sama dengan PIN yang benar-benar '
        'penting.',
  ),
];

/// Kategori sesuai urutan kemunculannya di [kFaq].
List<String> get kFaqKategori {
  final out = <String>[];
  for (final b in kFaq) {
    if (!out.contains(b.kategori)) out.add(b.kategori);
  }
  return out;
}

/// Buka FAQ, boleh langsung pada butir tertentu.
Future<void> bukaFaq(BuildContext context, {String? fokus}) => Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => FaqScreen(fokus: fokus)),
);

/// Tautan kecil "Kenapa begini?" untuk ditaruh di bawah setelan.
///
/// Sengaja kecil dan redup: ia jalan keluar bagi yang penasaran, bukan sesuatu
/// yang harus dibaca dulu sebelum memakai setelannya.
class TautanFaq extends StatelessWidget {
  final String id;
  final String label;

  const TautanFaq(this.id, {super.key, this.label = 'Kenapa begini?'});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => bukaFaq(context, fokus: id),
    behavior: HitTestBehavior.opaque,
    child: Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Flexible: di dalam dialog yang sempit dan di huruf terbesar,
          // label yang tak muat turun ke baris berikut, bukan meluber
          // (invarian I4). Selama muat, tak ada yang berubah.
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: uk(11.5),
                fontWeight: FontWeight.w600,
                color: C.utama,
              ),
            ),
          ),
          const SizedBox(width: 3),
          Icon(Icons.north_east_rounded, size: 12, color: C.utama),
        ],
      ),
    ),
  );
}

class FaqScreen extends StatefulWidget {
  /// Butir yang langsung dibuka saat halaman muncul.
  final String? fokus;

  const FaqScreen({super.key, this.fokus});

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  /// Butir yang sedang terbuka. Boleh lebih dari satu: orang yang membandingkan
  /// dua jawaban tak seharusnya kehilangan yang pertama saat membuka kedua.
  late final Set<String> terbuka = {if (widget.fokus != null) widget.fokus!};

  /// Butir yang ditunjuk tautan, kalau id-nya memang ada.
  FaqButir? get _fokus {
    if (widget.fokus == null) return null;
    for (final b in kFaq) {
      if (b.id == widget.fokus) return b;
    }
    // Id yang tak dikenal DIABAIKAN, bukan bikin halaman gagal. Tautan usang
    // sesudah butirnya diganti nama masih membuka FAQ yang utuh.
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final fokus = _fokus;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: C.bg2,
        surfaceTintColor: Colors.transparent,
        title: Text('FAQ', style: kSub),
      ),
      body: Latar(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
          children: [
            Text(
              fokus == null
                  ? 'Penjelasan yang dulu tersebar di tiap halaman, '
                        'dikumpulkan di sini. Ketuk pertanyaan untuk membuka '
                        'jawabannya.'
                  : 'Ini yang kamu cari. Pertanyaan lainnya ada di bawah.',
              style: kRedup,
            ),
            if (fokus != null) ...[
              const SizedBox(height: 14),
              _butir(fokus),
              jarakSeksi,
              Seksi('Pertanyaan lain'),
            ],
            for (final kategori in kFaqKategori) ...[
              // Kategori yang isinya habis diangkat ke atas tak perlu
              // menyisakan judul kosong.
              if (kFaq.any((e) => e.kategori == kategori && e != fokus)) ...[
                jarakSeksi,
                Seksi(kategori),
                for (final b in kFaq.where(
                  (e) => e.kategori == kategori && e != fokus,
                ))
                  _butir(b),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _butir(FaqButir b) {
    final buka = terbuka.contains(b.id);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Paper(
        padding: EdgeInsets.zero,
        angkat: buka ? Angkat.sedang : Angkat.rendah,
        pita: buka ? C.utama : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () => setState(() {
                if (buka) {
                  terbuka.remove(b.id);
                } else {
                  terbuka.add(b.id);
                }
              }),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                child: Row(
                  children: [
                    Expanded(child: Text(b.tanya, style: kBlockNama)),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: buka ? 0.5 : 0,
                      duration: Gerak.sedang,
                      curve: Gerak.luwes,
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: buka ? C.utama : C.samar,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: Gerak.sedang,
              curve: Gerak.luwes,
              alignment: Alignment.topCenter,
              child: buka
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(height: 1, color: C.border),
                          const SizedBox(height: 12),
                          Text(b.jawab, style: kIsi.copyWith(height: 1.55)),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}
