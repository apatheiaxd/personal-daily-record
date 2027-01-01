import 'dart:async';

import 'package:flutter/material.dart';

import '../../server.dart';
import '../../theme.dart';
import 'masuk.dart';

/// Bagian yang dipakai bersama oleh semua layar yang datanya dari web.

const kHari = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
const kBulan = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];
const kSamar = ['subuh', 'pagi', 'siang', 'sore', 'malam'];

/// Kuning = disimpulkan AI dan belum dicek pemiliknya.
const kKuning = Color(0xFFD39A00);

/// Nama dari pemiliknya, lalu nama di peta, lalu apa adanya.
String namaTempat(Map<String, dynamic> x) => x.ada('nama')
    ? x.teks('nama')
    : x.ada('namaPeta')
    ? x.teks('namaPeta')
    : 'Tanpa nama';

DateTime bacaTgl(String t) => DateTime.parse('${t}T00:00:00Z');
String tulisTgl(DateTime d) => d.toIso8601String().substring(0, 10);
String geserTgl(String t, int n) => tulisTgl(bacaTgl(t).add(Duration(days: n)));

/// 0 = Minggu, sama dengan server.
int urutHari(String t) => bacaTgl(t).weekday % 7;
String tglPendek(String t) {
  final d = bacaTgl(t);
  return '${kHari[d.weekday % 7]} ${d.day} ${kBulan[d.month - 1]}';
}

String hariLokal(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return tulisTgl(DateTime.utc(d.year, d.month, d.day));
}

String hariIniLokal() => hariLokal(DateTime.now().millisecondsSinceEpoch);
String titik(Object? jam) => jam == null ? '' : '$jam'.replaceFirst(':', '.');
String besarkan(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
String ribuan(int n) => '$n'.replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]}.',
);
String gabung(Iterable<String?> x, [String s = ' · ']) =>
    x.where((e) => e != null && e.isNotEmpty).join(s);

/// Angka kecil di menu: yang menunggu jawaban, dan titik di Chat.
class Lencana {
  static final menunggu = ValueNotifier(0);
  static final tanya = ValueNotifier(false);

  static Future<void> segarkan() async {
    if (!Server.masuk) return;
    try {
      tanya.value = ((await Server.kirim('GET', 'tanya')).angka('n') ?? 0) > 0;
      menunggu.value = (await Server.ambil('hari')).data.angka('menunggu') ?? 0;
    } catch (_) {}
  }
}

void kabarkan(BuildContext c, String t) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));
}

// ── layar yang memuat datanya sendiri ─────────────────────────────────────

/// Satu layar = satu alamat server. Memuat, menampilkan salinan terakhir saat
/// tidak tersambung, dan menyegarkan diri sesudah tiap perubahan.
class Muat extends StatefulWidget {
  final String jalur;
  final List<Widget> Function(BuildContext, Peta, MuatState) isi;

  /// Jeda sampai dimuat lagi sendiri, untuk yang sedang dikerjakan AI.
  final Duration? Function(Peta)? lagi;

  /// Ganti bawaan (daftar bergulir) dengan susunan sendiri.
  final Widget Function(BuildContext, Peta, MuatState)? penuh;
  final Widget Function(MuatState)? tombol;

  const Muat({
    super.key,
    required this.jalur,
    this.isi = _tanpaIsi,
    this.lagi,
    this.penuh,
    this.tombol,
  });

  static List<Widget> _tanpaIsi(BuildContext c, Peta d, MuatState m) => const [];

  @override
  State<Muat> createState() => MuatState();
}

class MuatState extends State<Muat> with WidgetsBindingObserver {
  Peta? data;

  /// Alamat asal [data]; sesaat tertinggal dari [Muat.jalur] saat berpindah.
  String _milik = '';
  DateTime? salinan;
  String? galat;
  bool _depan = true;
  int _urutan = 0;
  Timer? _jam;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Server.keadaan.addListener(_akun);
    _awal();
  }

  @override
  void didUpdateWidget(Muat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jalur != widget.jalur) segar();
  }

  @override
  void dispose() {
    _jam?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    Server.keadaan.removeListener(_akun);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _depan = state == AppLifecycleState.resumed;
    if (_depan) segar();
  }

  bool _masuk = Server.masuk;
  void _akun() {
    if (_masuk == Server.masuk) return;
    _masuk = Server.masuk;
    if (_masuk) {
      segar();
    } else if (mounted) {
      setState(() {});
    }
  }

  /// Salinan terakhir ditampilkan dulu supaya layarnya tidak kosong menunggu
  /// jaringan.
  Future<void> _awal() async {
    final s = await Server.bacaSalinan(widget.jalur);
    if (mounted && data == null && s != null) {
      setState(() {
        data = s.data;
        _milik = widget.jalur;
      });
    }
    await segar();
  }

  Future<void> segar() async {
    if (!mounted || !Server.masuk) return;
    _jam?.cancel();
    final ini = ++_urutan, jalur = widget.jalur;
    try {
      final b = await Server.ambil(jalur);
      if (!mounted || ini != _urutan) return;
      setState(() {
        data = b.data;
        _milik = jalur;
        salinan = b.salinan;
        galat = null;
      });
    } on GalatServer catch (e) {
      if (!mounted || ini != _urutan) return;
      // Yang sudah tampil dibiarkan: tanpa itu, membuka hari yang belum pernah
      // dimuat saat tidak ada jaringan membuang jalan kembalinya.
      setState(() => galat = e.pesan);
    }
    final d = data;
    final jeda = d == null ? null : widget.lagi?.call(d);
    if (jeda != null) {
      _jam = Timer(jeda, () {
        if (_depan && (ModalRoute.of(context)?.isCurrent ?? true)) {
          segar();
        } else {
          _jam = Timer(jeda, segar);
        }
      });
    }
  }

  /// Satu penulisan, lalu segarkan. [ubah] menyesuaikan yang tampil lebih dulu,
  /// supaya centang terasa seketika dan tetap benar saat tidak ada jaringan.
  Future<bool> tulis(
    String metode,
    String jalur, {
    Object? badan,
    void Function(Peta)? ubah,
    String? pesan,
  }) async {
    final d = data, asal = _milik;
    if (ubah != null && d != null && mounted) setState(() => ubah(d));
    try {
      final j = await Server.tulis(metode, jalur, metode == 'POST' ? badan ?? const {} : badan);
      if (j == null) {
        if (d != null) await Server.simpanSalinan(asal, d);
        if (mounted) {
          setState(() => salinan ??= DateTime.now());
          kabarkan(context, 'Disimpan di HP. Dikirim saat tersambung.');
        }
        return true;
      }
      if (pesan != null && mounted) kabarkan(context, pesan);
      await segar();
      return true;
    } on GalatServer catch (e) {
      if (mounted) kabarkan(context, e.pesan);
      await segar();
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final Widget badan;
    if (!Server.masuk) {
      badan = ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 40),
        children: const [KartuMasuk()],
      );
    } else if (d == null) {
      badan = galat == null
          ? Center(child: CircularProgressIndicator(strokeWidth: 2.4, color: C.utama))
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 40),
              children: [
                Paper(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(galat!, style: kIsi),
                      const SizedBox(height: 12),
                      Tombol('Coba lagi', ikon: Icons.refresh_rounded, onTap: segar),
                    ],
                  ),
                ),
              ],
            );
    } else if (widget.penuh != null) {
      badan = Column(
        children: [
          if (_kabar case final k?)
            Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 0), child: k),
          Expanded(child: widget.penuh!(context, d, this)),
        ],
      );
    } else {
      badan = RefreshIndicator(
        color: C.utama,
        backgroundColor: C.paper,
        onRefresh: segar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(18, 12, 18, widget.tombol == null ? 40 : 100),
          children: [
            ?_kabar,
            ...widget.isi(context, d, this),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: d == null || !Server.masuk ? null : widget.tombol?.call(this),
      body: badan,
    );
  }

  Widget? get _kabar => galat != null
      ? Pesan(galat!, warna: C.merah)
      : salinan != null
      ? _tertinggal()
      : null;

  Widget _tertinggal() {
    final s = salinan!, n = Server.jumlahAntre;
    return Pesan(
      'Tidak tersambung. Ini salinan ${tglPendek(hariLokal(s.millisecondsSinceEpoch))} '
      '${s.hour.toString().padLeft(2, '0')}.${s.minute.toString().padLeft(2, '0')}'
      '${n > 0 ? ', $n perubahan menunggu dikirim' : ''}.',
      warna: C.oranye,
    );
  }
}

/// Bungkus untuk layar yang dibuka di atas layar lain.
class HalamanWeb extends StatelessWidget {
  final String judul;
  final Widget child;
  const HalamanWeb(this.judul, {super.key, required this.child});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(
      backgroundColor: C.bg2,
      surfaceTintColor: Colors.transparent,
      title: Text(judul, style: kSub),
    ),
    body: Latar(child: SafeArea(top: false, child: child)),
  );

  static Future<void> buka(BuildContext c, String judul, Widget child) => Navigator.push(
    c,
    MaterialPageRoute<void>(builder: (_) => HalamanWeb(judul, child: child)),
  );
}

// ── potongan tampilan ─────────────────────────────────────────────────────

/// Kepala bagian lalu satu kartu berisi baris-baris.
class Kotak extends StatelessWidget {
  final String judul;
  final Object? jumlah;
  final Widget? aksi;
  final List<Widget> isi;
  const Kotak(this.judul, this.isi, {super.key, this.jumlah, this.aksi});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Kepala(jumlah == null ? judul : '$judul  $jumlah', aksi),
        Paper(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, w) in isi.indexed) ...[
                if (i > 0) Divider(height: 1, color: C.border),
                Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: w),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Kepala bagian seperti [Seksi], tapi judulnya boleh turun baris: di sini ia
/// berbagi tempat dengan jumlah dan tombol, dan hurufnya bisa diperbesar.
class _Kepala extends StatelessWidget {
  final String label;
  final Widget? aksi;
  const _Kepala(this.label, this.aksi);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 13, top: 2),
    child: Row(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (_, k) => Row(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: k.maxWidth),
                  child: Text(label.toUpperCase(), style: kSeksi),
                ),
                Expanded(
                  child: Container(
                    height: 1,
                    margin: const EdgeInsets.only(left: 11),
                    color: C.border,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (aksi != null) ...[const SizedBox(width: 11), aksi!],
      ],
    ),
  );
}

class Kosong extends StatelessWidget {
  final String teks;
  const Kosong(this.teks, {super.key});
  @override
  Widget build(BuildContext context) => Text(teks, style: kRedup);
}

/// Satu baris: sesuatu di kiri, judul dan keterangan, sesuatu di kanan.
class Baris extends StatelessWidget {
  final String judul;
  final String? ket;
  final Widget? ketWidget, kiri, kanan;
  final List<Widget> bawah;
  final VoidCallback? onTap;
  final bool coret;

  const Baris(
    this.judul, {
    super.key,
    this.ket,
    this.ketWidget,
    this.kiri,
    this.kanan,
    this.bawah = const [],
    this.onTap,
    this.coret = false,
  });

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (kiri != null) ...[kiri!, const SizedBox(width: 12)],
      Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                judul,
                style: coret
                    ? kIsi.copyWith(color: C.samar, decoration: TextDecoration.lineThrough)
                    : kIsi,
              ),
              if (ket != null && ket!.isNotEmpty) Text(ket!, style: kRedup),
              ?ketWidget,
              ...bawah,
            ],
          ),
        ),
      ),
      if (kanan != null) ...[
        const SizedBox(width: 10),
        // Dengan huruf besar tombolnya turun baris, bukan mendorong judul keluar.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .42),
          child: kanan!,
        ),
      ],
    ],
  );
}

class Jam extends StatelessWidget {
  final String teks;
  const Jam(this.teks, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: uk(58),
    child: Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        teks,
        style: kRedup.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    ),
  );
}

class Centang extends StatelessWidget {
  final bool ya;
  final String nama;
  final VoidCallback? onTap;
  const Centang(this.ya, this.nama, this.onTap, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    checked: ya,
    label: nama,
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: Gerak.sedang,
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: ya ? C.hijau : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: ya ? C.hijau : C.samar, width: 1.6),
        ),
        child: ya ? const Icon(Icons.check_rounded, size: 17, color: Colors.white) : null,
      ),
    ),
  );
}

/// Tombol pendek di dalam baris atau kepala bagian.
class TombolTeks extends StatelessWidget {
  final String teks;
  final VoidCallback? onTap;
  final Color? warna;
  final bool isi;
  const TombolTeks(this.teks, this.onTap, {super.key, this.warna, this.isi = false});

  @override
  Widget build(BuildContext context) {
    final w = onTap == null ? C.samar : warna ?? C.utama;
    return Material(
      color: isi ? w : w.withValues(alpha: C.gelapMode ? 0.16 : 0.09),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            teks,
            style: TextStyle(
              fontSize: uk(13),
              fontWeight: FontWeight.w600,
              color: isi ? Colors.white : w,
            ),
          ),
        ),
      ),
    );
  }
}

class IkonKecil extends StatelessWidget {
  final IconData ikon;
  final String nama;
  final VoidCallback? onTap;
  const IkonKecil(this.ikon, this.nama, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: nama,
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
    icon: Icon(ikon, size: 19, color: onTap == null ? C.border : C.redup),
    onPressed: onTap,
  );
}

/// Pilihan berjajar, satu yang menyala.
class PilihSatu<T> extends StatelessWidget {
  final List<(T, String)> pilihan;
  final T kini;
  final ValueChanged<T> onPilih;
  const PilihSatu(this.pilihan, this.kini, this.onPilih, {super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (v, t) in pilihan)
        Semantics(
          selected: v == kini,
          child: TombolTeks(t, () => onPilih(v), isi: v == kini, warna: v == kini ? null : C.redup),
        ),
    ],
  );
}

/// Pindah hari: sebelumnya, tanggalnya, berikutnya.
class PilihTgl extends StatelessWidget {
  final String tgl;
  final String? maks;
  final ValueChanged<String> ke;
  const PilihTgl(this.tgl, this.ke, {super.key, this.maks});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IkonKecil(Icons.chevron_left_rounded, 'Hari sebelumnya', () => ke(geserTgl(tgl, -1))),
      Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            final d = await pilihTanggal(context, tgl, maks: maks);
            if (d != null) ke(d);
          },
          child: Text(
            // Riwayatnya bisa bertahun-tahun ke belakang.
            tgl.substring(0, 4) == hariIniLokal().substring(0, 4)
                ? tglPendek(tgl)
                : '${tglPendek(tgl)} ${tgl.substring(0, 4)}',
            textAlign: TextAlign.center,
            style: kBlockNama,
          ),
        ),
      ),
      IkonKecil(
        Icons.chevron_right_rounded,
        'Hari berikutnya',
        maks != null && tgl.compareTo(maks!) >= 0 ? null : () => ke(geserTgl(tgl, 1)),
      ),
    ],
  );
}

Future<String?> pilihTanggal(BuildContext c, String? tgl, {String? maks}) async {
  final awal = DateTime.tryParse(tgl ?? '') ?? DateTime.now();
  final akhir = maks == null ? DateTime(2100) : DateTime.parse(maks);
  final d = await showDatePicker(
    context: c,
    initialDate: awal.isAfter(akhir) ? akhir : awal,
    firstDate: DateTime(2000),
    lastDate: akhir,
  );
  return d == null ? null : tulisTgl(DateTime.utc(d.year, d.month, d.day));
}

// ── isian ─────────────────────────────────────────────────────────────────

InputDecoration hiasIsian(String label, {String? contoh}) => InputDecoration(
  labelText: label.isEmpty ? null : label,
  labelStyle: kRedup,
  hintText: contoh,
  hintStyle: kRedup.copyWith(color: C.samar),
  counterText: '',
  isDense: true,
  alignLabelWithHint: true,
  contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(C.radius * 0.6)),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(C.radius * 0.6),
    borderSide: BorderSide(color: C.border),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(C.radius * 0.6),
    borderSide: BorderSide(color: C.utama, width: 1.4),
  ),
);

/// Kolom yang menyimpan sendiri saat ditinggalkan.
class IsianDiam extends StatefulWidget {
  final String label, nilai;
  final int maks;
  final int? baris;
  final ValueChanged<String> simpan;
  const IsianDiam(
    this.label,
    this.nilai,
    this.simpan, {
    super.key,
    this.maks = 4000,
    this.baris,
  });

  @override
  State<IsianDiam> createState() => _IsianDiamState();
}

class _IsianDiamState extends State<IsianDiam> {
  late final _t = TextEditingController(text: widget.nilai);
  final _f = FocusNode();
  String _terakhir = '';

  @override
  void initState() {
    super.initState();
    // Dicatat sekarang, bukan saat pertama kali dibaca: nilai yang tertunda
    // akan ikut penyegaran, dan isi lama di kolom terkirim menimpa yang baru.
    _terakhir = _t.text;
    _f.addListener(() {
      if (!_f.hasFocus) _kirim();
    });
  }

  @override
  void didUpdateWidget(IsianDiam lama) {
    super.didUpdateWidget(lama);
    // Yang sedang diketik tidak pernah ditimpa penyegaran.
    if (!_f.hasFocus && lama.nilai != widget.nilai && _t.text == _terakhir) {
      _t.text = _terakhir = widget.nilai;
    }
  }

  void _kirim() {
    if (_t.text == _terakhir) return;
    _terakhir = _t.text;
    widget.simpan(_t.text);
  }

  @override
  void dispose() {
    // Halamannya sedang dibongkar; penyimpanannya menunggu sampai selesai.
    if (_t.text != _terakhir) {
      final simpan = widget.simpan, isi = _t.text;
      scheduleMicrotask(() => simpan(isi));
    }
    _t.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _t,
    focusNode: _f,
    maxLength: widget.maks,
    minLines: 1,
    maxLines: widget.baris,
    style: kIsi,
    cursorColor: C.utama,
    decoration: hiasIsian(widget.label),
  );
}

/// Dialog isian. Kolomnya hidup selama dialognya hidup, dan galat dari server
/// tampil di dalamnya supaya yang sudah diketik tidak hilang.
class DialogIsian extends StatefulWidget {
  final String judul, tombol;
  final bool bahaya;
  final List<Widget> Function(DialogIsianState) isi;
  final Future<void> Function(DialogIsianState) simpan;
  final VoidCallback? hapus;
  final (String, VoidCallback)? lain;

  const DialogIsian({
    super.key,
    required this.judul,
    required this.isi,
    required this.simpan,
    this.tombol = 'Simpan',
    this.bahaya = false,
    this.hapus,
    this.lain,
  });

  @override
  State<DialogIsian> createState() => DialogIsianState();
}

class DialogIsianState extends State<DialogIsian> {
  final _kolom = <String, TextEditingController>{};
  final v = <String, Object?>{};
  bool _sibuk = false;
  String? _galat;

  String nilai(String k) => _kolom[k]?.text.trim() ?? '';
  TextEditingController kolom(String k, [String? awal]) =>
      _kolom.putIfAbsent(k, () => TextEditingController(text: awal ?? ''));
  void ubah(VoidCallback f) => setState(f);
  void tutup() => Navigator.pop(context);

  @override
  void dispose() {
    for (final k in _kolom.values) {
      k.dispose();
    }
    super.dispose();
  }

  Widget teks(
    String k,
    String label, {
    Object? awal,
    int maks = 120,
    int baris = 1,
    String? contoh,
    TextInputType? jenis,
    bool mati = false,
    ValueChanged<String>? onUbah,
  }) => TextField(
    controller: kolom(k, awal?.toString()),
    enabled: !mati,
    maxLength: maks,
    minLines: baris > 1 ? 3 : 1,
    maxLines: baris,
    keyboardType: jenis ?? (baris > 1 ? TextInputType.multiline : null),
    style: mati ? kIsi.copyWith(color: C.samar) : kIsi,
    cursorColor: C.utama,
    onChanged: onUbah,
    decoration: hiasIsian(label, contoh: contoh),
  );

  Widget _ketuk(String label, String isi, VoidCallback? onTap, VoidCallback? kosongkan) =>
      GestureDetector(
        onTap: onTap,
        child: InputDecorator(
          isEmpty: isi.isEmpty,
          decoration: hiasIsian(label).copyWith(
            suffixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 30),
            suffixIcon: isi.isEmpty || kosongkan == null || onTap == null
                ? null
                : IconButton(
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.close_rounded, size: 16, color: C.samar),
                    onPressed: kosongkan,
                  ),
          ),
          child: Text(
            isi,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: onTap == null ? kIsi.copyWith(color: C.samar) : kIsi,
          ),
        ),
      );

  Widget tanggal(
    String k,
    String label, {
    Object? awal,
    bool wajib = false,
    bool mati = false,
    String? maks,
    VoidCallback? onUbah,
  }) {
    v.putIfAbsent(k, () => awal);
    final t = v[k] as String?;
    return _ketuk(
      label,
      t == null || t.isEmpty ? '' : tglPendek(t),
      mati
          ? null
          : () async {
              final d = await pilihTanggal(context, t, maks: maks);
              if (d != null && mounted) setState(() => v[k] = d);
              onUbah?.call();
            },
      wajib ? null : () => setState(() => v[k] = null),
    );
  }

  Widget jam(String k, String label, {Object? awal, bool mati = false, VoidCallback? onUbah}) {
    v.putIfAbsent(k, () => awal);
    final j = v[k] as String?;
    return _ketuk(
      label,
      titik(j),
      mati
          ? null
          : () async {
              final a = j == null || j.isEmpty
                  ? TimeOfDay.now()
                  : TimeOfDay(
                      hour: int.parse(j.substring(0, 2)) % 24,
                      minute: int.parse(j.substring(3, 5)),
                    );
              final d = await showTimePicker(
                context: context,
                initialTime: a,
                builder: (c, w) => MediaQuery(
                  data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
                  child: w!,
                ),
              );
              if (d != null && mounted) {
                setState(
                  () => v[k] =
                      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
                );
              }
              onUbah?.call();
            },
      () => setState(() => v[k] = null),
    );
  }

  Widget dua(Widget a, Widget b) => Row(
    children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)],
  );

  /// Hari dalam sepekan, disimpan sebagai angka ("135"); 0 = Minggu.
  Widget hari(String k, String label, {String awal = '', bool mati = false}) {
    v.putIfAbsent(k, () => awal);
    final s = (v[k] as String).split('').toSet()..remove('');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: kRedup),
        const SizedBox(height: 6),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final x in const [1, 2, 3, 4, 5, 6, 0])
              TombolTeks(
                kHari[x].substring(0, 3),
                mati
                    ? null
                    : () => setState(() {
                        s.contains('$x') ? s.remove('$x') : s.add('$x');
                        v[k] = (s.toList()..sort()).join();
                      }),
                isi: s.contains('$x') && !mati,
                warna: s.contains('$x') ? null : C.redup,
              ),
          ],
        ),
      ],
    );
  }

  Widget pilihan<T>(String k, String label, List<(T?, String)> daftar, {T? awal}) {
    v.putIfAbsent(k, () => awal);
    return DropdownButtonFormField<T?>(
      initialValue: v[k] as T?,
      isExpanded: true,
      style: kIsi,
      dropdownColor: C.paper,
      decoration: hiasIsian(label),
      items: [
        for (final (n, t) in daftar) DropdownMenuItem(value: n, child: Text(t, style: kIsi)),
      ],
      onChanged: (n) => setState(() => v[k] = n),
    );
  }

  Widget saklar(String k, String label, {bool awal = false}) {
    v.putIfAbsent(k, () => awal);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => v[k] = v[k] != true),
      child: Row(
        children: [
          Centang(v[k] == true, label, () => setState(() => v[k] = v[k] != true)),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: kIsi)),
        ],
      ),
    );
  }

  Future<void> _simpan() async {
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      await widget.simpan(this);
      if (mounted) Navigator.pop(context, true);
    } on GalatServer catch (e) {
      if (mounted) setState(() => _galat = e.pesan);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isi = widget.isi(this);
    Widget t(String s, VoidCallback f, [Color? w]) => TextButton(
      onPressed: _sibuk ? null : f,
      child: Text(s, style: TextStyle(color: w ?? C.redup)),
    );
    return AlertDialog(
      backgroundColor: C.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: Text(widget.judul, style: kSub),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 4),
              for (final (i, w) in isi.indexed) ...[if (i > 0) const SizedBox(height: 12), w],
              if (_galat != null) ...[
                const SizedBox(height: 12),
                Text(_galat!, style: kRedup.copyWith(color: C.merah)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (widget.hapus != null)
          t('Hapus', () {
            Navigator.pop(context);
            widget.hapus!();
          }, C.merah),
        if (widget.lain != null)
          t(widget.lain!.$1, () {
            Navigator.pop(context);
            widget.lain!.$2();
          })
        else
          t('Batal', tutup),
        t(_sibuk ? 'Sebentar…' : widget.tombol, _simpan, widget.bahaya ? C.merah : C.utama),
      ],
    );
  }
}

extension FormMuat on MuatState {
  /// Buka dialog isian; layarnya disegarkan sesudah tersimpan.
  Future<bool> form(DialogIsian d) async {
    final ya = await showDialog<bool>(context: context, builder: (_) => d) ?? false;
    if (ya) await segar();
    return ya;
  }

  /// Tulis dari dalam dialog; galatnya dilempar supaya tampil di dialognya.
  Future<Peta?> kirimForm(String metode, String jalur, [Object? badan]) async {
    final j = await Server.tulis(metode, jalur, badan);
    if (j == null && mounted) kabarkan(context, 'Disimpan di HP. Dikirim saat tersambung.');
    return j;
  }

  Future<bool> pastikan(
    String judul,
    String teks,
    String metode,
    String jalur, {
    String kata = 'Hapus',
    Object? badan,
  }) => form(
    DialogIsian(
      judul: judul,
      tombol: kata,
      bahaya: true,
      isi: (_) => [Text(teks, style: kIsi)],
      simpan: (_) => kirimForm(metode, jalur, badan),
    ),
  );
}
