import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/kitap_model.dart';
import '../models/raf_kaydi.dart';
import '../models/raf_turu.dart';
import 'api_servisi.dart';

// Webdeki bir puan kaydı (Reviews tablosu): numarası, puanı ve yorumu
class _WebPuani {
  final int id;
  final int puan;
  final String yorum;
  const _WebPuani(this.id, this.puan, this.yorum);
}

// Uygulama boyunca tek bir tane olan raf yöneticisi.
// Raflar, puanlar ve okuma hedefi web API'si üzerinden ortak veritabanında
// tutulur (UserBooks, Reviews, ReadingGoals): uygulamada yapılan değişiklik webde,
// webde yapılan uygulamada görünür.
// Okuma ilerlemesi telefonda kalır (webde karşılığı yok).
class RafYoneticisi extends ChangeNotifier {
  RafYoneticisi._();
  static final RafYoneticisi instance = RafYoneticisi._();

  final Map<String, RafKaydi> _kayitlar = {};
  // Kişinin webdeki puanları, kitap numarasına göre
  final Map<int, _WebPuani> _webPuanlari = {};
  String? _email; // giriş yapan kullanıcı (yoksa null)
  int _hedef = 0; // yıllık okuma hedefi (0 = belirlenmedi)

  // Son başarısız işlemin mesajı (yoksa null)
  String? sonHata;

  bool get girisYapildi => _email != null;

  int get hedef => _hedef;

  // Giriş yapılınca o kişinin raflarını webden yükler, çıkışta (null) boşaltır
  Future<void> kullaniciyaGec(String? email) async {
    _email = email;
    _kayitlar.clear();
    _webPuanlari.clear();
    _hedef = 0;
    sonHata = null;

    if (email != null) {
      final prefs = await SharedPreferences.getInstance();
      if (_email != email) return; // bu sırada başka kullanıcıya geçildiyse
      final ekstralar = _ekstralariOku(prefs, email);

      // Okuma hedefi webden gelir. Webde bu yıl için hedef yoksa,
      // eskiden telefonda kaydedilen hedef bir kereliğine webe gönderilir.
      try {
        final webHedef = await ApiServisi.okumaHedefiGetir();
        if (_email != email) return;
        final eskiHedef = int.tryParse(prefs.getString('hedef_$email') ?? '');
        if (webHedef == null && eskiHedef != null && eskiHedef >= 1) {
          await ApiServisi.okumaHedefiKaydet(eskiHedef);
          _hedef = eskiHedef;
        } else {
          _hedef = webHedef ?? 0;
        }
        await prefs.remove('hedef_$email');
      } catch (e) {
        debugPrint('Okuma hedefi yüklenemedi: $e');
      }

      // Puanlar ayrı yüklenir: olmazsa raflar yine de görünsün
      try {
        final puanlar = await ApiServisi.puanlarimiGetir();
        if (_email != email) return;
        for (final json in puanlar) {
          _webPuanlari[json['bookId'] as int] = _WebPuani(
            json['id'] as int,
            json['rating'] as int,
            json['comment'] as String? ?? '',
          );
        }
      } catch (e) {
        debugPrint('Puanlar yüklenemedi: $e');
      }

      try {
        final liste = await ApiServisi.raflariGetir();
        if (_email != email) return;
        for (final json in liste) {
          final kayit = RafKaydi.fromApi(json);
          kayit.puan = _webPuanlari[kayit.kitap.id]?.puan ?? 0;
          // Telefonda tutulan okuma ilerlemesini kayda ekle
          final ekstra = ekstralar['${kayit.kitap.id}'];
          if (ekstra is Map) {
            kayit.ilerleme = (ekstra['ilerleme'] as num?)?.toDouble() ?? 0;
          }
          if (kayit.raf == RafTuru.okudum) kayit.ilerleme = 1;
          _kayitlar[_anahtar(kayit.kitap)] = kayit;
        }
      } catch (e) {
        // Web kapalıysa raflar boş görünür, uygulama çökmez
        sonHata = 'Shelves could not be loaded. Is the website running?';
        debugPrint('Raflar yüklenemedi: $e');
      }
    }
    notifyListeners();
  }

  // Raflar webden geldiği için kitaplar numarasıyla (id) eşleştirilir.
  // Numarası olmayan eski örnek kitaplar başlık + yazarla eşleşir.
  String _anahtar(KitapModel k) =>
      k.id != null ? 'id:${k.id}' : '${k.baslik}|${k.yazar}';

  RafKaydi? kayit(KitapModel k) => _kayitlar[_anahtar(k)];

  // En son eklenen en üstte
  List<RafKaydi> get hepsi => _kayitlar.values.toList().reversed.toList();

  List<RafKaydi> rafta(RafTuru tur) =>
      hepsi.where((k) => k.raf == tur).toList();

  // Bu yıl okunanlar (tarihi olmayan kayıtlar bu yıla sayılır)
  List<RafKaydi> get buYilOkunanlar {
    final yil = DateTime.now().year;
    return rafta(RafTuru.okudum)
        .where((k) => k.bitisTarihi == null || k.bitisTarihi!.year == yil)
        .toList();
  }

  // Bu yılın okuma hedefini webe kaydeder (webdeki Challenge sayfasıyla aynı).
  // Olmazsa eski hedefe döner ve gösterilecek mesajı döndürür, olursa null.
  Future<String?> hedefBelirle(int sayi) async {
    if (!girisYapildi) return null;
    final eski = _hedef;
    _hedef = sayi;
    notifyListeners();
    try {
      await ApiServisi.okumaHedefiKaydet(sayi);
      return null;
    } catch (e) {
      debugPrint('Okuma hedefi kaydedilemedi: $e');
      _hedef = eski;
      notifyListeners();
      return e is ApiHatasi ? e.mesaj : 'Could not reach the BookNest server.';
    }
  }

  // ---------------- RAF İŞLEMLERİ ----------------

  // Rafı değiştirir; "Read" rafına yeni giriyorsa bitirme tarihini yazar
  void _rafiAyarla(RafKaydi kayit, RafTuru tur) {
    if (tur == RafTuru.okudum && kayit.raf != RafTuru.okudum) {
      kayit.bitisTarihi = DateTime.now();
    } else if (tur != RafTuru.okudum) {
      kayit.bitisTarihi = null;
    }
    kayit.raf = tur;
  }

  void rafaEkle(KitapModel k, RafTuru tur) {
    if (!girisYapildi) return;
    final id = k.id;
    if (id == null) {
      // Veritabanında olmayan (eski örnek) kitap webe kaydedilemez
      sonHata = 'This book is not in the database.';
      notifyListeners();
      return;
    }

    final anahtar = _anahtar(k);
    final mevcut = _kayitlar[anahtar];

    // Geri almak gerekirse diye eski hali sakla
    final eskiRaf = mevcut?.raf;
    final eskiTarih = mevcut?.bitisTarihi;
    final eskiIlerleme = mevcut?.ilerleme;

    // Önce ekranı hemen güncelle...
    if (mevcut != null) {
      _rafiAyarla(mevcut, tur);
      if (tur == RafTuru.okudum) mevcut.ilerleme = 1;
      if (tur == RafTuru.okumakIstiyorum) mevcut.ilerleme = 0;
    } else {
      _kayitlar[anahtar] = RafKaydi(
        kitap: k,
        raf: tur,
        // Raftan çıkarılıp geri konan kitabın webdeki puanı kaybolmasın
        puan: _webPuanlari[id]?.puan ?? 0,
        ilerleme: tur == RafTuru.okudum ? 1 : 0,
        bitisTarihi: tur == RafTuru.okudum ? DateTime.now() : null,
      );
    }
    _degisti();

    // ...sonra webe gönder; olmazsa eski haline döndür
    _webeGonder(() => ApiServisi.rafaKoy(id, tur.apiKodu), () {
      if (mevcut == null) {
        _kayitlar.remove(anahtar);
      } else {
        mevcut.raf = eskiRaf!;
        mevcut.bitisTarihi = eskiTarih;
        mevcut.ilerleme = eskiIlerleme!;
      }
    });
  }

  // Kitap veritabanından silindiğinde: web kaydı zaten sildiği için
  // sadece ekrandan kaldırılır, webe istek gönderilmez
  void kitapSilindi(KitapModel k) {
    final silinen = _kayitlar.remove(_anahtar(k));
    if (k.id != null) _webPuanlari.remove(k.id);
    if (silinen != null) _degisti();
  }

  void cikar(KitapModel k) {
    final anahtar = _anahtar(k);
    final silinen = _kayitlar.remove(anahtar);
    if (silinen == null) return;
    _degisti();

    final id = k.id;
    if (id == null) return;
    _webeGonder(
      () => ApiServisi.raftanCikar(id),
      () => _kayitlar[anahtar] = silinen,
    );
  }

  // Puan verir (1-5) ya da kaldırır (0) ve webe gönderir.
  // Hemen yapılamıyorsa kullanıcıya gösterilecek mesajı döndürür, yoksa null.
  String? puanVer(KitapModel k, int puan) {
    final mevcut = kayit(k);
    if (mevcut == null) return null;
    final id = k.id;
    if (id == null) return 'This book is not in the database.';

    final web = _webPuanlari[id];
    final eskiPuan = mevcut.puan;

    if (puan == 0) {
      if (web == null) {
        mevcut.puan = 0;
        _degisti();
        return null;
      }
      // Webde puan yorumla tek kayıt: silmek yorumu, beğenileri ve
      // yanıtları da siler. Yorum varsa uygulamadan silinmez.
      if (web.yorum.trim().isNotEmpty) {
        return 'You wrote a review for this book on the website. '
            'Remove the rating there.';
      }
      mevcut.puan = 0;
      _degisti();
      _webeGonder(() async {
        await ApiServisi.puanSil(web.id);
        _webPuanlari.remove(id);
      }, () => mevcut.puan = eskiPuan);
      return null;
    }

    mevcut.puan = puan;
    _degisti();
    final yorum = web?.yorum ?? '';
    _webeGonder(() async {
      final yorumId = await ApiServisi.puanKaydet(id, puan, yorum);
      _webPuanlari[id] = _WebPuani(yorumId, puan, yorum);
    }, () => mevcut.puan = eskiPuan);
    return null;
  }

  void ilerlemeGuncelle(KitapModel k, double deger) {
    final mevcut = kayit(k);
    if (mevcut == null) return;
    // %100 olunca kitap "Read" rafına geçer (bu da webe gönderilir)
    if (deger >= 1 && mevcut.raf != RafTuru.okudum) {
      rafaEkle(k, RafTuru.okudum);
      return;
    }
    mevcut.ilerleme = deger;
    _degisti();
  }

  // ---------------- YARDIMCILAR ----------------

  // Her değişiklikten sonra: ekranı günceller, puan/ilerlemeyi telefona yazar
  void _degisti() {
    notifyListeners();
    _ekstralariKaydet();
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
      debugPrint('Raf işlemi webe gönderilemedi: $e');
      _degisti();
    }
  }

  // Okuma ilerlemesi telefonda, kitap numarasına göre saklanır
  // (puan artık webde; eski kayıtlardaki 'puan' alanı okunmaz)
  Map<String, dynamic> _ekstralariOku(SharedPreferences prefs, String email) {
    final json = prefs.getString('raf_ekstra_$email');
    if (json == null) return {};
    return jsonDecode(json) as Map<String, dynamic>;
  }

  Future<void> _ekstralariKaydet() async {
    final email = _email;
    if (email == null) return;
    final veri = <String, dynamic>{
      for (final k in _kayitlar.values)
        if (k.kitap.id != null && k.ilerleme > 0)
          '${k.kitap.id}': {'ilerleme': k.ilerleme},
    };
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('raf_ekstra_$email', jsonEncode(veri));
  }
}
