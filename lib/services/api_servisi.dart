import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/kitap_model.dart';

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

  // GET /api/books -> veritabanındaki tüm kitaplar
  static Future<List<KitapModel>> kitaplariGetir() async {
    final cevap = await http
        .get(Uri.parse('$tabanAdres/api/books'))
        .timeout(_zamanAsimi);

    if (cevap.statusCode != 200) {
      throw Exception('Kitaplar alınamadı (kod: ${cevap.statusCode})');
    }

    final liste = jsonDecode(utf8.decode(cevap.bodyBytes)) as List<dynamic>;
    return liste
        .map((e) => KitapModel.fromApi(e as Map<String, dynamic>))
        .toList();
  }
}
