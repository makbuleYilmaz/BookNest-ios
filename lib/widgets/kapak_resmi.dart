import 'package:flutter/material.dart';

// Kitap kapak resmi (bulunamazsa gri kutu gösterir).
// Elle eklenen kitaplar: assets/images/... dosyası
// Veritabanından gelen kitaplar: internet adresi (Google Books)
Widget kapakResmi(String yol, {double? genislik, double? yukseklik}) {
  Widget griKutu(BuildContext context, Object error, StackTrace? stackTrace) {
    return Container(
      width: genislik,
      height: yukseklik,
      color: Colors.grey.shade300,
      child: const Center(child: Icon(Icons.broken_image, color: Colors.grey)),
    );
  }

  if (yol.startsWith('http')) {
    return Image.network(
      yol,
      width: genislik,
      height: yukseklik,
      fit: BoxFit.cover,
      errorBuilder: griKutu,
    );
  }

  return Image.asset(
    yol,
    width: genislik,
    height: yukseklik,
    fit: BoxFit.cover,
    errorBuilder: griKutu,
  );
}
