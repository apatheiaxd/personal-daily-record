import 'package:flutter/material.dart';

import '../../lokasi.dart' show GalatLokasi, rapikanAlamat;
import '../../server.dart';
import '../../sinkron.dart';
import '../../theme.dart';
import 'umum.dart';

/// Masuk ke web dengan kode WhatsApp. Sekali per HP: sesinya disimpan
/// terenkripsi dan berlaku selama masih dipakai.
class KartuMasuk extends StatefulWidget {
  final String alamatBawaan;
  final VoidCallback? sesudah;
  const KartuMasuk({super.key, this.alamatBawaan = kAlamatServer, this.sesudah});

  @override
  State<KartuMasuk> createState() => _KartuMasukState();
}

class _KartuMasukState extends State<KartuMasuk> {
  late final _alamat = TextEditingController(
    text: Server.alamat.isEmpty ? widget.alamatBawaan : Server.alamat,
  );
  final _nomor = TextEditingController(), _kode = TextEditingController();
  bool _sibuk = false, _diminta = false;
  ({String teks, bool galat})? _kabar;

  @override
  void dispose() {
    _alamat.dispose();
    _nomor.dispose();
    _kode.dispose();
    super.dispose();
  }

  Future<void> _coba(Future<void> Function() f) async {
    if (_sibuk) return;
    setState(() {
      _sibuk = true;
      _kabar = null;
    });
    try {
      await f();
    } on GalatServer catch (e) {
      _kabar = (teks: e.pesan, galat: true);
    } on GalatLokasi catch (e) {
      _kabar = (teks: e.pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _minta() => _coba(() async {
    await Server.mintaKode(rapikanAlamat(_alamat.text), _nomor.text);
    _diminta = true;
    _kabar = (teks: 'Kodenya dikirim lewat WhatsApp.', galat: false);
  });

  Future<void> _masuk() => _coba(() async {
    await Server.periksaKode(rapikanAlamat(_alamat.text), _nomor.text, _kode.text);
    _kode.clear();
    _diminta = false;
    Sinkron.minta(segera: true);
    Lencana.segarkan();
    widget.sesudah?.call();
  });

  @override
  Widget build(BuildContext context) => Paper(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Masuk ke web', style: kBlockNama),
        const SizedBox(height: 4),
        Text(
          Server.keadaan.value.habis
              ? 'Sesinya sudah habis. Masuk lagi untuk melanjutkan'
                    '${Server.jumlahAntre > 0 ? '; ${Server.jumlahAntre} perubahan yang belum terkirim masih disimpan' : ''}.'
              : 'Sekali saja di HP ini. Sesudah masuk, blok Catatan beserta berkasnya '
                    'ikut dikirim ke servermu dan disamakan dengan web.',
          style: kRedup,
        ),
        const SizedBox(height: 14),
        if (_kabar != null)
          Pesan(_kabar!.teks, warna: _kabar!.galat ? C.merah : C.hijau),
        if (widget.alamatBawaan.isEmpty) ...[
          TextField(
            controller: _alamat,
            keyboardType: TextInputType.url,
            autocorrect: false,
            style: kIsi,
            decoration: hiasIsian('Alamat server', contoh: 'https://'),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _nomor,
          keyboardType: TextInputType.phone,
          style: kIsi,
          decoration: hiasIsian('Nomor WhatsApp', contoh: '08...'),
        ),
        const SizedBox(height: 12),
        Tombol(
          _diminta ? 'Kirim ulang kode' : 'Kirim kode',
          ikon: Icons.sms_outlined,
          utama: !_diminta,
          sibuk: _sibuk && !_diminta,
          onTap: _sibuk ? null : _minta,
        ),
        if (_diminta) ...[
          const SizedBox(height: 18),
          TextField(
            controller: _kode,
            keyboardType: TextInputType.number,
            style: kIsi,
            decoration: hiasIsian('Kode 6 angka'),
          ),
          const SizedBox(height: 12),
          Tombol(
            'Masuk',
            ikon: Icons.login_rounded,
            utama: true,
            sibuk: _sibuk,
            onTap: _sibuk ? null : _masuk,
          ),
        ],
      ],
    ),
  );
}
