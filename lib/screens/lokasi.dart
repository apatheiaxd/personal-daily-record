import 'dart:async';

import 'package:flutter/material.dart';

import '../kunci.dart';
import '../lokasi.dart';
import '../theme.dart';
import 'faq.dart';

/// Rekam lokasi: menyambungkan HP, izinnya, jeda, dan selang.
///
/// Jeda dan selang juga bisa diubah dari web; dua-duanya memakai nilai yang
/// sama, dan yang terakhir mengubah yang berlaku.
class LokasiScreen extends StatefulWidget {
  /// Alamat server bawaan. Kosong = pemakai mengisinya sendiri.
  final String alamatBawaan;

  const LokasiScreen({super.key, this.alamatBawaan = kAlamatLokasi});

  @override
  State<LokasiScreen> createState() => _LokasiScreenState();
}

class _LokasiScreenState extends State<LokasiScreen>
    with WidgetsBindingObserver {
  late final _alamat = TextEditingController(text: widget.alamatBawaan);
  final _nomor = TextEditingController();
  final _kode = TextEditingController();

  KeadaanLokasi k = const KeadaanLokasi();
  bool memuat = true;
  bool sibuk = false;
  bool kodeDiminta = false;
  ({String teks, bool galat})? kabar;
  Timer? _detak;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _muat();
    // Titik dan kiriman terjadi di layanan, bukan di layar ini, jadi angkanya
    // hanya bisa diikuti dengan bertanya.
    _detak = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!sibuk && k.tersambung) _muat();
    });
  }

  @override
  void dispose() {
    _detak?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _alamat.dispose();
    _nomor.dispose();
    _kode.dispose();
    super.dispose();
  }

  /// Izin dijawab di layar milik Android, jadi keadaannya baru benar sesudah
  /// kembali ke sini. Perekamnya ikut disegarkan: ia baru bisa mulai sekarang.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _jalankan(Lokasi.segarkan);
  }

  Future<void> _muat() async {
    try {
      final baru = await Lokasi.keadaan();
      if (mounted) {
        setState(() {
          k = baru;
          memuat = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => memuat = false);
    }
  }

  Future<void> _jalankan(
    Future<KeadaanLokasi> Function() f, {
    String? beres,
  }) async {
    if (sibuk) return;
    setState(() {
      sibuk = true;
      if (beres != null) kabar = null;
    });
    try {
      final baru = await f();
      if (!mounted) return;
      setState(() {
        k = baru;
        memuat = false;
        if (beres != null) kabar = (teks: beres, galat: false);
      });
    } catch (e) {
      if (mounted) setState(() => kabar = (teks: '$e', galat: true));
    } finally {
      if (mounted) setState(() => sibuk = false);
    }
  }

  Future<void> _mintaKode() => _jalankan(() async {
    await SambungLokasi(rapikanAlamat(_alamat.text)).mintaKode(_nomor.text);
    kodeDiminta = true;
    return Lokasi.keadaan();
  }, beres: 'Kodenya dikirim lewat WhatsApp.');

  Future<void> _sambungkan() => _jalankan(() async {
    final alamat = rapikanAlamat(_alamat.text);
    final token = await SambungLokasi(
      alamat,
    ).tukar(_nomor.text, _kode.text, k.namaHp);
    final baru = await Lokasi.sambung(alamat, token);
    kodeDiminta = false;
    _kode.clear();
    return baru;
  }, beres: 'HP ini tersambung. Lanjutkan dengan izin di bawah.');

  /// Dialog dan layar izin milik Android membuat aplikasi dilaporkan
  /// ditinggalkan; tanpa penjaga ini kembali dari sana berarti terkunci lagi.
  Future<void> _buka(String metode) async {
    await Kunci.lewatDialogSistem(() => Lokasi.buka(metode));
    await _muat();
  }

  Future<void> _putuskan() async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.paper,
        title: Text('Putuskan HP ini?', style: kSub),
        content: Text(
          'Perekaman berhenti dan ${k.antre} titik yang belum terkirim '
          'dihapus dari HP. Riwayat yang sudah di server tetap ada; hapusnya '
          'lewat Pengaturan di web.',
          style: kRedup.copyWith(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: TextStyle(color: C.redup)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Putuskan', style: TextStyle(color: C.merah)),
          ),
        ],
      ),
    );
    if (ya == true) await _jalankan(Lokasi.putus, beres: 'HP ini sudah diputus.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(
      backgroundColor: C.bg2,
      surfaceTintColor: Colors.transparent,
      title: Text('Rekam lokasi', style: kSub),
    ),
    body: Latar(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
        children: [
          if (kabar != null)
            Pesan(kabar!.teks, warna: kabar!.galat ? C.merah : C.hijau),
          if (!memuat && !k.tersambung) ..._belum(),
          if (k.tersambung) ..._sudah(),
        ],
      ),
    ),
  );

  // ── belum tersambung ────────────────────────────────────────────────────

  List<Widget> _belum() => [
    if (k.dicabut)
      Pesan(
        'HP ini dicabut dari server, jadi perekamannya berhenti. Sambungkan '
        'lagi kalau masih mau dipakai.',
        warna: C.oranye,
      ),
    Paper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Mencatat di mana kamu berada, terus-menerus, juga saat aplikasi '
            'ditutup. Lokasinya dikirim ke servermu. Catatan, rekaman, foto, '
            'dan dokumen tidak ikut terkirim.',
            style: kIsi,
          ),
          const TautanFaq('rekam-lokasi', label: 'Apa saja yang dikirim?'),
        ],
      ),
    ),
    jarakSeksi,
    Seksi('Sambungkan HP'),
    Paper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.alamatBawaan.isEmpty) ...[
            _isian(
              _alamat,
              'Alamat server',
              petunjuk: 'https://',
              jenis: TextInputType.url,
            ),
            const SizedBox(height: 12),
          ],
          _isian(
            _nomor,
            'Nomor WhatsApp',
            petunjuk: '08...',
            jenis: TextInputType.phone,
          ),
          const SizedBox(height: 12),
          Tombol(
            kodeDiminta ? 'Kirim ulang kode' : 'Kirim kode',
            ikon: Icons.sms_outlined,
            utama: !kodeDiminta,
            sibuk: sibuk && !kodeDiminta,
            onTap: sibuk ? null : _mintaKode,
          ),
          if (kodeDiminta) ...[
            const SizedBox(height: 18),
            _isian(
              _kode,
              'Kode 6 angka',
              jenis: TextInputType.number,
            ),
            const SizedBox(height: 12),
            Tombol(
              'Sambungkan',
              ikon: Icons.link_rounded,
              utama: true,
              sibuk: sibuk,
              onTap: sibuk ? null : _sambungkan,
            ),
          ],
        ],
      ),
    ),
  ];

  Widget _isian(
    TextEditingController c,
    String label, {
    String? petunjuk,
    TextInputType? jenis,
  }) => TextField(
    controller: c,
    style: kIsi,
    keyboardType: jenis,
    autocorrect: false,
    decoration: InputDecoration(
      labelText: label,
      labelStyle: kLabel,
      hintText: petunjuk,
      hintStyle: kRedup,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(C.radius * 0.6),
      ),
    ),
  );

  // ── sudah tersambung ────────────────────────────────────────────────────

  List<Widget> _sudah() => [
    Paper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(k.ringkas, style: kBlockNama)),
              const SizedBox(width: 10),
              Cap(
                k.jeda
                    ? 'jeda'
                    : k.jalan
                    ? 'aktif'
                    : 'berhenti',
                k.jeda
                    ? C.oranye
                    : k.jalan
                    ? C.hijau
                    : C.merah,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _info('Titik terakhir', _waktu(k.titikTerakhir)),
          _info('Terkirim terakhir', _waktu(k.kirimTerakhir)),
          _info('Menunggu dikirim', '${k.antre} titik'),
          if (k.kode != 200) ...[
            const SizedBox(height: 4),
            Text(
              k.kode == 0
                  ? 'Server belum bisa dihubungi. Titiknya disimpan di HP dan '
                        'dikirim nanti.'
                  : 'Server sedang bermasalah (kode ${k.kode}). Titiknya '
                        'disimpan di HP dan dikirim nanti.',
              style: kLabel,
            ),
          ],
          const SizedBox(height: 14),
          Tombol(
            k.jeda ? 'Lanjutkan merekam' : 'Jeda',
            key: const ValueKey('lokasi-jeda'),
            ikon: k.jeda ? Icons.play_arrow_rounded : Icons.pause_rounded,
            utama: k.jeda,
            onTap: sibuk
                ? null
                : () => _jalankan(() => Lokasi.setel(jeda: !k.jeda)),
          ),
        ],
      ),
    ),
    jarakSeksi,
    Seksi('Selang rekam'),
    Paper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Seberapa sering dicatat saat kamu bergerak. Makin rapat makin '
            'boros baterai. Saat kamu diam, pencarian lokasinya berhenti.',
            style: kRedup,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in kSelangLokasi)
                ChoiceChip(
                  label: Text('$m menit'),
                  selected: k.selang == m,
                  onSelected: sibuk
                      ? null
                      : (_) => _jalankan(() => Lokasi.setel(selang: m)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            k.tunda
                ? 'Sudah berlaku di HP ini, belum sampai ke server.'
                : 'Sama dengan yang di web. Bisa diubah dari dua-duanya.',
            style: kLabel,
          ),
        ],
      ),
    ),
    jarakSeksi,
    Seksi('Izin'),
    _izin(
      'Lokasi',
      'Pilih lokasi akurat atau tepat, bukan perkiraan.',
      k.izin,
      'lokasiMintaIzin',
    ),
    _izin(
      'Sepanjang waktu',
      'Di layar Android, pilih "Izinkan sepanjang waktu". Tanpa ini '
          'perekaman tidak menyala lagi sesudah HP dinyalakan ulang.',
      k.izinSelalu,
      'lokasiMintaSelalu',
      siap: k.izin,
    ),
    _izin(
      'Bebas dari penghemat baterai',
      'Tanpa ini Android boleh menghentikan perekaman saat HP menganggur.',
      k.baterai,
      'mintaBebasBaterai',
    ),
    _izin(
      'Lokasi HP menyala',
      'Tombol lokasi di pengaturan cepat Android.',
      k.lokasiHidup,
      'lokasiSetelanHp',
    ),
    Text(
      'Kalau tombolnya tidak memunculkan apa-apa, izinnya pernah ditolak. '
      'Berikan lewat Setelan aplikasi. Di Xiaomi, Oppo, Vivo, dan Realme, '
      'nyalakan juga Autostart.',
      style: kLabel,
    ),
    const SizedBox(height: 12),
    Tombol(
      'Setelan aplikasi',
      ikon: Icons.open_in_new_rounded,
      onTap: () => _buka('bukaSetelanApp'),
    ),
    const SizedBox(height: 10),
    Tombol(
      'Autostart',
      ikon: Icons.play_circle_outline_rounded,
      onTap: () => _buka('bukaAutostart'),
    ),
    jarakSeksi,
    Seksi('Sambungan'),
    Tombol(
      'Putuskan HP ini',
      ikon: Icons.link_off_rounded,
      warna: C.merah,
      onTap: sibuk ? null : _putuskan,
    ),
  ];

  Widget _izin(
    String judul,
    String isi,
    bool beres,
    String metode, {
    bool siap = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Paper(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      angkat: Angkat.rendah,
      pita: beres ? C.hijau : C.merah,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(judul, style: kBlockNama)),
              Icon(
                beres ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                size: 19,
                color: beres ? C.hijau : C.merah,
              ),
            ],
          ),
          if (!beres) ...[
            const SizedBox(height: 6),
            Text(isi, style: kRedup),
            const SizedBox(height: 12),
            Tombol(
              'Buka',
              ikon: Icons.arrow_forward_rounded,
              onTap: siap ? () => _buka(metode) : null,
            ),
          ],
        ],
      ),
    ),
  );

  Widget _info(String l, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(l, style: kRedup)),
        const SizedBox(width: 10),
        Flexible(child: Text(v, textAlign: TextAlign.end, style: kIsi)),
      ],
    ),
  );

  static String _waktu(int ms) {
    if (ms <= 0) return 'belum ada';
    final w = DateTime.fromMillisecondsSinceEpoch(ms);
    final kini = DateTime.now();
    String dua(int n) => n.toString().padLeft(2, '0');
    final jam = '${dua(w.hour)}.${dua(w.minute)}';
    return w.year == kini.year && w.month == kini.month && w.day == kini.day
        ? 'hari ini $jam'
        : '${w.day}/${w.month} $jam';
  }
}
