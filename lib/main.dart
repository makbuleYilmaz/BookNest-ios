import 'package:flutter/material.dart';

import 'app.dart';
import 'services/api_servisi.dart';
import 'services/favori_yoneticisi.dart';
import 'services/kitap_yoneticisi.dart';
import 'services/kullanici_deposu.dart';
import 'services/raf_yoneticisi.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Webden alınmış bir oturum varsa token'ı API servisine ver.
  // Yoksa (ya da eski, sahte girişten kalma bir oturumsa) oturumu kapat.
  final oturum = await KullaniciDeposu.oturumBilgisiniGetir();
  if (oturum == null) {
    await KullaniciDeposu.oturumuKapat();
  }
  ApiServisi.token = oturum?.token;
  ApiServisi.adminMi.value = oturum?.adminMi ?? false;

  // Giriş yapan kişinin kitaplarını uygulama açılmadan yükle
  final email = oturum?.email;
  await FavoriYoneticisi.instance.kullaniciyaGec(email);
  await RafYoneticisi.instance.kullaniciyaGec(email);

  // Veritabanındaki kitapları web API'sinden çek.
  // Beklemiyoruz (await yok): uygulama hemen açılır,
  // kitaplar gelince ana sayfa kendiliğinden güncellenir.
  KitapYoneticisi.instance.apidenYukle();

  runApp(const BookNestApp());
}
