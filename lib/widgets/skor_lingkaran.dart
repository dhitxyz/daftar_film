import 'package:flutter/material.dart';

// Widget cincin skor persentase bergaya TMDB dengan warna gelap Dark Cinema
class SkorLingkaran extends StatelessWidget {
  // Skor dalam rentang 0 sampai 100 (0 berarti belum ada skor)
  final int persen;
  final double ukuran;

  const SkorLingkaran({
    super.key,
    required this.persen,
    this.ukuran = 46,
  });

  // Menentukan warna cincin berdasarkan tinggi rendahnya skor
  Color _warnaCincin() {
    if (persen <= 0) return Colors.white24;
    if (persen >= 70) return const Color(0xFF21D07A);
    if (persen >= 40) return const Color(0xFFFFC107);
    return const Color(0xFFE50914);
  }

  @override
  Widget build(BuildContext context) {
    final int nilaiAman = persen.clamp(0, 100);
    final Color warna = _warnaCincin();

    return Container(
      width: ukuran,
      height: ukuran,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0A0D),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF282834)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: nilaiAman > 0 ? nilaiAman / 100 : 0,
            strokeWidth: 3.2,
            backgroundColor: warna.withValues(alpha: 0.22),
            valueColor: AlwaysStoppedAnimation<Color>(warna),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  nilaiAman > 0 ? '$nilaiAman%' : 'NR',
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: ukuran * 0.26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
