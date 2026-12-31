import 'dart:convert';

/// Mengurai berkas hasil suara ke teks. Aturannya sama dengan `urai.js` di
/// web; bila salah satunya berubah, ubah di keduanya.

class UcapanUrai {
  /// Detik sejak tengah malam, atau null bila tidak ada jamnya.
  int? detik;
  final String? siapa;
  final String teks;
  UcapanUrai(this.detik, this.siapa, this.teks);
}

/// [cara]: `jam` = jam dinding, `rekaman` = dihitung dari awal rekaman,
/// `tanpa` = tidak ada waktunya.
class HasilUrai {
  final List<UcapanUrai> baris;
  final String cara;
  final int? akhir;
  const HasilUrai(this.baris, this.cara, this.akhir);
}

class _B {
  double? detik, akhir;
  String? siapa;
  String teks;
  bool dua;
  _B(this.detik, this.siapa, this.teks, [this.akhir, this.dua = false]);
}

String _rapi(Object? s) => '${s ?? ''}'
    .replaceAll(RegExp(r'<[^>]{1,40}>'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

double? _detikDari(String s) {
  var a = 0.0;
  for (final x in s.trim().replaceFirst(',', '.').split(':')) {
    final n = double.tryParse(x);
    if (n == null) return null;
    a = a * 60 + n;
  }
  return a;
}

final _label = RegExp(r'^[\[(]([^\])]{1,40})[\])]\s*:?\s*(.*)$');
final _awalNama = RegExp(
  r"^([A-Z][\p{L}\d_.' ]{0,38}|S\?|[A-Z])\s*:\s+(.+)$",
  unicode: true,
);
final _pembicara = RegExp(r'^(speaker|pembicara)[\s_]*\d+$', caseSensitive: false);
final _pembicaraS = RegExp(r'^(speaker|pembicara|s)[\s_]*\d+$', caseSensitive: false);

(String?, String) _pisahNama(String teks) {
  final t = _rapi(teks);
  final a = _label.firstMatch(t);
  if (a != null && _pembicaraS.hasMatch(a[1]!)) return (a[1], a[2]!);
  final b = _awalNama.firstMatch(t);
  if (b != null && (b[1] == b[1]!.toUpperCase() || _pembicara.hasMatch(b[1]!))) {
    return (b[1], b[2]!);
  }
  return (null, t);
}

_B? _baris(double? detik, String? siapa, String teks, [double? akhir]) {
  final (n, t) = siapa != null && siapa.isNotEmpty
      ? (_rapi(siapa), _rapi(teks))
      : _pisahNama(teks);
  return t.isEmpty ? null : _B(detik, n, t, akhir);
}

double? _angka(Object? v) {
  final n = v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
  return n != null && n.isFinite ? n : null;
}

List<_B>? _json(String teks) {
  final Object? j;
  try {
    j = jsonDecode(teks);
  } catch (_) {
    return null;
  }
  final Object? s = j is List
      ? j
      : j is Map
      ? j['segments'] ?? j['chunks'] ?? (j['result'] is Map ? (j['result'] as Map)['segments'] : null)
      : null;
  if (s is! List) return null;
  return [
    for (final x in s)
      if (x is Map)
        ?_baris(
          _angka(x['start'] ?? (x['timestamp'] is List ? (x['timestamp'] as List).firstOrNull : null)),
          x['speaker'] as String?,
          '${x['text'] ?? ''}',
          _angka(x['end'] ?? (x['timestamp'] is List ? (x['timestamp'] as List).elementAtOrNull(1) : null)),
        ),
  ];
}

final _panah = RegExp(
  r'(\d{1,2}:)?\d{1,2}:\d{2}[.,]\d{1,3}\s*-->\s*(\d{1,2}:)?\d{1,2}:\d{2}[.,]\d{1,3}',
);
final _baru = RegExp(r'\r?\n');

List<_B> _sela(String teks) {
  final out = <_B>[];
  for (final blok in teks.split(RegExp(r'\r?\n\s*\r?\n'))) {
    final b = blok.split(_baru);
    final i = b.indexWhere(_panah.hasMatch);
    if (i < 0) continue;
    final v = RegExp(r'<v ([^>]{1,40})>').firstMatch(blok);
    final p = b[i].split('-->');
    final x = _baris(
      _detikDari(p[0]),
      v?[1],
      b.skip(i + 1).join(' '),
      _detikDari(p[1].trim().split(RegExp(r'\s')).first),
    );
    if (x != null) out.add(x);
  }
  return out;
}

List<_B> _tsv(String teks) => [
  for (final b in teks.split(_baru).skip(1))
    if (b.split('\t') case [final a, final z, ...final t] when t.isNotEmpty && a.isNotEmpty)
      ?_baris(
        double.tryParse(a) == null ? null : double.parse(a) / 1000,
        null,
        t.join(' '),
        double.tryParse(z) == null ? null : double.parse(z) / 1000,
      ),
];

final _rentang = RegExp(
  r'^\s*(?:\*\*)?\[?((?:\d{1,2}:)?\d{1,3}:\d{2}(?:[.,]\d+)?)\s*(?:-->|[-–—])\s*'
  r'((?:\d{1,2}:)?\d{1,3}:\d{2}(?:[.,]\d+)?)\]?(?:\*\*)?:?\s*(.*)$',
);
final _berjam = RegExp(r'^\s*[\[(]?(\d{1,2}[:.]\d{2}(?:[:.]\d{2})?)[\])]?\s+[-–]?\s*(.*)$');
final _hiasan = RegExp(r'^\s*(#|>|-{3,}|\*{3,})');

(List<_B>, int) _polos(String teks) {
  final out = <_B>[];
  var jam = 0;
  final semua = teks.split(_baru);
  final berentang = semua.where(_rentang.hasMatch).length >= 3;
  for (final b in semua) {
    if (b.trim().isEmpty || (berentang && _hiasan.hasMatch(b))) continue;
    final r = _rentang.firstMatch(b);
    if (r != null) {
      final isi = r[3]!.replaceFirstMapped(
        RegExp(r'^\*\*([^*]{1,40}?):?\*\*:?\s*'),
        (m) => '${m[1]}: ',
      );
      final x = _baris(_detikDari(r[1]!), null, isi, _detikDari(r[2]!));
      if (x != null) out.add(x);
      continue;
    }
    if (berentang && out.isEmpty) continue;
    final m = _berjam.firstMatch(b);
    if (m != null) {
      final x = _baris(_detikDari(m[1]!.replaceAll('.', ':')), null, m[2]!);
      if (x != null) {
        x.dua = m[1]!.split(RegExp('[:.]')).length == 2;
        out.add(x);
        jam++;
      }
      continue;
    }
    final x = _baris(null, null, b);
    if (x != null) out.add(x);
  }
  return (out, jam);
}

final _hantu = RegExp(
  r'^((terima ?kasih|makasih) (telah|sudah|udah|karena|atas) (menonton|menyaksikan|nonton)\w*( (video|vidio) (ini|kami|saya))?'
  r'|(jangan lupa )?(untuk )?(like|subscribe|share|komen|comment)( (like|dan|and|serta|subscribe|share|komen|comment|channel|ini|kami|ya))*'
  r'|sampai jumpa( lagi)?( di (video|vidio)\w*( \w+){0,2})?'
  r'|(sub|teks|takarir)\w* (oleh|by)( \w+){0,4}|thanks? (you )?for watching)$',
);

/// Kalimat penutup video yang dikarang pengubah suara saat hening.
bool hantu(String teks) => _hantu.hasMatch(
  teks.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim(),
);

List<_B> _sambung(List<_B> b) {
  final out = <_B>[];
  for (final x in b) {
    final l = out.lastOrNull;
    if (l != null &&
        l.siapa == x.siapa &&
        !hantu(l.teks) &&
        !hantu(x.teks) &&
        l.akhir != null &&
        x.detik != null &&
        (x.detik! - l.akhir!).abs() <= 1.5 &&
        !RegExp(r'[.?!…]$').hasMatch(l.teks) &&
        l.teks.length + x.teks.length < 160) {
      l
        ..teks = '${l.teks} ${x.teks}'
        ..akhir = x.akhir;
    } else {
      out.add(_B(x.detik, x.siapa, x.teks, x.akhir, x.dua));
    }
  }
  return out;
}

/// [mulai] = jam rekaman dimulai ("06:00"), dipakai bila waktunya dihitung
/// dari awal rekaman.
HasilUrai urai(String isi, {String nama = '', String mulai = '00:00'}) {
  final t = isi.startsWith('\u{feff}') ? isi.substring(1) : isi;
  final geser = (_detikDari(mulai) ?? 0) * 60;
  List<_B>? b;
  var cara = 'rekaman';
  if (RegExp(r'^\s*[\[{]').hasMatch(t)) b = _json(t);
  if (b == null && nama.toLowerCase().endsWith('.tsv')) b = _tsv(t);
  if (b == null && t.contains('-->') && !RegExp(r'^\s*\[').hasMatch(t)) b = _sela(t);
  if (b == null) {
    final (p, jam) = _polos(t);
    b = p;
    final d = [for (final x in b) if (x.detik != null) x];
    var naik = true;
    for (var i = 1; i < d.length; i++) {
      if (d[i].detik! < d[i - 1].detik!) naik = false;
    }
    if (d.isEmpty) {
      cara = 'tanpa';
    } else if (jam == d.length && d.every((x) => x.dua && x.detik! < 1440) && naik) {
      // "[06:12]" tanpa detik = jam dinding.
      cara = 'jam';
      for (final x in d) {
        x.detik = x.detik! * 60;
      }
    }
  }
  int geserkan(double x) => (cara == 'jam' ? x : x + geser).round();
  var ujung = -1.0;
  for (final x in b) {
    final z = x.akhir ?? x.detik ?? -1;
    if (z > ujung) ujung = z;
  }
  return HasilUrai(
    [
      for (final x in _sambung(b))
        UcapanUrai(x.detik == null ? null : geserkan(x.detik!), x.siapa, x.teks),
    ],
    cara,
    ujung < 0 ? null : geserkan(ujung),
  );
}

/// Tanggal dan jam dari nama berkas perekam, mis. "REC_20261226_061500.json".
({String? tgl, String? mulai}) dariNama(String nama) {
  final m = RegExp(
    r'(20\d{2})[-_.]?(0[1-9]|1[0-2])[-_.]?(0[1-9]|[12]\d|3[01])'
    r'(?:[-_ T.]*([01]\d|2[0-3])[-_.:]?([0-5]\d))?',
  ).firstMatch(nama);
  if (m == null) return (tgl: null, mulai: null);
  return (
    tgl: '${m[1]}-${m[2]}-${m[3]}',
    mulai: m[4] == null ? null : '${m[4]}:${m[5]}',
  );
}
