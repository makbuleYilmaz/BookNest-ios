import 'package:flutter/material.dart';

import '../core/sabitler.dart';
import '../services/api_servisi.dart';
import '../services/favori_yoneticisi.dart';
import '../services/raf_yoneticisi.dart';
import 'admin_paneli_sayfasi.dart';
import 'favoriler_sayfasi.dart';
import 'my_ratings_page.dart';
import 'reading_goal_page.dart';
import 'reading_stats_page.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(0, 0, 0, 12),
          child: Text(
            'More',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
        ),
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          // Favoriler veya raflar değişince alt yazılar güncellenir
          child: ListenableBuilder(
            listenable: Listenable.merge([
              FavoriYoneticisi.instance,
              RafYoneticisi.instance,
            ]),
            builder: (context, _) {
              final sayi = FavoriYoneticisi.instance.sayi;
              final raflar = RafYoneticisi.instance;
              final puanSayisi = raflar.hepsi.where((k) => k.puan > 0).length;
              final okunan = raflar.buYilOkunanlar.length;
              final yil = DateTime.now().year;

              return Column(
                children: [
                  _satir(
                    context,
                    ikon: Icons.favorite,
                    baslik: 'My Favorites',
                    altYazi: sayi == 1 ? '1 book' : '$sayi books',
                    sayfa: const FavorilerSayfasi(),
                  ),
                  const Divider(height: 1),
                  _satir(
                    context,
                    ikon: Icons.flag_outlined,
                    baslik: 'Reading Goal',
                    altYazi: raflar.hedef == 0
                        ? 'Set a yearly reading goal'
                        : '$okunan / ${raflar.hedef} books in $yil',
                    sayfa: const ReadingGoalPage(),
                  ),
                  const Divider(height: 1),
                  _satir(
                    context,
                    ikon: Icons.bar_chart,
                    baslik: 'Reading Stats',
                    altYazi: 'Your reading at a glance',
                    sayfa: const ReadingStatsPage(),
                  ),
                  const Divider(height: 1),
                  _satir(
                    context,
                    ikon: Icons.star_outline,
                    baslik: 'My Ratings',
                    altYazi: puanSayisi == 1
                        ? '1 book rated'
                        : '$puanSayisi books rated',
                    sayfa: const MyRatingsPage(),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        // ---- ADMIN PANEL ----
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            leading: const Icon(
              Icons.admin_panel_settings_outlined,
              color: kAnaRenk,
            ),
            title: const Text('Admin Panel'),
            subtitle: const Text('Manage books and lists'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _adminGirisi(context),
          ),
        ),
      ],
    );
  }

  // Admin hesabıyla giriş yapılmışsa ya da şifre bu oturumda zaten
  // girildiyse panel doğrudan açılır; değilse webdeki admin şifresi sorulur.
  Future<void> _adminGirisi(BuildContext context) async {
    if (!ApiServisi.adminMi.value && ApiServisi.adminToken == null) {
      final dogru = await showDialog<bool>(
        context: context,
        builder: (_) => const _AdminGirisDialog(),
      );
      if (dogru != true || !context.mounted) return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminPaneliSayfasi()),
    );
  }

  Widget _satir(
    BuildContext context, {
    required IconData ikon,
    required String baslik,
    required String altYazi,
    required Widget sayfa,
  }) {
    return ListTile(
      leading: Icon(ikon, color: kAnaRenk),
      title: Text(baslik),
      subtitle: Text(altYazi),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => sayfa));
      },
    );
  }
}

// Admin şifresini soran pencere. Şifre webdeki "admin" hesabıyla kontrol edilir
// (uygulamanın içinde şifre yok). Doğruysa true ile kapanır.
class _AdminGirisDialog extends StatefulWidget {
  const _AdminGirisDialog();

  @override
  State<_AdminGirisDialog> createState() => _AdminGirisDialogState();
}

class _AdminGirisDialogState extends State<_AdminGirisDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _kontrolEdiliyor = false;
  String? _hata;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _kontrolEt() async {
    if (_kontrolEdiliyor || _controller.text.isEmpty) return;
    setState(() {
      _kontrolEdiliyor = true;
      _hata = null;
    });
    try {
      final dogru = await ApiServisi.adminSifresiniDogrula(_controller.text);
      if (!mounted) return;
      if (dogru) {
        Navigator.pop(context, true);
        return;
      }
      setState(() => _hata = 'Wrong admin password');
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _hata = e is ApiHatasi
            ? e.mesaj
            : 'Could not reach the BookNest server.',
      );
    }
    if (mounted) setState(() => _kontrolEdiliyor = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Admin Login'),
      content: TextField(
        controller: _controller,
        obscureText: true,
        autofocus: true,
        decoration: InputDecoration(
          labelText: 'Admin password (same as the website)',
          errorText: _hata,
        ),
        onSubmitted: (_) => _kontrolEt(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: kAnaRenk),
          onPressed: _kontrolEdiliyor ? null : _kontrolEt,
          child: _kontrolEdiliyor
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Log In', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
