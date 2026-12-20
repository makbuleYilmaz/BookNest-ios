import 'package:flutter/material.dart';

// Okuma rafları. Webdeki rafların aynısı (Models/Raflar.cs).
enum RafTuru { okumakIstiyorum, suAnOkuyorum, okudum, yarimBiraktim }

extension RafTuruEtiket on RafTuru {
  String get etiket {
    switch (this) {
      case RafTuru.okumakIstiyorum:
        return 'Want to Read';
      case RafTuru.suAnOkuyorum:
        return 'Currently Reading';
      case RafTuru.okudum:
        return 'Read';
      case RafTuru.yarimBiraktim:
        return 'Did Not Finish';
    }
  }

  String get kisaEtiket {
    switch (this) {
      case RafTuru.okumakIstiyorum:
        return 'Want to Read';
      case RafTuru.suAnOkuyorum:
        return 'Reading';
      case RafTuru.okudum:
        return 'Read';
      case RafTuru.yarimBiraktim:
        return 'Did Not Finish';
    }
  }

  IconData get ikon {
    switch (this) {
      case RafTuru.okumakIstiyorum:
        return Icons.bookmark_add_outlined;
      case RafTuru.suAnOkuyorum:
        return Icons.auto_stories_outlined;
      case RafTuru.okudum:
        return Icons.check_circle_outline;
      case RafTuru.yarimBiraktim:
        return Icons.do_not_disturb_on_outlined;
    }
  }

  // Veritabanında (UserBooks.Status) bu raf için yazılan kod
  String get apiKodu {
    switch (this) {
      case RafTuru.okumakIstiyorum:
        return 'WantToRead';
      case RafTuru.suAnOkuyorum:
        return 'CurrentlyReading';
      case RafTuru.okudum:
        return 'Read';
      case RafTuru.yarimBiraktim:
        return 'DidNotFinish';
    }
  }
}

// Webden gelen raf kodunu ('Read' gibi) uygulamadaki rafa çevirir
RafTuru rafTuruApiKodundan(String kod) => RafTuru.values.firstWhere(
  (t) => t.apiKodu == kod,
  orElse: () => RafTuru.okumakIstiyorum,
);
