import '../services/api_servisi.dart';

class KitapModel {
  final int? id; // Veritabanındaki kitap numarası (elle eklenen kitaplarda yok)
  final String baslik;
  final String yazar;
  final String resimYolu;
  final String aciklama;
  final String tur; // Kitabın türü (ör. 'Classics'), yoksa boş

  const KitapModel({
    this.id,
    required this.baslik,
    required this.yazar,
    required this.resimYolu,
    this.aciklama = '',
    this.tur = '',
  });

  // Hafızaya kaydetmek / geri okumak için
  Map<String, dynamic> toJson() => {
    'id': id,
    'baslik': baslik,
    'yazar': yazar,
    'resimYolu': resimYolu,
    'aciklama': aciklama,
    'tur': tur,
  };

  factory KitapModel.fromJson(Map<String, dynamic> json) => KitapModel(
    id: json['id'] as int?,
    baslik: json['baslik'] as String,
    yazar: json['yazar'] as String,
    resimYolu: json['resimYolu'] as String,
    aciklama: json['aciklama'] as String? ?? '',
    tur: json['tur'] as String? ?? '',
  );

  // Web API'sinden (/api/books) gelen kitabı modele çevirir
  factory KitapModel.fromApi(Map<String, dynamic> json) {
    final kapak = json['coverImageUrl'] as String? ?? '';
    return KitapModel(
      id: json['id'] as int?,
      baslik: json['title'] as String? ?? '',
      yazar: json['author'] as String? ?? '',
      resimYolu: _kapakAdresi(kapak),
      aciklama: json['description'] as String? ?? '',
      tur: json['category'] as String? ?? '',
    );
  }

  // Veritabanındaki kapak adresini uygulamanın açabileceği hale getirir
  static String _kapakAdresi(String kapak) {
    if (kapak.isEmpty) return '';

    // "/images/..." -> webin kendi klasöründeki resim
    if (kapak.startsWith('/')) {
      return '${ApiServisi.tabanAdres}$kapak';
    }

    // Google Books, Open Library gibi dış siteler -> web üzerinden iste
    // (Chrome'da CORS engeline takılmasın diye /api/books/cover kullanılıyor)
    if (kapak.startsWith('http')) {
      return '${ApiServisi.tabanAdres}/api/books/cover'
          '?url=${Uri.encodeComponent(kapak)}';
    }

    return kapak;
  }
}

class KitapListesiModel {
  final String baslik;
  final List<KitapModel> kitaplar;

  const KitapListesiModel({required this.baslik, required this.kitaplar});
}
