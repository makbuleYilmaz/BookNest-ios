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
  // - Gerçek telefonda bilgisayarın IP adresi verilir:
  //   flutter run --dart-define=API_ADRES=http://192.168.1.35:5084
  static const String _verilenAdres = String.fromEnvironment('API_ADRES');

  static String get tabanAdres {
    if (_verilenAdres.isNotEmpty) {
      return _verilenAdres;
    }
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

  // Giriş yapan kişi webde admin mi? (Admin Panel sadece o zaman görünür;
  // kitap ekleme/düzenleme/silme yetkisini zaten web kontrol eder.)
  static final ValueNotifier<bool> adminMi = ValueNotifier(false);

  // Admin Panel'e şifreyle girilince alınan admin anahtarı.
  // Kişi kendi hesabında kalır; sadece kitap ekleme/düzenleme/silme
  // istekleri bu anahtarla gönderilir. Uygulama kapanınca silinir.
  static String? adminToken;

  static Map<String, String> get _adminBasliklar => {
    'Content-Type': 'application/json; charset=utf-8',
    if ((adminToken ?? token) != null)
      'Authorization': 'Bearer ${adminToken ?? token}',
  };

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
    if (cevap.statusCode == 401) return 'Please log in again.';
    if (cevap.statusCode == 403) return 'Only admins can do this.';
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

  // ---------------- KİTAP YÖNETİMİ (sadece admin) ----------------

  // GET /api/books/5 -> kitabın webdeki ham bilgileri
  // (düzenlemede değiştirilmeyen alanları aynen geri göndermek için)
  static Future<Map<String, dynamic>> kitapBilgisiGetir(int id) async {
    final cevap = await http.get(_adres('/api/books/$id')).timeout(_zamanAsimi);
    if (cevap.statusCode != 200) throw ApiHatasi(_hataMesaji(cevap));
    return _json(cevap) as Map<String, dynamic>;
  }

  // POST /api/books -> yeni kitap ekler, eklenen kitabı döndürür
  static Future<KitapModel> kitapEkle(Map<String, dynamic> bilgi) async {
    final cevap = await http
        .post(_adres('/api/books'), headers: _adminBasliklar, body: jsonEncode(bilgi))
        .timeout(_zamanAsimi);

    if (cevap.statusCode >= 300) throw ApiHatasi(_hataMesaji(cevap));
    return KitapModel.fromApi(_json(cevap) as Map<String, dynamic>);
  }

  // PUT /api/books/5 -> kitabı düzenler, güncel halini döndürür.
  // Web, gönderilmeyen alanları boşaltır: bilgi tüm alanları içermeli.
  static Future<KitapModel> kitapGuncelle(
    int id,
    Map<String, dynamic> bilgi,
  ) async {
    final cevap = await http
        .put(
          _adres('/api/books/$id'),
          headers: _adminBasliklar,
          body: jsonEncode(bilgi),
        )
        .timeout(_zamanAsimi);

    if (cevap.statusCode >= 300) throw ApiHatasi(_hataMesaji(cevap));
    return KitapModel.fromApi(_json(cevap) as Map<String, dynamic>);
  }

  // DELETE /api/books/5 -> kitabı veritabanından siler
  // (herkesin raf, favori, puan ve yorum kayıtları da silinir)
  static Future<void> kitapSil(int id) async {
    final cevap = await http
        .delete(_adres('/api/books/$id'), headers: _adminBasliklar)
        .timeout(_zamanAsimi);

    if (cevap.statusCode >= 300 && cevap.statusCode != 404) {
      throw ApiHatasi(_hataMesaji(cevap));
    }
  }

  // Admin Panel şifresini webdeki "admin" hesabıyla dener.
  // Doğruysa admin anahtarını saklar ve true döndürür; yanlışsa false.
  static Future<bool> adminSifresiniDogrula(String sifre) async {
    final cevap = await http
        .post(
          _adres('/api/auth/login'),
          headers: {'Content-Type': 'application/json; charset=utf-8'},
          body: jsonEncode({'login': 'admin', 'password': sifre}),
        )
        .timeout(_zamanAsimi);

    if (cevap.statusCode == 401) return false;
    if (cevap.statusCode != 200) throw ApiHatasi(_hataMesaji(cevap));

    final oturum = OturumModel.fromApi(_json(cevap) as Map<String, dynamic>);
    if (!oturum.adminMi) return false;
    adminToken = oturum.token;
    return true;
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

  // ---------------- RAFLAR (giriş gerekir) ----------------

  // GET /api/shelves -> giriş yapan kişinin raflarındaki tüm kitaplar
  static Future<List<Map<String, dynamic>>> raflariGetir() async {
    final cevap = await http
        .get(_adres('/api/shelves'), headers: _basliklar)
        .timeout(_zamanAsimi);

    if (cevap.statusCode != 200) throw ApiHatasi(_hataMesaji(cevap));
    return (_json(cevap) as List<dynamic>).cast<Map<String, dynamic>>();
  }

  // PUT /api/shelves/5 -> kitabı bir rafa koyar (raftaysa rafını değiştirir)
  static Future<void> rafaKoy(int kitapId, String rafKodu) async {
    final cevap = await http
        .put(
          _adres('/api/shelves/$kitapId'),
          headers: _basliklar,
          body: jsonEncode({'status': rafKodu}),
        )
        .timeout(_zamanAsimi);

    if (cevap.statusCode >= 300) throw ApiHatasi(_hataMesaji(cevap));
  }

  // DELETE /api/shelves/5 -> kitabı raftan çıkarır
  static Future<void> raftanCikar(int kitapId) async {
    final cevap = await http
        .delete(_adres('/api/shelves/$kitapId'), headers: _basliklar)
        .timeout(_zamanAsimi);

    if (cevap.statusCode >= 300) throw ApiHatasi(_hataMesaji(cevap));
  }

  // ---------------- FAVORİLER (giriş gerekir) ----------------

  // GET /api/favorites -> giriş yapan kişinin favori kitapları
  static Future<List<Map<String, dynamic>>> favorileriGetir() async {
    final cevap = await http
        .get(_adres('/api/favorites'), headers: _basliklar)
        .timeout(_zamanAsimi);

    if (cevap.statusCode != 200) throw ApiHatasi(_hataMesaji(cevap));
    return (_json(cevap) as List<dynamic>).cast<Map<String, dynamic>>();
  }

  // POST /api/favorites/5 -> kitabı favorilere ekler
  static Future<void> favoriyeEkle(int kitapId) async {
    final cevap = await http
        .post(_adres('/api/favorites/$kitapId'), headers: _basliklar)
        .timeout(_zamanAsimi);

    if (cevap.statusCode >= 300) throw ApiHatasi(_hataMesaji(cevap));
  }

  // DELETE /api/favorites/5 -> kitabı favorilerden çıkarır
  static Future<void> favoridenCikar(int kitapId) async {
    final cevap = await http
        .delete(_adres('/api/favorites/$kitapId'), headers: _basliklar)
        .timeout(_zamanAsimi);

    if (cevap.statusCode >= 300) throw ApiHatasi(_hataMesaji(cevap));
  }

  // ---------------- OKUMA HEDEFİ (giriş gerekir) ----------------

  // GET /api/reading-goal -> bu yılın hedefi (konmamışsa null)
  static Future<int?> okumaHedefiGetir() async {
    final cevap = await http
        .get(_adres('/api/reading-goal'), headers: _basliklar)
        .timeout(_zamanAsimi);

    if (cevap.statusCode != 200) throw ApiHatasi(_hataMesaji(cevap));
    return (_json(cevap) as Map<String, dynamic>)['target'] as int?;
  }

  // PUT /api/reading-goal -> bu yılın hedefini koyar ya da değiştirir (1-1000)
  static Future<void> okumaHedefiKaydet(int hedef) async {
    final cevap = await http
        .put(
          _adres('/api/reading-goal'),
          headers: _basliklar,
          body: jsonEncode({'target': hedef}),
        )
        .timeout(_zamanAsimi);

    if (cevap.statusCode >= 300) throw ApiHatasi(_hataMesaji(cevap));
  }

  // ---------------- PUANLAR (giriş gerekir) ----------------
  // Webde puan, yorumla birlikte Reviews tablosunda tutulur:
  // her kişi bir kitaba bir puan + bir yorum verir.

  // GET /api/my-reviews -> giriş yapan kişinin tüm puanları ve yorumları
  static Future<List<Map<String, dynamic>>> puanlarimiGetir() async {
    final cevap = await http
        .get(_adres('/api/my-reviews'), headers: _basliklar)
        .timeout(_zamanAsimi);

    if (cevap.statusCode != 200) throw ApiHatasi(_hataMesaji(cevap));
    return (_json(cevap) as List<dynamic>).cast<Map<String, dynamic>>();
  }

  // POST /api/books/5/reviews -> puanı kaydeder ya da değiştirir.
  // Web, gönderilmeyen yorumu sildiği için mevcut yorum da geri gönderilir.
  // Kaydın numarasını (id) döndürür.
  static Future<int> puanKaydet(int kitapId, int puan, String yorum) async {
    final cevap = await http
        .post(
          _adres('/api/books/$kitapId/reviews'),
          headers: _basliklar,
          body: jsonEncode({'rating': puan, 'comment': yorum}),
        )
        .timeout(_zamanAsimi);

    if (cevap.statusCode != 200) throw ApiHatasi(_hataMesaji(cevap));
    return (_json(cevap) as Map<String, dynamic>)['id'] as int;
  }

  // DELETE /api/reviews/12 -> puan kaydını (yorumuyla birlikte) siler
  static Future<void> puanSil(int yorumId) async {
    final cevap = await http
        .delete(_adres('/api/reviews/$yorumId'), headers: _basliklar)
        .timeout(_zamanAsimi);

    if (cevap.statusCode >= 300) throw ApiHatasi(_hataMesaji(cevap));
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
