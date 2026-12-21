import 'package:flutter/foundation.dart';

import '../models/kitap_model.dart';
import 'api_servisi.dart';

// Uygulama boyunca tek bir tane olan favori yöneticisi.
// Favoriler web API'si üzerinden ortak veritabanında (UserBooks.IsFavorite) tutulur:
// uygulamada favoriye eklenen kitap webde de favori görünür.
class FavoriYoneticisi extends ChangeNotifier {
  FavoriYoneticisi._();
  static final FavoriYoneticisi instance = FavoriYoneticisi._();

  final Map<String, KitapModel> _favoriler = {};
  String? _email; // giriş yapan kullanıcı (yoksa null)

  // Son başarısız işlemin mesajı (yoksa null)
  String? sonHata;

  bool get girisYapildi => _email != null;

  // Favoriler webden geldiği için kitaplar numarasıyla (id) eşleştirilir.
  // Numarası olmayan eski örnek kitaplar başlık + yazarla eşleşir.
  String _anahtar(KitapModel k) =>
      k.id != null ? 'id:${k.id}' : '${k.baslik}|${k.yazar}';

  bool favoriMi(KitapModel k) => _favoriler.containsKey(_anahtar(k));

  // En son eklenen en üstte
  List<KitapModel> get hepsi => _favoriler.values.toList().reversed.toList();

  int get sayi => _favoriler.length;

  // Giriş yapılınca o kişinin favorilerini webden yükler, çıkışta (null) boşaltır
  Future<void> kullaniciyaGec(String? email) async {
    _email = email;
    _favoriler.clear();
    sonHata = null;

    if (email != null) {
      try {
        final liste = await ApiServisi.favorileriGetir();
        if (_email != email) return; // bu sırada başka kullanıcıya geçildiyse
        for (final json in liste) {
          // Kapak adresi KitapModel.fromApi'deki gibi düzeltilsin
          final kitap = KitapModel.fromApi({
            'id': json['bookId'],
            'title': json['title'],
            'author': json['author'],
            'coverImageUrl': json['coverImageUrl'],
          });
          _favoriler[_anahtar(kitap)] = kitap;
        }
      } catch (e) {
        // Web kapalıysa favoriler boş görünür, uygulama çökmez
        sonHata = 'Favorites could not be loaded. Is the website running?';
        debugPrint('Favoriler yüklenemedi: $e');
      }
    }
    notifyListeners();
  }

  // Kitap veritabanından silindiğinde: web kaydı zaten sildiği için
  // sadece ekrandan kaldırılır, webe istek gönderilmez
  void kitapSilindi(KitapModel k) {
    if (_favoriler.remove(_anahtar(k)) != null) notifyListeners();
  }

  // Favorideyse çıkarır, değilse ekler
  void degistir(KitapModel k) {
    if (!girisYapildi) return;
    final id = k.id;
    if (id == null) {
      // Veritabanında olmayan (eski örnek) kitap webe kaydedilemez
      sonHata = 'This book is not in the database.';
      notifyListeners();
      return;
    }

    final anahtar = _anahtar(k);
    final eskiKitap = _favoriler[anahtar];
    final favoriydi = eskiKitap != null;

    // Önce ekranı hemen güncelle...
    if (favoriydi) {
      _favoriler.remove(anahtar);
    } else {
      _favoriler[anahtar] = k;
    }
    notifyListeners();

    // ...sonra webe gönder; olmazsa eski haline döndür
    _webeGonder(
      favoriydi
          ? () => ApiServisi.favoridenCikar(id)
          : () => ApiServisi.favoriyeEkle(id),
      () {
        if (favoriydi) {
          _favoriler[anahtar] = eskiKitap;
        } else {
          _favoriler.remove(anahtar);
        }
      },
    );
  }

  // Değişikliği webe gönderir; olmazsa ekrandaki değişikliği geri alır
  Future<void> _webeGonder(
    Future<void> Function() istek,
    void Function() geriAl,
  ) async {
    try {
      await istek();
      sonHata = null;
    } catch (e) {
      geriAl();
      sonHata = e is ApiHatasi
          ? e.mesaj
          : 'Could not reach the BookNest server.';
      debugPrint('Favori işlemi webe gönderilemedi: $e');
      notifyListeners();
    }
  }
}
