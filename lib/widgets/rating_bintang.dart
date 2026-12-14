import 'package:flutter/material.dart';

// Widget 5 ikon bintang untuk menampilkan atau memilih rating 1-5 (0 = belum dinilai)
class RatingBintang extends StatelessWidget {
  final int rating;
  final ValueChanged<int>? onChanged;
  final bool readOnly;
  final double ukuran;

  const RatingBintang({
    super.key,
    required this.rating,
    this.onChanged,
    this.readOnly = false,
    this.ukuran = 28,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final int nilaiBintang = index + 1;
        final bool terisi = nilaiBintang <= rating;

        final Widget ikon = Icon(
          terisi ? Icons.star : Icons.star_border,
          color: terisi ? Colors.amber : Colors.grey,
          size: ukuran,
        );

        // Mode readOnly hanya menampilkan ikon tanpa menangkap sentuhan
        if (readOnly) {
          return Padding(
            padding: const EdgeInsets.only(right: 2),
            child: ikon,
          );
        }

        // Mode interaktif: menekan bintang yang sama mengembalikan rating ke 0
        return IconButton(
          onPressed: () {
            final int ratingBaru = nilaiBintang == rating ? 0 : nilaiBintang;
            onChanged?.call(ratingBaru);
          },
          icon: ikon,
          tooltip: 'Rating $nilaiBintang',
          visualDensity: VisualDensity.compact,
        );
      }),
    );
  }
}
