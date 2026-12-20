import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/kitap_model.dart';
import '../models/raf_kaydi.dart';
import '../models/raf_turu.dart';
import 'api_servisi.dart';

// Uygulama boyunca tek bir tane olan raf yöneticisi.
// Raflar web API'si üzerinden ortak veritabanında (UserBooks tablosu) tutulur:
// uygulamada rafa konan kitap webdeki My Books sayfasında da görünür.
// Puan ve okuma ilerlemesi şimdilik telefonda kalır
// (puan, yorumlar adımında webe taşınacak; ilerlemenin webde karşılığı yok).
class RafYoneticisi extends ChangeNotifier {
  RafYoneticisi._();
  static final RafYoneticisi instance = RafYoneticisi._();

  final Map<String, RafKaydi> _kayitlar = {};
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
    _hedef = 0;
    sonHata = null;

    if (email != null) {
      final prefs = await SharedPreferences.getInstance();
      if (_email != email) return; // bu sırada başka kullanıcıya geçildiyse
      _hedef = int.tryParse(prefs.getString('hedef_$email') ?? '') ?? 0;
      final ekstralar = _ekstralariOku(prefs, email);

      try {
        final liste = await ApiServisi.raflariGetir();
        if (_email != email) return;
        for (final json in liste) {
          final kayit = RafKaydi.fromApi(json);
          // Telefonda tutulan puan ve ilerlemeyi kayda ekle
          final ekstra = ekstralar['${kayit.kitap.id}'];
          if (ekstra is Map) {
            kayit.puan = ekstra['puan'] as int? ?? 0;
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

  // Yıllık hedefi belirler ve kaydeder (okuma hedefi adımında webe taşınacak)
  Future<void> hedefBelirle(int sayi) async {
    final email = _email;
    if (email == null) return;
    _hedef = sayi;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('hedef_$email', '$sayi');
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

  // Puan şimdilik sadece telefonda (yorumlar adımında webe taşınacak)
  void puanVer(KitapModel k, int puan) {
    final mevcut = kayit(k);
    if (mevcut == null) return;
    mevcut.puan = puan;
    _degisti();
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

  // Puan ve ilerleme telefonda, kitap numarasına göre saklanır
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
        if (k.kitap.id != null && (k.puan > 0 || k.ilerleme > 0))
          '${k.kitap.id}': {'puan': k.puan, 'ilerleme': k.ilerleme},
    };
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('raf_ekstra_$email', jsonEncode(veri));
  }
}
