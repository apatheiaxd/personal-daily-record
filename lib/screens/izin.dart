import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kunci.dart';
import '../theme.dart';
import 'faq.dart';

/// Daftar izin yang dibutuhkan aplikasi, beserta keadaannya dan jalan
/// memperbaikinya.
///
/// ## Kenapa layar ini ada
///
/// Rekaman panjang gagal secara SENYAP kalau izinnya kurang: tak ada galat,
/// rekamannya cuma terputus. (Alarm sholat dan pengingat dihapus di 8.0.0.)
/// Yang paling merugikan bahkan bukan izin Android biasa, melainkan penghemat
/// baterai bawaan pabrikan: ia membunuh aplikasi tanpa satu pun tanda.
///
/// Karena kegagalannya senyap, satu-satunya cara adalah menampilkan keadaannya
/// TERUS-MENERUS di satu tempat, bukan menunggu ada yang rusak dulu.
///
/// ## Kenapa tiap baris punya tombolnya sendiri
///
/// Tiap izin tinggal di layar Setelan yang berbeda, dan sebagian terkubur
/// beberapa lapis di dalam menu pabrikan. Menyuruh "buka Setelan lalu cari"
/// berarti menyerahkan pekerjaan yang aplikasi ini bisa lakukan sendiri.
class IzinScreen extends StatefulWidget {
  const IzinScreen({super.key});

  @override
  State<IzinScreen> createState() => _IzinScreenState();
}

class _IzinScreenState extends State<IzinScreen> with WidgetsBindingObserver {
  static const _ch = MethodChannel('workspace/native');

  Map<String, bool> keadaan = const {};
  bool memuat = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _muat();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Diperiksa ulang tiap kali kembali ke aplikasi.
  ///
  /// Semua tombol di layar ini membuka Setelan — artinya jawabannya baru ada
  /// SESUDAH user kembali. Tanpa ini, daftar yang barusan diperbaiki tetap
  /// menampilkan "belum" dan user mengira usahanya gagal.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _muat();
  }

  Future<void> _muat() async {
    try {
      final m = await _ch.invokeMethod<Map<Object?, Object?>>('izinKeadaan');
      if (!mounted) return;
      setState(() {
        keadaan = {
          for (final e in (m ?? {}).entries) e.key.toString(): e.value == true,
        };
        memuat = false;
      });
    } catch (_) {
      // Tak ada sisi native (uji widget). Daftarnya tetap tampil, statusnya
      // saja yang tak diketahui — itu lebih jujur daripada menampilkan semua
      // "belum diberikan" dan membuat orang mengejar setelan yang baik-baik
      // saja.
      if (mounted) setState(() => memuat = false);
    }
  }

  /// Semua tombol di sini memindahkan aplikasi lain ke depan, jadi wajib
  /// dibungkus penjaga yang sama dengan pemilih nada dan sidik jari — kalau
  /// tidak, kembali dari Setelan berarti terkunci ulang plus layar pembuka.
  Future<void> _panggil(String metode) async {
    await Kunci.lewatDialogSistem(() async {
      try {
        await _ch.invokeMethod(metode);
      } catch (_) {}
    });
    await _muat();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(
      backgroundColor: C.bg2,
      surfaceTintColor: Colors.transparent,
      title: Text('Izin', style: kSub),
    ),
    body: LatarLayar(
      sendiri: true,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
        children: [
          Text(
            'Kalau izinnya kurang, rekaman cuma terputus, tanpa pesan '
            'apa pun.',
            style: kRedup,
          ),
          const TautanFaq('izin-senyap'),
          jarakSeksi,

          Seksi('Untuk rekam suara'),
          _Baris(
            ikon: Icons.mic_rounded,
            judul: 'Mikrofon',
            keterangan:
                'Tanpa ini tombol rekam tak bisa dipakai sama '
                'sekali.',
            status: keadaan['mikrofon'],
            memuat: memuat,
            tombol: 'Izinkan',
            onTap: () => _panggil('mintaIzinMikrofon'),
          ),
          _Baris(
            ikon: Icons.battery_saver_rounded,
            judul: 'Bebas dari penghemat baterai',
            keterangan:
                'Paling menentukan untuk rekaman panjang. '
                'Tanpa ini Android boleh membunuh aplikasi di tengah '
                'merekam, dan itu baru ketahuan sesudah semuanya lewat.',
            status: keadaan['baterai'],
            memuat: memuat,
            tombol: 'Bebaskan',
            onTap: () => _panggil('mintaBebasBaterai'),
          ),
          _Baris(
            ikon: Icons.play_circle_outline_rounded,
            judul: 'Autostart / aplikasi latar belakang',
            keterangan:
                'Xiaomi, Oppo, Vivo, Realme, dan Huawei punya '
                'pembunuh aplikasi sendiri di luar Android. Keadaannya '
                'tidak bisa diperiksa dari dalam aplikasi, jadi periksa '
                'sendiri sekali saja.',
            // Sengaja null: TIDAK ADA API untuk membacanya, dan menebak
            // "sudah aman" di sini akan membuat orang berhenti memeriksa
            // hal yang justru paling sering jadi penyebabnya.
            status: null,
            memuat: false,
            tombol: 'Buka',
            onTap: () => _panggil('bukaAutostart'),
            selaluTampil: true,
          ),

          _Baris(
            ikon: Icons.notifications_active_outlined,
            judul: 'Notifikasi',
            keterangan:
                'Menandai mikrofon sedang hidup saat merekam. Tanpa ini '
                'tanda rekaman di bilah notifikasi tidak muncul.',
            status: keadaan['notifikasi'],
            memuat: memuat,
            tombol: 'Izinkan',
            onTap: () => _panggil('mintaIzinNotif'),
          ),

          Text(
            'Izin lokasi diatur di halaman Rekam lokasi.',
            style: kLabel,
          ),

          jarakSeksi,
          Seksi('Kalau masih ada yang aneh'),
          Paper(
            angkat: Angkat.rendah,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Buka halaman detail aplikasi di Setelan. Dari sana '
                  'semua izin bisa diperiksa sekaligus.',
                  style: kRedup,
                ),
                const SizedBox(height: 12),
                Tombol(
                  'Setelan aplikasi',
                  ikon: Icons.open_in_new_rounded,
                  onTap: () => _panggil('bukaSetelanApp'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Satu baris izin: keadaan, alasan, dan satu tombol yang menyelesaikannya.
class _Baris extends StatelessWidget {
  final IconData ikon;
  final String judul;
  final String keterangan;

  /// true = sudah diberikan, false = belum, null = tak bisa diperiksa.
  final bool? status;

  final bool memuat;
  final String tombol;
  final VoidCallback onTap;

  /// Tombolnya tetap tampil walau statusnya sudah hijau.
  final bool selaluTampil;

  const _Baris({
    required this.ikon,
    required this.judul,
    required this.keterangan,
    required this.status,
    required this.memuat,
    required this.tombol,
    required this.onTap,
    this.selaluTampil = false,
  });

  @override
  Widget build(BuildContext context) {
    final beres = status == true;
    final warna = memuat
        ? C.samar
        : beres
        ? C.hijau
        : (status == null ? C.samar : C.merah);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Paper(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        angkat: Angkat.rendah,
        pita: beres ? C.hijau : (status == false ? C.merah : null),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(ikon, size: 20, color: warna),
                const SizedBox(width: 11),
                Expanded(child: Text(judul, style: kBlockNama)),
                const SizedBox(width: 8),
                if (memuat)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: C.samar,
                    ),
                  )
                else
                  Icon(
                    beres
                        ? Icons.check_circle_rounded
                        : (status == null
                              ? Icons.help_outline_rounded
                              : Icons.error_outline_rounded),
                    size: 19,
                    color: warna,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(keterangan, style: kRedup),
            if (!beres || selaluTampil) ...[
              const SizedBox(height: 12),
              Tombol(tombol, ikon: Icons.arrow_forward_rounded, onTap: onTap),
            ],
          ],
        ),
      ),
    );
  }
}
