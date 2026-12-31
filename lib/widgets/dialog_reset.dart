import 'package:flutter/material.dart';

import '../arsip_data.dart';
import '../store.dart' show RingkasFileLama;
import '../theme.dart';

/// Kata yang harus diketik persis untuk melanjutkan sebuah Reset.
const kKataReset = 'RESET';

/// Teks per jenis Reset, satu tempat untuk tombol di Settings dan dialognya.
extension TeksReset on JenisReset {
  /// Kalimat di bawah tombol: apa yang dikembalikan ke awal.
  String get ringkas => switch (this) {
    JenisReset.workspace => 'Semua To Do Block beserta task dan Riwayatnya.',
    JenisReset.catatan =>
      'Semua blok Catatan beserta rekaman, foto, dan lampirannya.',
  };

  /// Isi dialog konfirmasi: akibatnya, termasuk apa yang TIDAK disentuh.
  String get akibat => switch (this) {
    JenisReset.workspace =>
      'Semua To Do Block beserta task dan Riwayatnya dikosongkan. '
          'Catatan tidak disentuh.',
    JenisReset.catatan =>
      'Semua blok Catatan beserta rekaman, foto, dan lampirannya '
          'dikosongkan. Berkas rekaman, foto, dan lampiran ikut dipindahkan.',
  };

  /// Kalimat arsip yang sama untuk keduanya, dengan nama folder jenisnya.
  String get tentangArsip =>
      'Datanya dipindahkan ke Data/Arsip-lama/<waktu>-reset-$kode, lengkap '
      'dengan README. Tidak ada yang dihapus.';
}

/// Dialog konfirmasi Reset. true = pemakai mengetik [kKataReset] persis lalu
/// menekan Reset; null atau false = dibatalkan.
Future<bool?> konfirmasiReset(BuildContext context, JenisReset j) => _tanya(
  context,
  judul: 'Reset ${j.label}?',
  akibat: j.akibat,
  penutup: j.tentangArsip,
  tombol: 'Reset',
);

/// Akibat Bersihkan file lama: yang hilang, berapa banyak, dan yang aman.
String akibatBersih(RingkasFileLama r) =>
    'Dihapus PERMANEN: file harian lama di Data/<tahun>/<bulan>/ dan '
    'seluruh isi Data/Arsip-lama, ${r.file} file (${teksUkuran(r.byte)}). '
    'Catatan dan setelan tidak tersentuh.';

/// Kalimat penutup dialog Bersihkan file lama.
const penutupBersih =
    'Berbeda dari Reset, ini tidak diarsipkan dan tidak bisa dibatalkan. '
    'Kalau ada catatan-hilang.json di Arsip-lama, ia ikut hilang.';

/// Konfirmasi Bersihkan file lama: ketik RESET persis, lalu Hapus.
Future<bool?> konfirmasiBersih(BuildContext context, RingkasFileLama r) =>
    _tanya(
      context,
      judul: 'Bersihkan file lama?',
      akibat: akibatBersih(r),
      penutup: penutupBersih,
      tombol: 'Hapus',
    );

Future<bool?> _tanya(
  BuildContext context, {
  required String judul,
  required String akibat,
  required String penutup,
  required String tombol,
}) => showDialog<bool>(
  context: context,
  builder: (_) => _DialogReset(
    judul: judul,
    akibat: akibat,
    penutup: penutup,
    tombol: tombol,
  ),
);

class _DialogReset extends StatefulWidget {
  final String judul;
  final String akibat;
  final String penutup;
  final String tombol;
  const _DialogReset({
    required this.judul,
    required this.akibat,
    required this.penutup,
    required this.tombol,
  });

  @override
  State<_DialogReset> createState() => _DialogResetState();
}

class _DialogResetState extends State<_DialogReset> {
  /// Dimiliki State ini dan dibuang di [dispose]: dialog masih membangun
  /// TextField-nya selama animasi keluar, sesudah showDialog menjawab.
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Kecocokan PERSIS: besar-kecil dan spasi dihitung. Kata yang hampir benar
  /// ("reset", "RESET ") tidak boleh menjalankan sesuatu yang memindahkan
  /// seluruh satu jenis data.
  bool get _cocok => _c.text == kKataReset;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return AlertDialog(
      key: const ValueKey('dialog-reset'),
      backgroundColor: C.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      scrollable: true,
      title: Text(w.judul, style: kSub),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(w.akibat, style: kRedup),
          const SizedBox(height: 10),
          Text(w.penutup, style: kRedup),
          const SizedBox(height: 14),
          Text('Ketik $kKataReset untuk melanjutkan.', style: kBlockNama),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('isian-reset'),
            controller: _c,
            autofocus: true,
            style: kIsi,
            cursorColor: C.merah,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: kKataReset,
              hintStyle: kRedup,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('batal-reset'),
          onPressed: () => Navigator.pop(context, false),
          child: Text('Batal', style: TextStyle(color: C.redup)),
        ),
        TextButton(
          key: const ValueKey('konfirmasi-reset'),
          onPressed: _cocok ? () => Navigator.pop(context, true) : null,
          child: Text(
            w.tombol,
            style: TextStyle(
              color: _cocok ? C.merah : C.samar,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
