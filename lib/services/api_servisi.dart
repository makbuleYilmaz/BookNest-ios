import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/kitap_model.dart';
import '../models/oturum_model.dart';

// Web projesindeki API'ye (/api/...) istek atan servis.
// Flutter veritabanına doğrudan bağlanmaz; web projesi üzerinden
// aynı MSSQL veritabanını kullanır.
class ApiServisi {
  // Uygulamanın nerede çalıştığına göre adres kendiliğinden seçilir:
  // - Android emülatörü bilgisayarı 10.0.2.2 olarak görür
  // - Chrome, Windows ve iOS simülatörü localhost kullanır
  static String get tabanAdres {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:5084';
    }
    return 'http://localhost:5084';
  }

  // Web kapalıysa uygulama takılı kalmasın diye bekleme süresi
  static const Duration _zamanAsimi = Duration(seconds: 5);

  // Giriş yapınca webin verdiği anahtar (çıkışta null).
  // Kişiye özel isteklere "Authorization: Bearer <token>" olarak eklenir.
  static String? token;

  static Uri _adres(String yol) => Uri.parse('$tabanAdres$yol');

  static Map<String, String> get _basliklar => {
    'Content-Type': 'application/json; charset=utf-8',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  // Cevabı JSON'a çevirir (Türkçe karakterler bozulmasın diye utf8)
  static dynamic _json(http.Response cevap) =>
      cevap.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(cevap.bodyBytes));

  // Hata cevabından kullanıcıya gösterilecek mesajı çıkarır
  static String _hataMesaji(http.Response cevap) {
    try {
      final veri = _json(cevap);
      if (veri is Map) {
        // Bizim yazdığımız hatalar: { "message": "..." }
        if (veri['message'] is String) return veri['message'] as String;
        // Form doğrulama hataları: { "errors": { "Email": ["..."] } }
        final hatalar = veri['errors'];
        if (hatalar is Map && hatalar.isNotEmpty) {
          final ilk = hatalar.values.first;
          if (ilk is List && ilk.isNotEmpty) return ilk.first.toString();
        }
      }
    } catch (_) {
      // Cevap JSON değilse aşağıdaki genel mesaj gösterilir
    }
    return 'Something went wrong (code: ${cevap.statusCode})';
  }

  // ---------------- KİTAPLAR ----------------

  // GET /api/books -> veritabanındaki tüm kitaplar
  static Future<List<KitapModel>> kitaplariGetir() async {
    final cevap = await http.get(_adres('/api/books')).timeout(_zamanAsimi);

    if (cevap.statusCode != 200) {
      throw Exception('Kitaplar alınamadı (kod: ${cevap.statusCode})');
    }

    final liste = _json(cevap) as List<dynamic>;
    return liste
        .map((e) => KitapModel.fromApi(e as Map<String, dynamic>))
        .toList();
  }

  // ---------------- GİRİŞ / KAYIT ----------------

  // POST /api/auth/login -> e-posta ya da kullanıcı adıyla giriş
  static Future<OturumModel> girisYap(String girisAdi, String sifre) async {
    final cevap = await http
        .post(
          _adres('/api/auth/login'),
          headers: _basliklar,
          body: jsonEncode({'login': girisAdi, 'password': sifre}),
        )
        .timeout(_zamanAsimi);

    if (cevap.statusCode != 200) throw ApiHatasi(_hataMesaji(cevap));
    return OturumModel.fromApi(_json(cevap) as Map<String, dynamic>);
  }

  // POST /api/auth/register -> yeni hesap açar (webde de geçerli olur)
  static Future<OturumModel> kayitOl(
    String kullaniciAdi,
    String email,
    String sifre,
  ) async {
    final cevap = await http
        .post(
          _adres('/api/auth/register'),
          headers: _basliklar,
          body: jsonEncode({
            'userName': kullaniciAdi,
            'email': email,
            'password': sifre,
          }),
        )
        .timeout(_zamanAsimi);

    if (cevap.statusCode != 200) throw ApiHatasi(_hataMesaji(cevap));
    return OturumModel.fromApi(_json(cevap) as Map<String, dynamic>);
  }
}

// Webin "bu işlem olmadı" dediği durumlar (yanlış şifre, kayıtlı mail...).
// Mesaj doğrudan kullanıcıya gösterilebilir.
class ApiHatasi implements Exception {
  final String mesaj;
  ApiHatasi(this.mesaj);

  @override
  String toString() => mesaj;
}
