import 'package:flutter/foundation.dart';

import '../data/ornek_listeler.dart';
import '../models/kitap_model.dart';
import 'api_servisi.dart';
import 'favori_yoneticisi.dart';
import 'raf_yoneticisi.dart';

// Uygulamadaki tüm kitap listelerini tutan yönetici.
// Admin paneli kitap ekleyip düzenleyebilsin diye listeler burada
// değiştirilebilir halde tutuluyor.
// (Şimdilik sadece bellekte, uygulama kapanınca örnek listelere döner.)
class KitapYoneticisi extends ChangeNotifier {
  KitapYoneticisi._()
    : _listeler = anaSayfaListeleri
          .map(
            (l) => KitapListesiModel(
              baslik: l.baslik,
              kitaplar: List.of(l.kitaplar),
            ),
          )
          .toList();

  static final KitapYoneticisi instance = KitapYoneticisi._();

  final List<KitapListesiModel> _listeler;

  List<KitapListesiModel> get listeler => List.unmodifiable(_listeler);

  String _anahtar(KitapModel k) => '${k.baslik}|${k.yazar}';

  // Birden fazla listede olan kitaplar tek sayılır
  List<KitapModel> get tumKitaplar {
    final Map<String, KitapModel> benzersiz = {};
    for (final liste in _listeler) {
      for (final kitap in liste.kitaplar) {
        benzersiz[_anahtar(kitap)] = kitap;
      }
    }
    return benzersiz.values.toList();
  }

  List<KitapModel> ara(String sorgu) {
    final s = sorgu.toLowerCase().trim();
    if (s.isEmpty) return [];
    return tumKitaplar
        .where(
          (k) =>
              k.baslik.toLowerCase().contains(s) ||
              k.yazar.toLowerCase().contains(s) ||
              k.tur.toLowerCase().contains(s),
        )
        .toList();
  }

  // ---------------- VERİTABANINDAN YÜKLEME ----------------

  bool _apiYuklendi = false;

  // Web API'sinden kitapları çeker ve kategorilerine göre
  // elle eklenen listelerin ALTINA yeni listeler olarak ekler.
  // Elle eklenen listelere dokunmaz. Web kapalıysa sessizce geçer.
  Future<void> apidenYukle() async {
    if (_apiYuklendi) return;
    try {
      final kitaplar = await ApiServisi.kitaplariGetir();

      // Webden gelen kitaplar, anahtarına (başlık|yazar) göre
      final webKitaplari = {for (final k in kitaplar) _anahtar(k): k};

      // Elle eklenen listelerde olup veritabanında da bulunan kitaplara
      // veritabanı numarasını (id) ver: numarasız kitap rafa/favoriye
      // eklenince webe kaydedilemiyordu. Kapak ve açıklama aynı kalır.
      for (final liste in _listeler) {
        for (var i = 0; i < liste.kitaplar.length; i++) {
          final yerel = liste.kitaplar[i];
          final web = webKitaplari[_anahtar(yerel)];
          if (yerel.id != null || web == null) continue;
          liste.kitaplar[i] = KitapModel(
            id: web.id,
            baslik: yerel.baslik,
            yazar: yerel.yazar,
            resimYolu: yerel.resimYolu.isNotEmpty
                ? yerel.resimYolu
                : web.resimYolu,
            aciklama: yerel.aciklama.isNotEmpty ? yerel.aciklama : web.aciklama,
            tur: yerel.tur.isNotEmpty ? yerel.tur : web.tur,
          );
        }
      }

      // Elle eklenen listelerde zaten olan kitabı ikinci kez gösterme
      final mevcut = tumKitaplar.map(_anahtar).toSet();

      final Map<String, List<KitapModel>> kategoriler = {};
      for (final kitap in kitaplar) {
        if (mevcut.contains(_anahtar(kitap))) continue;
        final kategori = kitap.tur.isEmpty ? 'Other' : kitap.tur;
        kategoriler.putIfAbsent(kategori, () => []).add(kitap);
      }

      kategoriler.forEach((kategori, liste) {
        _listeler.add(KitapListesiModel(baslik: kategori, kitaplar: liste));
      });

      _apiYuklendi = true;
      notifyListeners();
    } catch (e) {
      debugPrint('Veritabanından kitaplar alınamadı: $e');
    }
  }

  // ---------------- KİTAP İŞLEMLERİ ----------------

  void kitapEkle(int listeIndex, KitapModel kitap) {
    _listeler[listeIndex].kitaplar.add(kitap);
    notifyListeners();
  }

  void kitapGuncelle({
    required int eskiListeIndex,
    required int kitapIndex,
    required int yeniListeIndex,
    required KitapModel yeniKitap,
  }) {
    final eskiKitap = _listeler[eskiListeIndex].kitaplar[kitapIndex];
    if (eskiListeIndex == yeniListeIndex) {
      _listeler[eskiListeIndex].kitaplar[kitapIndex] = yeniKitap;
    } else {
      _listeler[eskiListeIndex].kitaplar.removeAt(kitapIndex);
      _listeler[yeniListeIndex].kitaplar.add(yeniKitap);
    }
    // Başlık veya yazar değiştiyse eski kayıt raflarda/favorilerde kalmasın
    if (_anahtar(eskiKitap) != _anahtar(yeniKitap)) {
      _baglantilariTemizle(eskiKitap);
    }
    notifyListeners();
  }

  void kitapSil(int listeIndex, int kitapIndex) {
    final kitap = _listeler[listeIndex].kitaplar.removeAt(kitapIndex);
    _baglantilariTemizle(kitap);
    notifyListeners();
  }

  // Kitap artık hiçbir listede yoksa raflardan ve favorilerden de çıkar
  void _baglantilariTemizle(KitapModel kitap) {
    final halaVar = _listeler.any(
      (l) => l.kitaplar.any((k) => _anahtar(k) == _anahtar(kitap)),
    );
    if (halaVar) return;
    if (RafYoneticisi.instance.kayit(kitap) != null) {
      RafYoneticisi.instance.cikar(kitap);
    }
    if (FavoriYoneticisi.instance.favoriMi(kitap)) {
      FavoriYoneticisi.instance.degistir(kitap);
    }
  }

  // ---------------- LİSTE İŞLEMLERİ ----------------

  void listeEkle(String baslik) {
    _listeler.add(KitapListesiModel(baslik: baslik, kitaplar: []));
    notifyListeners();
  }

  void listeYenidenAdlandir(int listeIndex, String yeniBaslik) {
    final eski = _listeler[listeIndex];
    _listeler[listeIndex] = KitapListesiModel(
      baslik: yeniBaslik,
      kitaplar: eski.kitaplar,
    );
    notifyListeners();
  }

  void listeSil(int listeIndex) {
    final silinen = _listeler.removeAt(listeIndex);
    for (final kitap in silinen.kitaplar) {
      _baglantilariTemizle(kitap);
    }
    notifyListeners();
  }
}
