import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai.dart';
import '../hitung.dart';
import '../models.dart';
import '../berkas.dart';
import '../foto.dart' as kam;
import '../kunci.dart';
import '../rekam.dart';
import '../server.dart';
import '../sinkron.dart';
import '../store.dart';
import '../theme.dart';
import 'izin.dart';
import 'ai.dart';

/// Catatan bebas yang tiap barisnya ikut dihitung.
///
/// HP sudah punya kalkulator, dan menirunya tak ada gunanya. Yang tidak dimiliki
/// HP adalah tempat untuk menulis "belanja 25rb, bensin 30k, parkir 5000" dalam
/// bahasa sendiri lalu langsung tahu jumlahnya — tanpa memindahkan angkanya satu
/// per satu ke aplikasi lain, dan tanpa kehilangan keterangan di sebelah tiap
/// angka. Kalkulator melupakan apa yang dihitung begitu hasilnya keluar; halaman
/// ini mengingatnya.
///
/// Papan angkanya tetap ada (permintaan eksplisit: dua-duanya dalam satu
/// halaman), tapi ia pelayan catatan, bukan sebaliknya.
class CatatanScreen extends StatefulWidget {
  final AppState state;
  final bool tanpaAppBar;

  const CatatanScreen({
    super.key,
    required this.state,
    this.tanpaAppBar = false,
  });

  @override
  State<CatatanScreen> createState() => _CatatanScreenState();
}

class _CatatanScreenState extends State<CatatanScreen>
    with WidgetsBindingObserver {
  /// Blok yang SEDANG direkam, atau null.
  ///
  /// Disimpan di halaman, bukan di tiap kartu: mikrofon cuma satu, jadi
  /// keadaan "sedang merekam" memang milik halaman. Kalau tiap kartu memegang
  /// keadaannya sendiri, dua kartu bisa sama-sama mengira sedang merekam.
  String? blokRekam;

  /// Detak selama merekam — memperbarui angka durasi dan denyut kenyaringan.
  Timer? _detak;
  Duration _lama = Duration.zero;
  double _nyaring = 0;

  /// Rekaman yang sedang diputar, dan posisinya.
  String? mainId;
  int mainPosisi = 0;
  int mainDurasi = 0;
  Timer? _detakMain;

  /// Blok yang koleksi rekamannya sedang terbuka.
  final _terbuka = <String>{};

  /// Blok yang koleksi FOTOnya sedang terbuka. Dipisah dari [_terbuka]: satu
  /// blok bisa punya belasan rekaman dan belasan foto, dan membuka keduanya
  /// sekaligus membuat satu kartu memenuhi beberapa layar.
  final _terbukaFoto = <String>{};

  /// Sedang menunggu kamera/galeri. Penjaga dari dua permintaan menumpuk —
  /// sisi Android menolaknya dengan galat, dan galat itu tak berarti apa-apa
  /// bagi pemakainya.
  bool _ambilJalan = false;

  /// Controller dialog dipegang STATE, bukan dibuat lokal lalu dibuang begitu
  /// showDialog kembali. showDialog menjawab saat Navigator.pop DIPANGGIL —
  /// animasi keluarnya masih berjalan sesudah itu, dan selama itu dialognya
  /// masih membangun TextField yang menunjuk controller ini. Membuangnya di
  /// situ melempar "A TextEditingController was used after being disposed",
  /// dan di release build asserinya dilewati sehingga kegagalannya tak
  /// terlihat sama sekali.
  final _teksNama = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Sinkron.berubah.addListener(_dariWeb);
    // Disambung dulu, baru disapu: blok yang sedang direkam ditemukan
    // [_sambungUlang] dan harus dikecualikan dari sapuan.
    _sambungUlang().whenComplete(_sapuFolderHilang);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Sinkron.berubah.removeListener(_dariWeb);
    _detak?.cancel();
    _detakMain?.cancel();
    _teksNama.dispose();
    super.dispose();
  }

  void _dariWeb() {
    if (mounted) setState(() {});
  }

  /// Berkas web yang sedang diunduh, dan majunya.
  final _unduh = <int, double>{};

  Future<void> _ambilWeb(Catatan c, BerkasWeb b) async {
    if (_unduh.containsKey(b.id)) return;
    setState(() => _unduh[b.id] = 0);
    try {
      await Sinkron.ambil(
        widget.state,
        c,
        b,
        maju: (n) {
          if (mounted) setState(() => _unduh[b.id] = n);
        },
      );
    } on GalatServer catch (e) {
      _kabar(e.pesan);
    } catch (_) {
      _kabar('Berkasnya tidak bisa disimpan. Cek ruang HP.');
    }
    if (mounted) setState(() => _unduh.remove(b.id));
  }

  /// Perekam hidup lebih lama daripada layar ini; layar ini harus mengejarnya.
  ///
  /// Rekaman berjalan di layanan latar depan, dan layanan itu SENGAJA bertahan
  /// saat layar mati, saat aplikasi ditinggalkan, bahkan saat kartunya digeser
  /// dari daftar aplikasi terkini. Yang tidak bertahan adalah [State] ini —
  /// ia dibuang dan dibuat ulang.
  ///
  /// Tanpa penyambungan ulang, yang terjadi persis seperti yang dilaporkan
  /// 27 Agustus 2026: rekamannya jalan terus, notifikasinya ada, tapi layarnya
  /// tampak kosong. Tombol rekam lalu ditekan lagi — wajar, karena dari layar
  /// memang tak ada yang sedang berjalan — dan berkas kedua lahir menimpa yang
  /// pertama. Empat rekaman malam itu saling tumpang tindih.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _sambungUlang().whenComplete(_sapuFolderHilang);
    }
  }

  /// Sapuan blok yang foldernya hilang sedang berjalan. Satu pada satu waktu:
  /// `resumed` bisa datang beberapa kali beruntun.
  bool _sedangSapu = false;

  /// Keluarkan blok yang foldernya sudah dihapus atau dipindah lewat file
  /// manager (lihat [Store.sapuCatatanHilang]), lalu kabarkan.
  ///
  /// Dijalankan tiap halaman ini dibuka dan tiap aplikasi kembali ke depan,
  /// karena foldernya paling sering dihapus justru selagi aplikasi ditinggal.
  Future<void> _sapuFolderHilang() async {
    if (_sedangSapu || !mounted || !Store.penyimpananSehat) return;
    _sedangSapu = true;
    try {
      final tanda = await Store.bacaTandaRekam();
      final n = await Store.sapuCatatanHilang(
        widget.state,
        kecualiId: {?blokRekam, ?tanda?.blokId},
      );
      if (n > 0 && mounted) {
        setState(() {});
        _kabar(teksCatatanDiarsip(n));
      }
    } catch (_) {
      // Sapuan tambahan: gagal apa pun tak boleh mengganggu halamannya.
    } finally {
      _sedangSapu = false;
    }
  }

  Future<void> _sambungUlang() async {
    final jalan = await Rekam.jalan();
    if (!mounted) return;

    // Layanan sudah berhenti padahal layar masih mengira sedang merekam:
    // rekamannya berakhir di luar sepengetahuan layar ini (layanan dimatikan
    // sistem). Yang benar bukan membiarkan tombolnya menyala selamanya.
    if (!jalan) {
      if (blokRekam != null) {
        _detak?.cancel();
        _detak = null;
        setState(() {
          blokRekam = null;
          _nyaring = 0;
        });
      }
      return;
    }

    if (blokRekam != null) return; // sudah tersambung

    final tanda = await Store.bacaTandaRekam();
    if (!mounted || tanda == null) return;

    final blok = widget.state.catatan
        .where((e) => e.id == tanda.blokId)
        .firstOrNull;
    if (blok == null) return;

    final nama = tanda.jalur.split('/').last;
    final titik = nama.lastIndexOf('.');

    _jalurJalan = tanda.jalur;
    _namaJalan = titik > 0 ? nama.substring(0, titik) : nama;

    // Durasi dihitung dari jam mulai yang tercatat di penanda, bukan dimulai
    // ulang dari nol. Angka yang mulai dari nol padahal sudah merekam dua
    // puluh menit adalah kebohongan kecil yang membuat orang ragu apakah yang
    // sebelumnya benar-benar terekam.
    final lewat = tanda.mulaiMs > 0
        ? DateTime.now().millisecondsSinceEpoch - tanda.mulaiMs
        : 0;

    setState(() {
      blokRekam = blok.id;
      _lama = Duration(milliseconds: lewat > 0 ? lewat : 0);
      _nyaring = 0;
    });
    _detak = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      final n = await Rekam.nyaring();
      if (!mounted) return;
      setState(() {
        _lama += const Duration(milliseconds: 250);
        _nyaring = n;
      });
    });
    _kabar('Rekaman di "${blok.tajuk}" masih berjalan.');
  }

  /// Tersemat dulu, lalu yang paling belakangan diubah.
  ///
  /// Bukan urutan yang bisa digeser tangan: blok bertambah terus, dan daftar
  /// yang harus dirapikan sendiri pada akhirnya tak pernah dirapikan.
  List<Catatan> get _urut {
    final l = [...widget.state.catatan];
    l.sort((a, b) {
      if (a.semat != b.semat) return a.semat ? -1 : 1;
      return b.ubahAt.compareTo(a.ubahAt);
    });
    return l;
  }

  Future<void> _simpan({Catatan? tulisTxt}) async {
    await Store.save(widget.state);
    // Berkas teks pendamping ditulis untuk blok yang berubah saja, bukan
    // semuanya: menulis ulang seluruh berkas tiap satu ketukan berarti biaya
    // yang tumbuh sebanding dengan jumlah blok, untuk hasil yang sama.
    if (tulisTxt != null) await Store.tulisCatatanTxt(tulisTxt);
    if (mounted) setState(() {});
  }

  void _kabar(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  // ── blok ────────────────────────────────────────────────────────────────

  /// Blok baru langsung jadi, tanpa dialog dan tanpa pindah layar.
  ///
  /// Permintaan eksplisit: "langsung tertambah blok kosong". Menanyakan nama
  /// lebih dulu berarti satu hambatan sebelum hal yang sebenarnya ingin
  /// dilakukan — merekam — dan namanya toh bisa diganti kapan saja.
  Future<void> _blokBaru() async {
    final nama = await Store.namaBlokBaru(widget.state);
    widget.state.catatan.add(Catatan(judul: nama));
    await _simpan();
  }

  /// Ganti nama blok, DAN pindahkan folder rekamannya.
  ///
  /// Foldernya ikut pindah karena namanya dipakai manusia: seluruh gunanya
  /// satu folder per blok adalah bisa dibuka lewat file manager dan langsung
  /// dikenali. Folder yang tertinggal dengan nama lama membatalkan itu.
  Future<void> _ganti(Catatan c) async {
    final teks = _teksNama..text = c.judul;
    final baru = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Nama blok', style: kSub),
        content: TextField(
          controller: teks,
          autofocus: true,
          style: kIsi,
          cursorColor: C.utama,
          decoration: InputDecoration(
            hintText: 'mis. Kalkulus Lanjut',
            hintStyle: kRedup,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Batal', style: TextStyle(color: C.redup)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, teks.text.trim()),
            child: Text('Simpan', style: TextStyle(color: C.utama)),
          ),
        ],
      ),
    );
    if (baru == null || baru.isEmpty || baru == c.judul) return;

    // SATU folder yang dipindah: rekaman, foto, dan catatan.txt sekaligus.
    final lama = c.tajuk;
    c.judul = baru;
    c.ubahAt = DateTime.now().millisecondsSinceEpoch;
    final kembar = await Store.rapikanNamaBlok(widget.state, c, lama);
    await _simpan(tulisTxt: c);
    if (kembar) _kabar('Nama itu sudah dipakai. Blok ini jadi "${c.tajuk}".');
  }

  Future<void> _hapusBlok(Catatan c) async {
    if (await sedangMerekam(c)) {
      _kabar('Blok ini sedang merekam. Hentikan rekamannya dulu.');
      return;
    }
    if (!mounted) return;
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.paper,
        title: Text('Hapus blok?', style: kSub),
        content: Text(
          teksHapusBlok(c),
          style: kRedup.copyWith(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: TextStyle(color: C.redup)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Hapus', style: TextStyle(color: C.merah)),
          ),
        ],
      ),
    );
    if (ya != true) return;
    await Sinkron.tandaiHapusBlok(c.id);
    final gagal = await Store.hapusBerkasBlok(widget.state, c);
    widget.state.catatan.removeWhere((e) => e.id == c.id);
    await _simpan();
    if (gagal > 0) _kabar('$gagal berkas blok itu belum bisa dihapus.');
  }

  Future<void> _buka(Catatan c) async {
    final lama = c.tajuk;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditorCatatan(state: widget.state, catatan: c),
      ),
    );
    // Blok yang ditinggalkan tanpa isi APA PUN — tanpa judul, tanpa catatan,
    // tanpa rekaman — tidak disimpan. Rekaman ikut dihitung: merekam kuliah
    // dulu lalu menulis catatannya belakangan (atau tak sama sekali) itu
    // wajar, dan blok begitu tak boleh dianggap kosong.
    if (c.kosong && widget.state.catatan.any((e) => e.id == c.id)) {
      // catatan.txt lamanya ikut dibuang, kalau tidak folder sisa tertinggal.
      await Store.hapusBerkasBlok(widget.state, Catatan(id: c.id, judul: lama));
      widget.state.catatan.removeWhere((e) => e.id == c.id);
    }
    // Dihapus dari dalam editor: berkasnya sudah dibuang di sana, dan menulis
    // catatan.txt lagi di sini akan menghidupkan foldernya kembali.
    if (!widget.state.catatan.any((e) => e.id == c.id)) {
      await _simpan();
      return;
    }
    // Judul yang diganti di editor memindahkan folder juga, sama seperti
    // Ganti nama.
    final kembar = await Store.rapikanNamaBlok(widget.state, c, lama);
    await _simpan(tulisTxt: c);
    if (kembar) _kabar('Nama itu sudah dipakai. Blok ini jadi "${c.tajuk}".');
  }

  // ── merekam ─────────────────────────────────────────────────────────────

  Future<void> _rekam(Catatan c) async {
    if (blokRekam == c.id) {
      await _berhenti(c);
      return;
    }
    if (blokRekam != null) {
      final lain = widget.state.catatan
          .where((e) => e.id == blokRekam)
          .firstOrNull;
      _kabar(
        lain == null
            ? 'Selesaikan rekaman yang sedang berjalan dulu.'
            : 'Masih merekam di "${lain.tajuk}". Hentikan dulu di sana.',
      );
      return;
    }

    // Penjaga kedua, dan bukan pengulangan yang sia-sia: [blokRekam] baru
    // terisi sesudah [_sambungUlang] selesai bertanya ke layanan, dan tombol
    // ini bisa ditekan sebelum jawaban itu tiba. Yang ditanya di sini adalah
    // layanannya langsung — satu-satunya pihak yang benar-benar tahu.
    //
    // Mikrofon cuma satu. Menolak di sini lebih jujur daripada diam-diam
    // menghentikan rekaman lama, karena yang sedang berjalan bisa saja kuliah
    // dua puluh menit yang tak terlihat dari layar ini.
    if (await Rekam.jalan()) {
      if (!mounted) return;
      await _sambungUlang();
      if (!mounted) return;
      _kabar('Masih ada rekaman berjalan. Hentikan dulu.');
      return;
    }

    if (!await Rekam.izin()) {
      // false bukan berarti ditolak — dialognya mungkin baru saja muncul dan
      // jawabannya belum ada. Karena itu pesannya mengajak mencoba lagi, bukan
      // menyatakan penolakan.
      _kabar('Izinkan akses mikrofon dulu, lalu tekan Rekam lagi.');
      return;
    }

    // Nama berkasnya cukup cap waktu — nama bloknya sudah jadi nama foldernya.
    // Peringatan SEBELUM merekam, bukan sesudah gagal.
    //
    // Ini pelajaran dari rekaman 30 menit yang hilang: pemberitahuan yang
    // datang sesudahnya tak ada gunanya sama sekali, karena kuliahnya sudah
    // lewat dan tak bisa diulang. Satu-satunya saat yang berguna adalah
    // sekarang — dan tetap boleh dilanjutkan, karena kadang orang memang cuma
    // merekam dua menit dan tak mau diganggu urusan setelan.
    if (!await Rekam.bebasBaterai()) {
      if (!mounted) return;
      final lanjut = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: C.paper,
          title: Text('Rekaman bisa terputus', style: kSub),
          content: Text(
            'Aplikasi ini belum dibebaskan dari penghemat baterai. Android '
            'boleh membunuhnya di tengah merekam, dan untuk rekaman panjang '
            'itu baru ketahuan sesudah semuanya lewat.\n\n'
            'Untuk rekaman pendek biasanya aman.',
            style: kRedup.copyWith(height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Rekam saja', style: TextStyle(color: C.samar)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Beresin dulu',
                style: TextStyle(color: C.utama, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (lanjut != true) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const IzinScreen()),
        );
        return;
      }
    }

    final nama = Rekam.capWaktu(DateTime.now());
    final folder = await Store.folderCatatan(c.tajuk);
    final jalur = '$folder/$nama.m4a';

    try {
      await Rekam.mulai(jalur, nama: c.tajuk);
    } catch (e) {
      _kabar('$e');
      return;
    }

    // Layanan berjalan di luar panggilan ini: kalau perangkat menolak
    // mikrofonnya, kegagalannya terjadi SESUDAH mulai() menjawab sukses.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final galat = await Rekam.galat();
    if (galat != null) {
      _kabar(galat);
      return;
    }

    _jalurJalan = jalur;
    _namaJalan = nama;
    // Penanda ditulis SEBELUM rekamannya berjalan lama. Kalau aplikasi mati
    // mendadak sesudah ini, penanda inilah satu-satunya jalan menemukan
    // berkasnya lagi saat aplikasi dibuka kembali.
    await Store.tandaiRekamJalan(
      blokId: c.id,
      jalur: jalur,
      mulaiMs: DateTime.now().millisecondsSinceEpoch,
    );
    setState(() {
      blokRekam = c.id;
      _lama = Duration.zero;
      _nyaring = 0;
    });
    _detak = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      final n = await Rekam.nyaring();
      if (!mounted) return;
      setState(() {
        _lama += const Duration(milliseconds: 250);
        _nyaring = n;
      });
    });
  }

  Future<void> _berhenti(Catatan c) async {
    _detak?.cancel();
    _detak = null;
    final ms = await Rekam.berhenti();
    await Store.hapusTandaRekam();
    if (!mounted) return;

    setState(() {
      blokRekam = null;
      _nyaring = 0;
    });

    if (ms <= 0) {
      _kabar('Rekamannya terlalu pendek, tak ada yang tersimpan.');
      return;
    }

    // Nama & jalurnya dipakai APA ADANYA dari saat mulai. Menyusunnya ulang di
    // sini menghasilkan jam-menit-detik yang berbeda dari berkas yang
    // benar-benar ditulis — entri yang menunjuk berkas tak ada.
    final jalur = _jalurJalan;
    final nama = _namaJalan;
    if (jalur == null || nama == null) {
      _kabar('Rekamannya tak bisa ditemukan.');
      return;
    }
    c.rekaman.add(Rekaman(nama: nama, berkas: jalur, durasiMs: ms));
    c.ubahAt = DateTime.now().millisecondsSinceEpoch;
    _terbuka.add(c.id);
    _jalurJalan = null;
    _namaJalan = null;
    await _simpan();
  }

  /// Jalur & nama rekaman yang sedang berjalan.
  ///
  /// Disimpan saat MULAI, bukan disusun ulang saat berhenti: nama berkasnya
  /// mengandung jam-menit-detik, dan menyusunnya ulang di akhir rekaman
  /// menghasilkan nama yang berbeda dari berkas yang benar-benar ditulis.
  String? _jalurJalan;
  String? _namaJalan;

  // ── foto ────────────────────────────────────────────────────────────────

  /// Ambil foto lewat kamera, atau salin dari galeri.
  ///
  /// Dibungkus [Kunci.lewatDialogSistem]: keduanya memindahkan aplikasi lain
  /// ke depan, dan tanpa penjaga itu Android melaporkan `paused` — yang akan
  /// mengunci ulang aplikasi dan memasang lagi layar pembuka begitu kembali.
  Future<void> _foto(Catatan c, {required bool kamera}) async {
    if (_ambilJalan) return;
    setState(() => _ambilJalan = true);
    try {
      final folder = await Store.folderCatatan(c.tajuk);
      final baru = <String>[];

      await Kunci.lewatDialogSistem(() async {
        if (kamera) {
          final nama = Rekam.capWaktu(DateTime.now());
          final hasil = await kam.Foto.kamera('$folder/$nama.jpg');
          if (hasil != null) baru.add(hasil);
        } else {
          baru.addAll(await kam.Foto.galeri(folder));
        }
      });

      if (baru.isEmpty) return;
      for (final j in baru) {
        c.foto.add(Foto(nama: _namaDari(j), berkas: j));
      }
      c.ubahAt = DateTime.now().millisecondsSinceEpoch;
      _terbukaFoto.add(c.id);
      await _simpan();
    } catch (e) {
      _kabar('$e');
    } finally {
      if (mounted) setState(() => _ambilJalan = false);
    }
  }

  /// Nama tampil dari jalur berkasnya, tanpa folder dan tanpa ekstensi.
  static String _namaDari(String jalur) {
    final n = jalur.split(RegExp(r'[\\/]')).last;
    final i = n.lastIndexOf('.');
    return i <= 0 ? n : n.substring(0, i);
  }

  Future<void> _hapusFoto(Catatan c, Foto f) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.paper,
        title: Text('Hapus foto?', style: kSub),
        content: Text(
          'Berkasnya ikut terhapus dari penyimpanan${_jugaDiWeb(c, f.id)}.',
          style: kRedup.copyWith(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: TextStyle(color: C.redup)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Hapus', style: TextStyle(color: C.merah)),
          ),
        ],
      ),
    );
    if (ya != true) return;
    await Sinkron.tandaiHapusBerkas(c.id, f.id);
    await Rekam.hapusBerkas(f.berkas);
    c.foto.removeWhere((e) => e.id == f.id);
    c.ubahAt = DateTime.now().millisecondsSinceEpoch;
    await _simpan();
  }

  /// Lihat satu foto besar, dengan cubit untuk memperbesar.
  ///
  /// Papan tulis yang difoto dari kursi belakang hampir selalu perlu
  /// diperbesar — tanpa itu, fotonya tersimpan rapi tapi tak terbaca.
  void _lihatFoto(Catatan c, Foto f) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(child: Image.file(File(f.berkas))),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                  Expanded(
                    child: Text(
                      f.nama,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.white70,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _hapusFoto(c, f);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── memutar ─────────────────────────────────────────────────────────────

  Future<void> _putar(Rekaman r) async {
    if (mainId == r.id) {
      await Rekam.henti();
      _detakMain?.cancel();
      setState(() => mainId = null);
      return;
    }
    try {
      final d = await Rekam.mainkan(r.berkas);
      if (!mounted) return;
      setState(() {
        mainId = r.id;
        mainDurasi = d > 0 ? d : r.durasiMs;
        mainPosisi = 0;
      });
      _detakMain?.cancel();
      _detakMain = Timer.periodic(const Duration(milliseconds: 300), (_) async {
        final (pos, main) = await Rekam.keadaan();
        if (!mounted) return;
        if (!main) {
          _detakMain?.cancel();
          setState(() => mainId = null);
          return;
        }
        setState(() => mainPosisi = pos);
      });
    } catch (e) {
      _kabar('$e');
    }
  }

  Future<void> _hapusRekaman(Catatan c, Rekaman r) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.paper,
        title: Text('Hapus rekaman?', style: kSub),
        content: Text(
          '"${r.nama}" (${r.durasi}) dihapus permanen${_jugaDiWeb(c, r.id)}.',
          style: kRedup.copyWith(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: TextStyle(color: C.redup)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Hapus', style: TextStyle(color: C.merah)),
          ),
        ],
      ),
    );
    if (ya != true) return;
    if (mainId == r.id) {
      await Rekam.henti();
      _detakMain?.cancel();
      mainId = null;
    }
    await Sinkron.tandaiHapusBerkas(c.id, r.id);
    await Rekam.hapusBerkas(r.berkas);
    c.rekaman.removeWhere((e) => e.id == r.id);
    c.ubahAt = DateTime.now().millisecondsSinceEpoch;
    await _simpan();
  }

  // ── tampilan ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final daftar = _urut;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: widget.tanpaAppBar
          ? null
          : AppBar(
              backgroundColor: C.bg2,
              surfaceTintColor: Colors.transparent,
              title: Text('Catatan', style: kSub),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _blokBaru,
        backgroundColor: C.utama,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text('Blok', style: TextStyle(color: Colors.white)),
      ),
      body: LatarLayar(
        sendiri: !widget.tanpaAppBar,
        child: daftar.isEmpty
            ? _kosong()
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 100),
                itemCount: daftar.length,
                itemBuilder: (ctx, i) => _kartu(daftar[i]),
              ),
      ),
    );
  }

  Widget _kosong() => Center(
    child: Padding(
      padding: const EdgeInsets.all(34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.mic_none_rounded, size: 44, color: C.samar),
          const SizedBox(height: 14),
          Text('Belum ada blok', style: kSub, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            'Satu block untuk satu topik. Tiap block punya catatan dan '
            'rekamannya sendiri di folder sendiri, jadi tidak ada yang '
            'tercampur saat diambil keluar.',
            style: kRedup,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );

  Widget _kartu(Catatan c) {
    final merekam = blokRekam == c.id;
    final buka = _terbuka.contains(c.id);
    final bukaFoto = _terbukaFoto.contains(c.id);
    final tautan = Server.masuk ? Sinkron.tautan(c.id) : null;
    final hasil = Hitung.baca(c.isi);
    final cuplikan = c.isi
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && e != c.tajuk)
        .take(2)
        .join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Paper(
        pita: merekam ? C.merah : (c.semat ? C.utama : null),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── kepala ──
            Row(
              children: [
                if (c.semat) ...[
                  Icon(Icons.push_pin_rounded, size: 13, color: C.utama),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: GestureDetector(
                    onTap: () => _ganti(c),
                    behavior: HitTestBehavior.opaque,
                    // Dua baris: nama block ditulis pemakai, dan dua block
                    // yang awalannya sama akan terbaca persis sama kalau
                    // keduanya dipotong di satu baris.
                    child: Text(
                      c.tajuk,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: kBlockNama,
                    ),
                  ),
                ),
                if (hasil.adaHitungan) ...[
                  const SizedBox(width: 8),
                  Cap(Hitung.tampil(hasil.total), C.hijau, padat: true),
                ],
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 20,
                    color: C.samar,
                  ),
                  onPressed: () => _menu(c),
                ),
              ],
            ),

            // ── tombol rekam ──
            const SizedBox(height: 6),
            _TombolRekam(
              merekam: merekam,
              lama: _lama,
              nyaring: _nyaring,
              onTap: () => _rekam(c),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _TombolKecil(
                    label: 'Foto',
                    ikon: Icons.photo_camera_rounded,
                    sibuk: _ambilJalan,
                    onTap: () => _foto(c, kamera: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TombolKecil(
                    label: 'Dari galeri',
                    ikon: Icons.photo_library_outlined,
                    sibuk: _ambilJalan,
                    onTap: () => _foto(c, kamera: false),
                  ),
                ),
              ],
            ),

            // ── catatan ──
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => _buka(c),
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                decoration: BoxDecoration(
                  color: C.paperAlt,
                  borderRadius: BorderRadius.circular(C.radius * 0.6),
                  border: Border.all(color: C.border, width: C.lebarBorder),
                ),
                child: Row(
                  children: [
                    Icon(Icons.edit_note_rounded, size: 18, color: C.samar),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        cuplikan.isEmpty ? 'Tulis catatan…' : cuplikan,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: cuplikan.isEmpty ? kRedup : kIsi,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── koleksi rekaman ──
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => setState(
                () => buka ? _terbuka.remove(c.id) : _terbuka.add(c.id),
              ),
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  Icon(Icons.graphic_eq_rounded, size: 16, color: C.utama),
                  const SizedBox(width: 8),
                  Text(
                    c.rekaman.isEmpty
                        ? 'Belum ada rekaman'
                        : '${c.rekaman.length} rekaman',
                    style: kLabel.copyWith(
                      color: c.rekaman.isEmpty ? C.samar : C.teks,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (c.rekaman.isNotEmpty)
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

            // ── koleksi foto ──
            if (c.foto.isNotEmpty) ...[
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => setState(
                  () => bukaFoto
                      ? _terbukaFoto.remove(c.id)
                      : _terbukaFoto.add(c.id),
                ),
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    Icon(Icons.photo_outlined, size: 16, color: C.biru),
                    const SizedBox(width: 8),
                    Text(
                      '${c.foto.length} foto',
                      style: kLabel.copyWith(
                        color: C.teks,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    AnimatedRotation(
                      turns: bukaFoto ? 0.5 : 0,
                      duration: Gerak.sedang,
                      curve: Gerak.luwes,
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: bukaFoto ? C.biru : C.samar,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            AnimatedSize(
              duration: Gerak.sedang,
              curve: Gerak.luwes,
              alignment: Alignment.topCenter,
              child: bukaFoto && c.foto.isNotEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final f in c.foto.reversed) _petak(c, f),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),

            // ── lampiran ──
            //
            // Selalu tergelar, tak dilipat seperti rekaman dan foto. Jumlahnya
            // sedikit (beberapa berkas per mata kuliah), namanya sudah cukup
            // menjelaskan dirinya, dan yang dicari orang dari lampiran justru
            // "mana berkas yang tadi dikirim dosen" — pertanyaan yang tak
            // terjawab kalau daftarnya harus dibuka dulu.
            if (c.lampiran.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final l in c.lampiran.reversed) _barisLampiran(c, l),
            ],
            if (tautan != null && tautan.web.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final b in tautan.web) _barisWeb(c, b),
            ],
            if (tautan?.hilang ?? false) _hilangDiWeb(c),

            // Bentuk pohon TETAP: AnimatedSize selalu ada, yang berganti cuma
            // anaknya (invarian I2).
            AnimatedSize(
              duration: Gerak.sedang,
              curve: Gerak.luwes,
              alignment: Alignment.topCenter,
              child: buka && c.rekaman.isNotEmpty
                  ? Column(
                      children: [
                        const SizedBox(height: 8),
                        for (final r in c.rekaman.reversed) _baris(c, r),
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  /// Satu petak pratinjau foto.
  ///
  /// `cacheWidth` dipasang supaya Flutter menyusutkan gambarnya SAAT DIBACA,
  /// bukan sesudahnya. Foto kamera berukuran 4000 piksel yang dimuat penuh
  /// memakan puluhan megabyte memori per gambar — belasan foto dalam satu blok
  /// sudah cukup untuk menumbangkan aplikasi di HP kelas menengah.
  Widget _petak(Catatan c, Foto f) => GestureDetector(
    onTap: () => _lihatFoto(c, f),
    onLongPress: () => _hapusFoto(c, f),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(C.radius * 0.5),
      child: Image.file(
        File(f.berkas),
        width: 78,
        height: 78,
        fit: BoxFit.cover,
        cacheWidth: 220,
        // Berkas yang hilang (dihapus dari luar aplikasi) tak boleh
        // menumbangkan seluruh daftar — ia cuma jadi petak bertanda.
        errorBuilder: (ctx, e, s) => Container(
          width: 78,
          height: 78,
          alignment: Alignment.center,
          color: C.teks.withValues(alpha: 0.06),
          child: Icon(Icons.broken_image_outlined, size: 20, color: C.samar),
        ),
      ),
    ),
  );

  /// Satu baris lampiran — dokumen dari luar.
  ///
  /// Ditekan berarti MENYERAHKANNYA ke aplikasi lain, bukan membukanya di
  /// sini. Pembaca PDF yang layak sudah ada di HP mana pun; menirunya seadanya
  /// cuma menghasilkan pembaca yang lebih buruk.
  Widget _barisLampiran(Catatan c, Lampiran l) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: GestureDetector(
      onTap: () async {
        if (!await BerkasMasuk.buka(l.berkas)) {
          _kabar('Tak ada aplikasi yang bisa membuka berkas ini.');
        }
      },
      onLongPress: () => _hapusLampiran(c, l),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
        decoration: BoxDecoration(
          color: C.paperAlt,
          borderRadius: BorderRadius.circular(C.radius * 0.5),
          border: Border.all(color: C.border, width: C.lebarBorder),
        ),
        child: Row(
          children: [
            Icon(_ikonBerkas(l.nama), size: 20, color: C.biru),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: kIsi,
                  ),
                  const SizedBox(height: 1),
                  Text(BerkasMasuk.ukuranTeks(l.ukuran), style: kLabel),
                ],
              ),
            ),
            Icon(Icons.open_in_new_rounded, size: 16, color: C.samar),
          ],
        ),
      ),
    ),
  );

  static IconData _ikonBerkas(String nama) {
    final n = nama.toLowerCase();
    if (n.endsWith('.pdf')) return Icons.picture_as_pdf_rounded;
    if (n.endsWith('.ppt') || n.endsWith('.pptx')) {
      return Icons.slideshow_rounded;
    }
    if (n.endsWith('.xls') || n.endsWith('.xlsx')) {
      return Icons.table_chart_rounded;
    }
    return Icons.description_rounded;
  }

  Future<void> _transkrip(Catatan c, Rekaman r) async {
    final teks = await aiTranskrip(context, r);
    if (teks == null || !widget.state.catatan.any((e) => e.id == c.id)) return;
    final lama = c.tajuk;
    c.isi = c.isi.trim().isEmpty ? teks : '${c.isi.trimRight()}\n\n$teks';
    c.ubahAt = DateTime.now().millisecondsSinceEpoch;
    // Tajuk catatan tanpa judul diambil dari isinya, jadi bisa ikut berubah.
    await Store.rapikanNamaBlok(widget.state, c, lama);
    await _simpan(tulisTxt: c);
    _kabar('Transkripnya ditambahkan ke catatan blok ini.');
  }

  Future<void> _hapusLampiran(Catatan c, Lampiran l) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.paper,
        title: Text('Hapus berkas?', style: kSub),
        content: Text(
          '"${l.nama}" dihapus permanen dari penyimpanan${_jugaDiWeb(c, l.id)}.',
          style: kRedup.copyWith(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: TextStyle(color: C.redup)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Hapus', style: TextStyle(color: C.merah)),
          ),
        ],
      ),
    );
    if (ya != true) return;
    await Sinkron.tandaiHapusBerkas(c.id, l.id);
    await Rekam.hapusBerkas(l.berkas);
    c.lampiran.removeWhere((e) => e.id == l.id);
    c.ubahAt = DateTime.now().millisecondsSinceEpoch;
    await _simpan();
  }

  static String _jugaDiWeb(Catatan c, String idBerkas) {
    final b = Sinkron.tautan(c.id)?.berkas[idBerkas];
    return Server.masuk && b?.server != null && !b!.hilang ? ', juga di web' : '';
  }

  /// Berkas yang ditambahkan lewat web. Diunduh hanya kalau diminta: rekaman
  /// bisa ratusan MB.
  Widget _barisWeb(Catatan c, BerkasWeb b) {
    final maju = _unduh[b.id];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _ambilWeb(c, b),
        child: Row(
          children: [
            Icon(Icons.cloud_outlined, size: 18, color: C.biru),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                b.nama,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: kIsi,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              maju == null ? BerkasMasuk.ukuranTeks(b.ukuran) : '${(maju * 100).round()}%',
              style: kLabel,
            ),
            const SizedBox(width: 6),
            Icon(
              maju == null ? Icons.download_rounded : Icons.hourglass_empty_rounded,
              size: 16,
              color: C.samar,
            ),
          ],
        ),
      ),
    );
  }

  /// Blok yang dihapus di web tidak dihapus di sini tanpa ditanya.
  Widget _hilangDiWeb(Catatan c) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Sudah dihapus di web', style: kLabel.copyWith(color: C.oranye)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _TombolKecil(
                label: 'Hapus di HP',
                ikon: Icons.delete_outline_rounded,
                sibuk: false,
                onTap: () => _hapusBlok(c),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _TombolKecil(
                label: 'Kirim lagi',
                ikon: Icons.cloud_upload_outlined,
                sibuk: false,
                onTap: () async {
                  await Sinkron.kirimLagi(c.id);
                  if (mounted) setState(() {});
                },
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _baris(Catatan c, Rekaman r) {
    final main = mainId == r.id;
    final maju = main && mainDurasi > 0 ? mainPosisi / mainDurasi : 0.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
          color: main ? C.utama.withValues(alpha: 0.08) : Colors.transparent,
          borderRadius: BorderRadius.circular(C.radius * 0.5),
        ),
        child: Column(
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: () => _putar(r),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.utama.withValues(alpha: main ? 1 : 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      main ? Icons.stop_rounded : Icons.play_arrow_rounded,
                      size: 18,
                      color: main ? Colors.white : C.utama,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Bagian tanggal-jamnya saja: nama bloknya sudah tertulis
                      // di kepala kartu, dan mengulanginya di tiap baris cuma
                      // memakan lebar yang dibutuhkan hal lain.
                      Text(
                        _ekor(r.nama, c.tajuk),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: kIsi,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        main ? '${_jam(mainPosisi)} / ${r.durasi}' : r.durasi,
                        style: kLabel,
                      ),
                    ],
                  ),
                ),
                // Hanya muncul kalau pemakai sudah mengisi kunci dan model
                // suaranya sendiri di Settings.
                if (AI.setelan.value.bisaSuara)
                  IconButton(
                    tooltip: 'Transkrip',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.subtitles_outlined,
                      size: 18,
                      color: C.samar,
                    ),
                    onPressed: () => _transkrip(c, r),
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: C.samar,
                  ),
                  onPressed: () => _hapusRekaman(c, r),
                ),
              ],
            ),
            if (main) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: maju.clamp(0.0, 1.0),
                  minHeight: 3,
                  backgroundColor: C.teks.withValues(alpha: 0.08),
                  valueColor: AlwaysStoppedAnimation(C.utama),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Nama rekaman untuk ditampilkan.
  ///
  /// Rekaman yang dibuat sejak 3.6.0 namanya sudah cap waktu saja. Yang lebih
  /// lama masih berawalan nama blok — awalan itu dipotong di sini supaya
  /// keduanya tampil seragam, bukan dengan mengganti nama berkas lama yang
  /// sudah terlanjur ada di disk.
  static String _ekor(String nama, String blok) {
    final awalan = '${Rekam.bersih(blok)} - ';
    return nama.startsWith(awalan) ? nama.substring(awalan.length) : nama;
  }

  static String _jam(int ms) {
    final d = ms ~/ 1000;
    final m = d ~/ 60, dt = d % 60;
    return '$m:${dt.toString().padLeft(2, '0')}';
  }

  Future<void> _menu(Catatan c) async {
    final pilih = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Kaca(
        radius: 20,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              ListTile(
                leading: Icon(
                  Icons.drive_file_rename_outline_rounded,
                  size: 20,
                  color: C.teks,
                ),
                title: Text('Ganti nama', style: kIsi),
                onTap: () => Navigator.pop(ctx, 'nama'),
              ),
              ListTile(
                leading: Icon(
                  c.semat ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                  size: 20,
                  color: C.teks,
                ),
                title: Text(
                  c.semat ? 'Lepas sematan' : 'Sematkan',
                  style: kIsi,
                ),
                onTap: () => Navigator.pop(ctx, 'semat'),
              ),
              ListTile(
                leading: Icon(Icons.edit_note_rounded, size: 20, color: C.teks),
                title: Text('Buka catatan', style: kIsi),
                onTap: () => Navigator.pop(ctx, 'catatan'),
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: C.merah,
                ),
                title: Text('Hapus blok', style: kIsi.copyWith(color: C.merah)),
                onTap: () => Navigator.pop(ctx, 'hapus'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (!mounted || pilih == null) return;
    switch (pilih) {
      case 'nama':
        await _ganti(c);
      case 'semat':
        c.semat = !c.semat;
        await _simpan();
      case 'catatan':
        await _buka(c);
      case 'hapus':
        await _hapusBlok(c);
    }
  }
}

/// Tombol sekunder di kartu blok — lebih ringan daripada tombol rekam.
///
/// Bentuknya sengaja tidak sama dengan [_TombolRekam]. Merekam adalah tindakan
/// yang BERJALAN (punya durasi, bisa lupa dimatikan); memotret selesai
/// seketika. Dua hal dengan sifat berbeda yang tampil identik akan tertukar.
class _TombolKecil extends StatelessWidget {
  final String label;
  final IconData ikon;
  final bool sibuk;
  final VoidCallback onTap;

  const _TombolKecil({
    required this.label,
    required this.ikon,
    required this.sibuk,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: sibuk ? null : onTap,
    behavior: HitTestBehavior.opaque,
    child: Opacity(
      opacity: sibuk ? 0.5 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: C.teks.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(C.radius * 0.55),
          border: Border.all(color: C.border, width: C.lebarBorder),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(ikon, size: 16, color: C.biru),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: uk(13),
                  fontWeight: FontWeight.w600,
                  color: C.teks,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Tombol rekam — satu tombol yang berubah watak, bukan dua tombol.
///
/// Merekam dan berhenti adalah satu urusan yang sama, dan dua tombol
/// bersebelahan berarti selalu ada satu yang salah ditekan. Yang berubah
/// warnanya, ikonnya, dan isinya: saat merekam ia menampilkan durasi berjalan
/// dan denyut kenyaringan — bukti bahwa mikrofonnya benar-benar menangkap
/// sesuatu, yang tak bisa diberikan tombol diam.
class _TombolRekam extends StatelessWidget {
  final bool merekam;
  final Duration lama;
  final double nyaring;
  final VoidCallback onTap;

  const _TombolRekam({
    required this.merekam,
    required this.lama,
    required this.nyaring,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final w = merekam ? C.merah : C.utama;
    final d = lama.inSeconds;
    final jam =
        '${(d ~/ 60).toString().padLeft(2, '0')}:'
        '${(d % 60).toString().padLeft(2, '0')}';

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: Gerak.sedang,
        curve: Gerak.luwes,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: w.withValues(alpha: merekam ? 0.14 : 0.09),
          borderRadius: BorderRadius.circular(C.radius * 0.65),
          border: Border.all(
            color: w.withValues(alpha: merekam ? 0.55 : 0.28),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            // Titik yang membesar mengikuti suara. Diletakkan di dalam kotak
            // berukuran tetap supaya tombolnya TIDAK ikut berdenyut — tombol
            // yang berubah ukuran di bawah jari terasa seperti salah tekan.
            SizedBox(
              width: 22,
              height: 22,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: merekam ? 10 + nyaring * 10 : 12,
                  height: merekam ? 10 + nyaring * 10 : 12,
                  decoration: BoxDecoration(color: w, shape: BoxShape.circle),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                merekam ? 'Merekam… $jam' : 'Rekam suara',
                style: TextStyle(
                  fontSize: uk(14.5),
                  fontWeight: FontWeight.w600,
                  color: w,
                ),
              ),
            ),
            Icon(
              merekam ? Icons.stop_rounded : Icons.mic_rounded,
              size: 19,
              color: w,
            ),
          ],
        ),
      ),
    );
  }
}

// ══ EDITOR ═══════════════════════════════════════════════════════════════════

/// Kalimat konfirmasi hapus, sama di daftar blok dan di dalam catatan.
String teksHapusBlok(Catatan c) {
  final isi = [
    if (c.rekaman.isNotEmpty) '${c.rekaman.length} rekaman',
    if (c.foto.isNotEmpty) '${c.foto.length} foto',
    if (c.lampiran.isNotEmpty) '${c.lampiran.length} dokumen',
  ];
  final t = Sinkron.tautan(c.id);
  final web = Server.masuk && t?.server != null && !t!.hilang
      ? ' Blok ini juga dihapus dari web.'
      : '';
  return isi.isEmpty
      ? '"${c.tajuk}" beserta catatannya dihapus permanen.$web'
      : '"${c.tajuk}" dihapus permanen beserta ${isi.join(', ')}. Berkasnya '
            'ikut terhapus dari HP dan tidak bisa dikembalikan.$web';
}

/// Rekaman sedang ditulis ke folder [c]? Ditanyakan ke layanan perekamnya.
Future<bool> sedangMerekam(Catatan c) async {
  if (!await Rekam.jalan()) return false;
  return (await Store.bacaTandaRekam())?.blokId == c.id;
}

/// Menulis satu catatan, dengan pita hitungan dan papan angka.
class EditorCatatan extends StatefulWidget {
  final AppState state;
  final Catatan catatan;

  const EditorCatatan({super.key, required this.state, required this.catatan});

  @override
  State<EditorCatatan> createState() => _EditorCatatanState();
}

class _EditorCatatanState extends State<EditorCatatan> {
  late final TextEditingController _judul = TextEditingController(
    text: widget.catatan.judul,
  );
  late final TextEditingController _isi = TextEditingController(
    text: widget.catatan.isi,
  );
  final _fokusIsi = FocusNode();

  /// Papan angka sendiri sedang menggantikan papan ketik sistem.
  ///
  /// Keduanya tak boleh hidup bersamaan: dua papan yang berebut ruang bawah
  /// membuat layar melompat-lompat tiap kali fokus berpindah. Saat papan angka
  /// menyala, kolom isinya dijadikan readOnly supaya sistem tak memunculkan
  /// papan ketiknya — kursornya tetap ditampilkan, jadi tetap terlihat hidup.
  bool papanAngka = false;

  HasilHitung hasil = const HasilHitung([], 0);

  @override
  void initState() {
    super.initState();
    Sinkron.dibuka.add(widget.catatan.id);
    hasil = Hitung.baca(_isi.text);
    _isi.addListener(() {
      final baru = Hitung.baca(_isi.text);
      setState(() => hasil = baru);
    });
  }

  @override
  void dispose() {
    // Yang ditulis web selama blok ini terbuka disusul sekarang.
    Sinkron.dibuka.remove(widget.catatan.id);
    Sinkron.minta();
    _judul.dispose();
    _isi.dispose();
    _fokusIsi.dispose();
    super.dispose();
  }

  /// Menyimpan setiap kali layar ditinggalkan, bukan lewat tombol simpan.
  ///
  /// Catatan yang hilang karena lupa menekan simpan adalah pengkhianatan kecil
  /// yang tak termaafkan di aplikasi jurnal.
  Future<void> _simpan() async {
    final c = widget.catatan;
    final berubah = c.judul != _judul.text || c.isi != _isi.text;
    if (!berubah) return;
    c.judul = _judul.text;
    c.isi = _isi.text;
    c.ubahAt = DateTime.now().millisecondsSinceEpoch;
    await Store.save(widget.state);
  }

  // ── papan angka ─────────────────────────────────────────────────────────

  void _sisip(String teks) {
    HapticFeedback.selectionClick();
    final t = _isi.text;
    final sel = _isi.selection;
    final awal = sel.start < 0 ? t.length : sel.start;
    final akhir = sel.end < 0 ? t.length : sel.end;
    _isi.value = TextEditingValue(
      text: t.replaceRange(awal, akhir, teks),
      selection: TextSelection.collapsed(offset: awal + teks.length),
    );
  }

  void _hapusSatu() {
    HapticFeedback.selectionClick();
    final t = _isi.text;
    if (t.isEmpty) return;
    final sel = _isi.selection;
    var awal = sel.start < 0 ? t.length : sel.start;
    final akhir = sel.end < 0 ? t.length : sel.end;
    if (awal == akhir) {
      if (awal == 0) return;
      awal -= 1;
    }
    _isi.value = TextEditingValue(
      text: t.replaceRange(awal, akhir, ''),
      selection: TextSelection.collapsed(offset: awal),
    );
  }

  /// Hasilnya ditambahkan di bawah; tulisan aslinya tidak disentuh.
  Future<void> _ai() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final teks = await aiUntukCatatan(context, _isi.text);
    if (teks == null || !mounted) return;
    _isi.text = '${_isi.text.trimRight()}\n\n$teks';
    await _simpan();
  }

  Future<void> _hapus() async {
    final c = widget.catatan;
    if (await sedangMerekam(c)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Catatan ini sedang merekam. Hentikan rekamannya dulu.',
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    final ya = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.paper,
        title: Text('Hapus catatan?', style: kSub),
        content: Text(
          teksHapusBlok(c),
          style: kRedup,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: TextStyle(color: C.redup)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Hapus', style: TextStyle(color: C.merah)),
          ),
        ],
      ),
    );
    if (ya != true || !mounted) return;
    await Sinkron.tandaiHapusBlok(c.id);
    await Store.hapusBerkasBlok(widget.state, c);
    widget.state.catatan.removeWhere((e) => e.id == c.id);
    await Store.save(widget.state);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: true,
    onPopInvokedWithResult: (_, _) => _simpan(),
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: C.bg2,
        surfaceTintColor: Colors.transparent,
        title: Text('Catatan', style: kSub),
        actions: [
          IconButton(
            tooltip: 'Sematkan',
            icon: Icon(
              widget.catatan.semat
                  ? Icons.push_pin_rounded
                  : Icons.push_pin_outlined,
              size: 20,
              color: widget.catatan.semat ? C.utama : C.redup,
            ),
            onPressed: () =>
                setState(() => widget.catatan.semat = !widget.catatan.semat),
          ),
          IconButton(
            tooltip: 'AI',
            icon: Icon(Icons.auto_awesome_outlined, size: 20, color: C.redup),
            onPressed: _ai,
          ),
          IconButton(
            tooltip: 'Hapus',
            icon: Icon(Icons.delete_outline_rounded, size: 20, color: C.redup),
            onPressed: _hapus,
          ),
        ],
      ),
      body: Latar(
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              _judulKolom(),
              Expanded(child: _isiKolom()),
              if (hasil.adaHitungan) _pita(),
              _bilahBawah(),
              if (papanAngka) _papan(),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _judulKolom() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
    child: TextField(
      controller: _judul,
      style: kJudul,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        hintText: 'Judul',
        hintStyle: kJudul.copyWith(color: C.samar),
        border: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.zero,
      ),
    ),
  );

  Widget _isiKolom() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
    child: TextField(
      controller: _isi,
      focusNode: _fokusIsi,
      readOnly: papanAngka,
      showCursor: true,
      maxLines: null,
      expands: true,
      textAlignVertical: TextAlignVertical.top,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      style: kIsi.copyWith(height: 1.55),
      decoration: InputDecoration(
        hintText:
            'Tulis apa saja.\n\n'
            'belanja 25rb + bensin 30k\n'
            'makan siang 18.500\n'
            '# baris berawalan pagar jadi judul',
        hintStyle: kRedup.copyWith(height: 1.55),
        border: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.zero,
      ),
    ),
  );

  /// Pita hitungan: tiap baris berangka dan nilainya, lalu total.
  ///
  /// Sengaja BUKAN angka yang menempel di ujung tiap baris kolom teks.
  /// Menyelaraskan nilai dengan baris di dalam satu TextField multiline itu
  /// rapuh — ia pecah begitu ada baris yang membungkus, dan pecahnya senyap.
  Widget _pita() {
    final baris = hasil.berangka;
    return Container(
      constraints: const BoxConstraints(maxHeight: 168),
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      decoration: BoxDecoration(
        color: C.paper.withValues(alpha: C.gelapMode ? 0.5 : 0.65),
        borderRadius: BorderRadius.circular(C.radius * 0.7),
        border: Border.all(color: C.border, width: C.lebarBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(13, 10, 13, 6),
              itemCount: baris.length,
              itemBuilder: (ctx, i) {
                final b = baris[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          b.teks.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: uk(12.5),
                            color: b.ikutTotal ? C.redup : C.samar,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        Hitung.tampil(b.nilai!),
                        style: angka(
                          12.5,
                          b.ikutTotal ? C.teks : C.samar,
                          FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(13, 9, 13, 10),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: C.border, width: C.lebarBorder),
              ),
            ),
            child: Row(
              children: [
                Expanded(child: Text('Total', style: kBlockNama)),
                Text(
                  Hitung.tampil(hasil.total),
                  style: angka(16, C.hijau, FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bilahBawah() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
    child: Row(
      children: [
        Expanded(
          child: Tombol(
            papanAngka ? 'Papan huruf' : 'Papan angka',
            ikon: papanAngka
                ? Icons.keyboard_alt_outlined
                : Icons.calculate_outlined,
            onTap: () {
              setState(() => papanAngka = !papanAngka);
              if (papanAngka) {
                // Papan sistem disuruh pergi lebih dulu; kalau tidak,
                // keduanya sempat terbuka bersamaan dan layar melompat.
                FocusManager.instance.primaryFocus?.unfocus();
              } else {
                _fokusIsi.requestFocus();
              }
            },
          ),
        ),
      ],
    ),
  );

  /// Papan angka: seluruh tata bahasa pita hitungan terlihat sebagai tombol.
  ///
  /// Baris pertama sengaja berisi tanda kurung, pagar, dan kurung siku. Itu
  /// bukan tombol yang sering ditekan — ia ada supaya aturannya KETAHUAN tanpa
  /// harus dibaca di halaman bantuan yang tak pernah dibuka siapa pun.
  Widget _papan() {
    const tata = [
      ['(', ')', '#', '[', ']'],
      ['7', '8', '9', ' : ', '⌫'],
      ['4', '5', '6', ' x ', 'rb'],
      ['1', '2', '3', ' - ', 'jt'],
      ['0', '.', ' % ', ' + ', '↵'],
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      decoration: BoxDecoration(
        color: C.paper.withValues(alpha: C.gelapMode ? 0.6 : 0.75),
        border: Border(
          top: BorderSide(color: C.border, width: C.lebarBorder),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final baris in tata)
            Row(children: [for (final k in baris) Expanded(child: _tombol(k))]),
        ],
      ),
    );
  }

  Widget _tombol(String k) {
    final aksi = switch (k) {
      '⌫' => _hapusSatu,
      '↵' => () => _sisip('\n'),
      '#' => () => _sisip('# '),
      _ => () => _sisip(k),
    };
    final tanda = !RegExp(r'^[0-9.]$').hasMatch(k);

    return Padding(
      padding: const EdgeInsets.all(3),
      child: Material(
        color: k == '⌫'
            ? C.merah.withValues(alpha: 0.10)
            : (tanda
                  ? C.utama.withValues(alpha: 0.09)
                  : C.teks.withValues(alpha: 0.05)),
        borderRadius: BorderRadius.circular(C.radius * 0.6),
        child: InkWell(
          borderRadius: BorderRadius.circular(C.radius * 0.6),
          onTap: aksi,
          child: SizedBox(
            height: 42,
            child: Center(
              child: Text(
                k.trim(),
                style: TextStyle(
                  fontSize: uk(k.trim().length > 1 ? 13.5 : 17),
                  fontWeight: FontWeight.w600,
                  color: k == '⌫' ? C.merah : (tanda ? C.utama : C.teks),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
