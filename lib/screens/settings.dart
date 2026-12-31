import 'package:flutter/material.dart';

import '../ai.dart';
import '../arsip_data.dart' show teksUkuran;
import '../kunci.dart';
import '../lokasi.dart';
import '../models.dart';
import '../server.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/dialog_reset.dart';
import 'ai.dart';
import 'faq.dart';
import 'izin.dart';
import 'kunci.dart';
import 'lokasi.dart';
import 'pembaruan.dart';
import 'web/setelan.dart';
import 'web/umum.dart' show HalamanWeb;

/// Settings — keputusan yang dibuat sekali lalu dilupakan.
///
/// Sejak 8.0.0 halaman Personalitas dihapus: tema yang terakhir dipilih
/// tetap dipakai, tapi tak ada lagi pengaturnya.
class SettingsScreen extends StatefulWidget {
  final AppState state;

  /// Dipanggil kalau tema berubah — pemanggil perlu membangun ulang seluruh
  /// aplikasi, karena palet dibaca saat build, bukan lewat InheritedWidget.
  final VoidCallback? onTema;

  const SettingsScreen({super.key, required this.state, this.onTema});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// Kalimat sendiri di layar pembuka.
  ///
  /// Controller dipegang State, bukan dibuat di dalam builder: yang lahir
  /// di builder kehilangan seluruh ketikan tiap kali halaman digambar
  /// ulang, dan halaman ini digambar ulang tiap satu sakelar disentuh.
  late final _teksPembuka = TextEditingController(
    text: widget.state.settings.pembukaTeks,
  );

  String? pesan;
  bool? sidikJariAda;
  KeadaanLokasi _lokasi = const KeadaanLokasi();

  /// Satu Reset sedang berjalan, dan jenis yang berjalan. Selama itu semua
  /// tombol Reset mati: dua pemindahan data besar tak boleh bertumpuk.
  bool _sibukReset = false;
  JenisReset? _jenisReset;

  /// Bersihkan file lama sedang berjalan. Selama itu tombol Reset juga mati.
  bool _sibukBersih = false;

  /// Hasil Reset terakhir, di puncak halaman. Terpisah dari [pesan] karena
  /// warnanya bisa hijau, oranye, atau merah.
  ({String teks, Color warna})? _bannerReset;

  /// Tombol Reset ada di dasar halaman, sedangkan kabar hasilnya di puncak.
  /// Tanpa menggulir ke atas, hasil Reset terbaca seperti tidak terjadi apa
  /// pun. Milik State ini dan dibuang di [dispose].
  final _gulir = ScrollController();

  @override
  void initState() {
    super.initState();
    // Ditanyakan ke perangkat, bukan diasumsikan: menawarkan sakelar sidik jari
    // di HP yang tak punya sensor (atau punya tapi belum mendaftarkan satu pun
    // sidik) berarti menjanjikan sesuatu yang tak akan pernah bekerja.
    Kunci.adaSidikJari().then((ada) {
      if (mounted) setState(() => sidikJariAda = ada);
    });
    _bacaLokasi();
  }

  Future<void> _bacaLokasi() async {
    try {
      final k = await Lokasi.keadaan();
      if (mounted) setState(() => _lokasi = k);
    } catch (_) {}
  }

  Future<void> _simpan() async {
    await Store.save(widget.state);
    if (mounted) setState(() {});
  }

  Settings get s => widget.state.settings;

  // ── kunci aplikasi ──────────────────────────────────────────────────────

  /// Membuka layar PIN penuh dan mengembalikan PIN yang lolos, atau null.
  Future<String?> _mintaPin(ModeKunci mode) => Navigator.push<String>(
    context,
    MaterialPageRoute(
      builder: (_) => KunciScreen(
        settings: s,
        mode: mode,
        bolehBatal: true,
        onLolos: (pin) => Navigator.pop(context, pin),
      ),
    ),
  );

  Future<void> _pasangPin() async {
    final pin = await _mintaPin(ModeKunci.pasang);
    if (pin == null || !mounted) return;
    await Kunci.pasang(s, pin);
    await _simpan();
    if (mounted) setState(() => pesan = 'Kunci aplikasi menyala.');
  }

  Future<void> _gantiPin() async {
    // Yang lama diminta lebih dulu. Tanpa ini, siapa pun yang menemukan HP
    // dalam keadaan sudah terbuka bisa mengganti PIN-nya dan mengunci
    // pemiliknya keluar dari catatannya sendiri.
    final lama = await _mintaPin(ModeKunci.pastikan);
    if (lama == null || !mounted) return;
    await _pasangPin();
  }

  Future<void> _cabutPin() async {
    final lama = await _mintaPin(ModeKunci.pastikan);
    if (lama == null || !mounted) return;
    Kunci.lepas(s);
    await _simpan();
    if (mounted) setState(() => pesan = 'Kunci aplikasi dimatikan.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(
      backgroundColor: C.bg2,
      surfaceTintColor: Colors.transparent,
      title: Text('Settings', style: kSub),
    ),
    body: Latar(
      child: ListView(
        controller: _gulir,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
        children: [
          if (pesan != null) Pesan(pesan!, warna: C.hijau),
          if (_bannerReset != null)
            Pesan(
              _bannerReset!.teks,
              key: const ValueKey('banner-reset'),
              warna: _bannerReset!.warna,
            ),

          // Paling atas dengan sengaja. Izin yang kurang membuat alarm
          // dan rekaman gagal SENYAP — tak ada pesan galat, cuma tak
          // terjadi apa-apa — jadi ia harus terlihat sebelum dicari.
          Seksi('Izin'),
          Paper(
            angkat: Angkat.rendah,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mikrofon dan notifikasi untuk rekaman, beserta '
                  'keadaannya sekarang.',
                  style: kRedup,
                ),
                const SizedBox(height: 12),
                Tombol(
                  'Periksa izin',
                  ikon: Icons.verified_user_outlined,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const IzinScreen()),
                  ),
                ),
              ],
            ),
          ),

          jarakSeksi,
          Seksi('Web'),
          _pintu(
            Server.masuk
                ? 'Tersambung. Sinkron, halaman pertama, tema hari, visi, jam, '
                      'lokasi, Claude, dan perangkat.'
                : 'Belum masuk. Kalender, tugas, jurnal, chat, dan sinkron '
                      'catatan butuh masuk sekali.',
            Server.masuk ? 'Pengaturan web' : 'Masuk ke web',
            Icons.cloud_outlined,
            const HalamanWeb('Pengaturan web', child: SetelanWebLayar()),
          ),

          jarakSeksi,
          Seksi('Rekam lokasi'),
          _pintu(
            _lokasi.ringkas,
            'Atur rekam lokasi',
            Icons.location_on_outlined,
            const LokasiScreen(),
          ),

          jarakSeksi,
          Seksi('AI'),
          _pintu(
            AI.setelan.value.kunci.isEmpty
                ? 'Transkrip, rapikan, dan ringkas dengan kunci API milikmu. '
                      'Belum diisi.'
                : 'Memakai ${AI.setelan.value.tujuan}.',
            'Atur AI',
            Icons.auto_awesome_outlined,
            const AIScreen(),
          ),

          // Pembaruannya datang dari server yang sama, jadi baru berguna
          // sesudah HP tersambung.
          if (_lokasi.tersambung) ...[
            jarakSeksi,
            Seksi('Pembaruan'),
            _pintu(
              'Versi baru diambil dari servermu.',
              'Periksa pembaruan',
              Icons.system_update_outlined,
              PembaruanScreen(state: widget.state),
            ),
          ],

          jarakSeksi,
          Seksi('Kunci aplikasi'),
          _kunci(),


          jarakSeksi,
          Seksi('Layar pembuka'),
          _pembuka(),

          jarakSeksi,
          Seksi('Data'),
          _data(),

          jarakSeksi,
          Seksi('Reset data'),
          _resetData(),

          jarakSeksi,
          Seksi('File lama'),
          _bersihLama(),

        ],
      ),
    ),
  );

  /// Kartu pendek yang membuka halaman setelannya sendiri.
  Widget _pintu(String isi, String label, IconData ikon, Widget layar) => Paper(
    angkat: Angkat.rendah,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(isi, style: kRedup),
        const SizedBox(height: 12),
        Tombol(
          label,
          ikon: ikon,
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => layar),
            );
            await _bacaLokasi();
          },
        ),
      ],
    ),
  );

  Widget _kunci() => Paper(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PIN', style: kBlockNama),
                  const SizedBox(height: 3),
                  Text(
                    s.adaKunci
                        ? 'Menyala. Aplikasi meminta PIN saat dibuka.'
                        : 'Mati. Siapa pun yang memegang HP ini bisa '
                              'membaca catatanmu.',
                    style: kRedup,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Cap(s.adaKunci ? 'aktif' : 'mati', s.adaKunci ? C.hijau : C.samar),
          ],
        ),
        const SizedBox(height: 14),
        if (!s.adaKunci)
          Tombol(
            'Pasang PIN',
            ikon: Icons.lock_outline_rounded,
            utama: true,
            onTap: _pasangPin,
          )
        else
          Row(
            children: [
              Expanded(
                child: Tombol(
                  'Ganti PIN',
                  ikon: Icons.password_rounded,
                  onTap: _gantiPin,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Tombol(
                  'Matikan',
                  ikon: Icons.lock_open_rounded,
                  warna: C.merah,
                  onTap: _cabutPin,
                ),
              ),
            ],
          ),

        if (s.adaKunci) ...[
          const SizedBox(height: 20),
          _sakelar(
            'Buka dengan sidik jari',
            sidikJariAda == false
                ? 'HP ini belum punya sidik jari (atau wajah) yang '
                      'terdaftar. Daftarkan dulu lewat pengaturan Android.'
                : 'Lebih cepat untuk sehari-hari. PIN tetap ada '
                      'sebagai jalan masuk cadangan, supaya sensor yang '
                      'rusak tidak mengunci kamu dari catatanmu sendiri.',
            s.sidikJari,
            sidikJariAda == true
                ? (v) async {
                    // Dibuktikan dulu sebelum dinyalakan. Sakelar yang
                    // menyala tanpa pernah dicoba adalah janji yang baru
                    // ketahuan palsu di saat paling tidak enak: saat
                    // aplikasi sudah terkunci.
                    if (v && !await Kunci.mintaSidikJari()) {
                      if (mounted) {
                        setState(
                          () => pesan =
                              'Sidik jari tidak terbaca. '
                              'Sakelarnya dibiarkan mati.',
                        );
                      }
                      return;
                    }
                    s.sidikJari = v;
                    await _simpan();
                  }
                : null,
          ),
          const SizedBox(height: 18),
          Text('Kunci lagi setelah', style: kBlockNama),
          const SizedBox(height: 4),
          Text('Jeda sejak aplikasi ditinggalkan.', style: kLabel),
          const TautanFaq('kunci-jeda'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (detik, label) in const [
                (0, 'Langsung'),
                (15, '15 detik'),
                (30, '30 detik'),
                (60, '1 menit'),
                (300, '5 menit'),
              ])
                _pilihan(label, s.kunciSetelahDetik == detik, () async {
                  s.kunciSetelahDetik = detik;
                  await _simpan();
                }),
            ],
          ),
        ],

        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: C.oranye.withValues(alpha: C.gelapMode ? 0.13 : 0.07),
            borderRadius: BorderRadius.circular(C.radius * 0.65),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: C.oranye),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Kunci ini pintu, bukan brankas. Ia menahan orang '
                  'yang memegang HP-mu, tapi tidak menyandikan berkasmu.',
                  style: kLabel,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _teksPembuka.dispose();
    _gulir.dispose();
    super.dispose();
  }

  /// Setelan layar pembuka.
  ///
  /// Jeda ini tidak menunggu apa pun: seluruh data aplikasi dibaca dalam
  /// puluhan milidetik. Ia diadakan supaya tips sempat terbaca, dan karena itu
  /// ia BOLEH dimatikan sepenuhnya. Orang yang sudah hafal tipsnya cuma merasa
  /// dihalangi tiap kali membuka aplikasi.
  Widget _pembuka() => Paper(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Lama layar pembuka', style: kIsi)),
            Text(
              s.pembukaMs == 0
                  ? 'dilewati'
                  : '${(s.pembukaMs / 1000).toStringAsFixed(1).replaceAll('.', ',')} detik',
              style: TextStyle(
                fontSize: uk(14.5),
                fontWeight: FontWeight.w600,
                color: C.utama,
              ),
            ),
          ],
        ),
        Slider(
          value: s.pembukaMs.toDouble().clamp(0, 8000),
          max: 8000,
          // Langkah 400 ms, bukan bebas: selisih di bawah itu tak terasa
          // oleh siapa pun, dan penggeser yang bisa berhenti di 3.147 ms
          // cuma membuat orang merasa harus mencari angka yang tepat.
          divisions: 20,
          activeColor: C.utama,
          onChanged: (v) => setState(() => s.pembukaMs = v.round()),
          onChangeEnd: (_) => _simpan(),
        ),
        Text(
          s.pembukaMs == 0
              ? 'Aplikasi langsung terbuka tanpa layar pembuka.'
              : 'Geser ke paling kiri untuk melewatinya sama sekali.',
          style: kLabel,
        ),
        if (s.pembukaMs > 0) ...[
          const SizedBox(height: 14),
          Container(height: 1, color: C.border),
          const SizedBox(height: 8),
          _sakelar(
            'Tampilkan tips',
            'Satu kalimat pendek soal aplikasi ini, berganti tiap kali.',
            s.pembukaTips,
            (v) {
              setState(() => s.pembukaTips = v);
              _simpan();
            },
          ),
          if (s.pembukaTips) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _teksPembuka,
              style: kIsi,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Kalimat sendiri',
                labelStyle: kLabel,
                hintText: 'Kosongkan untuk memakai tips aplikasi',
                hintStyle: kRedup,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(C.radius * 0.6),
                ),
              ),
              onChanged: (v) {
                s.pembukaTeks = v;
                _simpan();
              },
            ),
          ],
        ],
      ],
    ),
  );

  /// Ringkasan isi data: jumlah blok Catatan.
  Widget _data() => Paper(
    key: const ValueKey('setelan-data'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _info('Blok catatan', '${widget.state.catatan.length}'),
        _info('Hari ini', widget.state.tanggal),
      ],
    ),
  );

  // ── Reset ───────────────────────────────────────────────────────────────

  /// Folder datanya yang ikut dipindahkan ke arsip.
  static String _folderReset(JenisReset j) => switch (j) {
    JenisReset.workspace => 'Data/Todo',
    JenisReset.catatan => 'Data/Catatan',
  };

  /// Konfirmasi (ketik RESET), reset, lalu kabar hasilnya di puncak halaman.
  /// Hijau: selesai. Oranye: selesai tetapi foldernya belum terpindah. Merah:
  /// dibatalkan, tidak ada yang berubah.
  Future<void> _jalankanReset(JenisReset j) async {
    if (_sibukReset) return;
    final ya = await konfirmasiReset(context, j);
    if (ya != true || !mounted) return;
    setState(() {
      _sibukReset = true;
      _jenisReset = j;
      _bannerReset = null;
    });
    ({String teks, Color warna}) hasil;
    try {
      final h = await Store.reset(widget.state, j);
      hasil = h.lengkap
          ? (
              teks:
                  'Reset ${j.label} selesai. Datanya ada di '
                  'Data/Arsip-lama/${h.namaFolderArsip}.',
              warna: C.hijau,
            )
          : (
              teks:
                  'Reset ${j.label} selesai, tetapi folder ${_folderReset(j)} '
                  'belum bisa dipindahkan ke arsip dan masih di tempatnya. '
                  'Tidak ada yang dihapus.',
              warna: C.oranye,
            );
    } catch (e) {
      // Titik di ujung dibuang supaya kalimat penutup tidak menyusul dua titik.
      final galat = '$e'.replaceAll(RegExp(r'\.+$'), '');
      hasil = (
        teks: 'Reset ${j.label} dibatalkan: $galat. Tidak ada yang berubah.',
        warna: C.merah,
      );
    }
    if (!mounted) return;
    setState(() {
      _sibukReset = false;
      _jenisReset = null;
      _bannerReset = hasil;
    });
    _keAtas();
  }

  /// Hitung dulu, tanya (ketik RESET), baru hapus PERMANEN sisa file versi
  /// lama. Kabarnya memakai banner yang sama dengan Reset.
  Future<void> _jalankanBersih() async {
    if (_sibukReset || _sibukBersih) return;
    setState(() {
      _sibukBersih = true;
      _bannerReset = null;
    });
    ({String teks, Color warna})? hasil;
    try {
      final ringkas = await Store.hitungFileLama();
      if (!mounted) return;
      if (ringkas.kosong) {
        hasil = (
          teks: 'Tidak ada file lama untuk dibersihkan.',
          warna: C.hijau,
        );
      } else {
        final ya = await konfirmasiBersih(context, ringkas);
        if (ya == true && mounted) {
          final h = await Store.bersihkanFileLama();
          hasil = h.gagal == 0
              ? (
                  teks:
                      'File lama dibersihkan: ${h.file} file '
                      '(${teksUkuran(h.byte)}) dihapus.',
                  warna: C.hijau,
                )
              : (
                  teks:
                      'File lama dibersihkan sebagian: ${h.file} file '
                      'dihapus, ${h.gagal} file belum bisa dihapus.',
                  warna: C.oranye,
                );
        }
      }
    } catch (e) {
      final galat = '$e'.replaceAll(RegExp(r'\.+$'), '');
      hasil = (
        teks: 'Pembersihan dibatalkan: $galat. Tidak ada yang berubah.',
        warna: C.merah,
      );
    }
    if (!mounted) return;
    setState(() {
      _sibukBersih = false;
      if (hasil != null) _bannerReset = hasil;
    });
    if (hasil != null) _keAtas();
  }

  /// Tombolnya di dasar, kabarnya di puncak: kembali ke atas supaya hasilnya
  /// terlihat.
  ///
  /// Melompat, bukan menggulir, dan diulang sampai benar-benar di puncak:
  /// daftar ini dibangun malas dan tinggi bagian di atas layar baru diketahui
  /// saat dibangun. Gulir beranimasi dari dasar berhenti beberapa puluh piksel
  /// sebelum puncak, dan satu lompatan pun bisa bergeser oleh koreksi tata
  /// letak di bingkai berikutnya, sehingga banner tetap di luar layar. Tiap
  /// ulangan menunggu bingkai sesudah lompatan; [sisa] membatasi jumlahnya.
  void _keAtas([int sisa = 4]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_gulir.hasClients || _gulir.offset <= 0) return;
      _gulir.jumpTo(0);
      if (sisa > 0) _keAtas(sisa - 1);
    });
  }

  /// Tiga tombol Reset. Datanya tidak dihapus: dipindah ke Data/Arsip-lama.
  Widget _resetData() => Paper(
    key: const ValueKey('setelan-reset'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Mengembalikan satu jenis data ke keadaan awal. Datanya tidak '
          'dihapus: dipindahkan ke Data/Arsip-lama beserta README. Jenis lain '
          'tidak tersentuh.',
          style: kRedup,
        ),
        const TautanFaq('reset-data'),
        // Sejak 8.0.0 tinggal Catatan: Reset Workspace tak ada lagi.
        for (final j in const [JenisReset.catatan]) ...[
          const SizedBox(height: 16),
          Tombol(
            'Reset ${j.label}',
            key: ValueKey('reset-${j.kode}'),
            ikon: Icons.restart_alt_rounded,
            warna: C.merah,
            sibuk: _sibukReset && _jenisReset == j,
            onTap: _sibukReset || _sibukBersih ? null : () => _jalankanReset(j),
          ),
          const SizedBox(height: 6),
          Text(j.ringkas, style: kLabel),
          if (Server.masuk) ...[
            const SizedBox(height: 6),
            Text(
              'Blok yang masih ada di web akan ditarik lagi ke HP. Keluar dulu '
              'dari web kalau tidak mau.',
              style: kLabel.copyWith(color: C.oranye),
            ),
          ],
        ],
      ],
    ),
  );

  /// Bersihkan file lama. Berbeda dari Reset: dihapus permanen.
  Widget _bersihLama() => Paper(
    key: const ValueKey('setelan-bersih'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Menghapus sisa file versi lama: file harian di '
          'Data/<tahun>/<bulan>/ dan seluruh isi Data/Arsip-lama. Berbeda '
          'dari Reset, ini dihapus permanen dan tidak diarsipkan. Catatan '
          'dan setelan tidak tersentuh.',
          style: kRedup,
        ),
        const TautanFaq('bersihkan-file'),
        const SizedBox(height: 16),
        Tombol(
          'Bersihkan file lama',
          key: const ValueKey('bersih-lama'),
          ikon: Icons.cleaning_services_rounded,
          warna: C.merah,
          sibuk: _sibukBersih,
          onTap: _sibukReset || _sibukBersih ? null : _jalankanBersih,
        ),
      ],
    ),
  );

  // ── potongan bersama ────────────────────────────────────────────────────

  Widget _info(String l, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(l, style: kRedup)),
        const SizedBox(width: 10),
        // Nilainya diberi ruang untuk turun baris, bukan dipatok lebar
        // isinya. Nilai di sini disusun dari data pemakai ("12 aktif · 34
        // pernah dibuat"), dan begitu angkanya dua digit barisnya meluber.
        //
        // Luberan Row tidak menampilkan apa-apa di release build: tak ada
        // garis kuning, tak ada galat. Yang terlihat cuma teks yang
        // terpotong di tepi layar, dan itu terbaca seperti salah tulis.
        Flexible(
          child: Text(
            v,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: uk(14),
              fontWeight: FontWeight.w600,
              color: C.teks,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _sakelar(
    String judul,
    String isi,
    bool nilai,
    ValueChanged<bool>? onUbah, {
    Key? kunciSakelar,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              judul,
              style: TextStyle(
                fontSize: uk(14.5),
                fontWeight: FontWeight.w600,
                color: onUbah == null ? C.samar : C.teks,
              ),
            ),
            const SizedBox(height: 3),
            Text(isi, style: kLabel),
          ],
        ),
      ),
      const SizedBox(width: 10),
      Switch(
        key: kunciSakelar,
        value: nilai,
        activeThumbColor: C.utama,
        onChanged: onUbah,
      ),
    ],
  );

  Widget _pilihan(String label, bool aktif, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: aktif ? C.utama : C.teks.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(C.radius * 0.55),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: uk(13),
              fontWeight: FontWeight.w600,
              color: aktif ? Colors.white : C.redup,
            ),
          ),
        ),
      );
}
