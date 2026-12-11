// Giriş yapınca web API'sinin verdiği bilgiler.
// Token: kişiye özel isteklerde (raflar, favoriler...) kullanılan giriş anahtarı.
class OturumModel {
  final String token;
  final String kullaniciAdi;
  final String email;
  final bool adminMi;
  final DateTime? bitis; // token'ın geçerlilik süresi (7 gün)

  const OturumModel({
    required this.token,
    required this.kullaniciAdi,
    required this.email,
    required this.adminMi,
    this.bitis,
  });

  // Token'ın süresi dolduysa yeniden giriş gerekir
  bool get suresiDoldu => bitis != null && DateTime.now().isAfter(bitis!);

  // POST /api/auth/login ve /register cevabından
  factory OturumModel.fromApi(Map<String, dynamic> json) => OturumModel(
    token: json['token'] as String,
    kullaniciAdi: json['userName'] as String? ?? '',
    email: json['email'] as String? ?? '',
    adminMi: json['isAdmin'] == true,
    bitis: DateTime.tryParse(json['expiresAt'] as String? ?? ''),
  );

  // Telefonun hafızasına kaydetmek / geri okumak için
  Map<String, dynamic> toJson() => {
    'token': token,
    'kullaniciAdi': kullaniciAdi,
    'email': email,
    'adminMi': adminMi,
    'bitis': bitis?.toIso8601String(),
  };

  factory OturumModel.fromJson(Map<String, dynamic> json) => OturumModel(
    token: json['token'] as String,
    kullaniciAdi: json['kullaniciAdi'] as String? ?? '',
    email: json['email'] as String? ?? '',
    adminMi: json['adminMi'] == true,
    bitis: DateTime.tryParse(json['bitis'] as String? ?? ''),
  );
}
