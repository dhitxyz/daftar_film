import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'daftar_film_page.dart';

// Halaman splash bergaya Dark Cinema dengan animasi clapperboard membuka lalu menutup ("clap")
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  // 1. Muncul awal (fade & scale masuk)
  late final Animation<double> _fadeMasuk;
  late final Animation<double> _skalaMasuk;
  // 2. Sudut engsel papan atas clapperboard (terbuka -> menutup cepat)
  late final Animation<double> _sudutKlaper;
  // 3. Efek hentakan kecil saat papan menutup
  late final Animation<double> _skalaHentak;
  // 4. Transisi zoom-in keluar ala Netflix menuju halaman utama
  late final Animation<double> _skalaKeluar;
  late final Animation<double> _fadeKeluar;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );

    _fadeMasuk = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.22, curve: Curves.easeOut),
    );
    _skalaMasuk = Tween<double>(begin: 0.78, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.24, curve: Curves.easeOutCubic),
      ),
    );

    // Papan atas mulai terbuka (-30°), sedikit terangkat (-36°), lalu menutup tegas ke 0°
    _sudutKlaper = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: -0.52, end: -0.64)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -0.64, end: 0.0)
            .chain(CurveTween(curve: Curves.easeInQuart)),
        weight: 22,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(0.0),
        weight: 50,
      ),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.16, 0.56),
      ),
    );

    // Pantulan ringan sesaat setelah papan menutup
    _skalaHentak = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.93)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.93, end: 1.04)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.04, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 35,
      ),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.36, 0.54),
      ),
    );

    // Zoom-in & fade out halus di akhir seperti transisi pembuka streaming
    _skalaKeluar = Tween<double>(begin: 1.0, end: 1.32).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.84, 1.0, curve: Curves.easeInCubic),
      ),
    );
    _fadeKeluar = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.86, 1.0, curve: Curves.easeIn),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        _masukHalamanUtama();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _masukHalamanUtama() {
    Navigator.pushReplacement(
      context,
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (context, animation, secondaryAnimation) =>
            const DaftarFilmPage(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0D),
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final double opasitasTotal =
                (_fadeMasuk.value * _fadeKeluar.value).clamp(0.0, 1.0);
            final double skalaTotal =
                _skalaMasuk.value * _skalaHentak.value * _skalaKeluar.value;

            return Opacity(
              opacity: opasitasTotal,
              child: Transform.scale(
                scale: skalaTotal,
                child: SizedBox(
                  width: 112,
                  height: 112,
                  child: CustomPaint(
                    size: const Size(112, 112),
                    painter: _ClapperboardPainter(
                      sudutAtas: _sudutKlaper.value,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// Melukis ikon clapperboard vektor dengan lengan atas berengsel yang dapat membuka & menutup
class _ClapperboardPainter extends CustomPainter {
  final double sudutAtas;

  const _ClapperboardPainter({required this.sudutAtas});

  @override
  void paint(Canvas canvas, Size size) {
    const Color merahUtama = Color(0xFFE50914);
    const Color merahGelap = Color(0xFFB80710);

    final double w = size.width;
    final double h = size.height;

    final double tinggiAtas = h * 0.23;
    final double yEngsel = h * 0.32;
    final double tinggiBadan = h * 0.56;
    final double radius = w * 0.11;

    // 1. Badan utama clapperboard (bagian bawah)
    final RRect badanRRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.08, yEngsel, w * 0.84, tinggiBadan),
      bottomLeft: Radius.circular(radius),
      bottomRight: Radius.circular(radius),
      topLeft: const Radius.circular(3),
      topRight: const Radius.circular(3),
    );

    final Paint catBadan = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [merahUtama, merahGelap],
      ).createShader(badanRRect.outerRect);
    canvas.drawRRect(badanRRect, catBadan);

    // 2. Simbol segitiga Play putih di tengah badan clapperboard
    final double pusatX = w * 0.52;
    final double pusatY = yEngsel + tinggiBadan * 0.52;
    final double ukuranPlay = w * 0.16;
    final Path pathPlay = Path()
      ..moveTo(pusatX - ukuranPlay * 0.72, pusatY - ukuranPlay * 0.85)
      ..lineTo(pusatX + ukuranPlay * 0.92, pusatY)
      ..lineTo(pusatX - ukuranPlay * 0.72, pusatY + ukuranPlay * 0.85)
      ..close();
    canvas.drawPath(pathPlay, Paint()..color = Colors.white);

    // 3. Lengan atas clapperboard berengsel di kiri bawah (berputar membuka/menutup)
    canvas.save();
    canvas.translate(w * 0.08, yEngsel - 2);
    canvas.rotate(sudutAtas);

    final Rect rectAtas = Rect.fromLTWH(0, -tinggiAtas, w * 0.84, tinggiAtas);
    final RRect rRectAtas = RRect.fromRectAndCorners(
      rectAtas,
      topLeft: Radius.circular(radius * 0.75),
      topRight: Radius.circular(radius * 0.75),
      bottomLeft: const Radius.circular(3),
      bottomRight: const Radius.circular(3),
    );

    canvas.save();
    canvas.clipRRect(rRectAtas);

    // Latar merah lengan atas
    canvas.drawRect(rectAtas, Paint()..color = merahUtama);

    // Garis-garis miring putih khas papan clapperboard
    final Paint catGaris = Paint()..color = Colors.white;
    final double lebarStrip = w * 0.12;
    final double jarakStrip = w * 0.24;
    for (double x = -tinggiAtas; x < rectAtas.width + tinggiAtas; x += jarakStrip) {
      final Path strip = Path()
        ..moveTo(x + lebarStrip * 0.45, -tinggiAtas)
        ..lineTo(x + lebarStrip * 1.45, -tinggiAtas)
        ..lineTo(x + lebarStrip * 0.9, 0)
        ..lineTo(x - lebarStrip * 0.1, 0)
        ..close();
      canvas.drawPath(strip, catGaris);
    }
    canvas.restore();

    // Titik engsel kecil di pojok kiri bawah lengan atas
    canvas.drawCircle(
      Offset(w * 0.055, -tinggiAtas * 0.28),
      math.max(2.2, w * 0.022),
      Paint()..color = const Color(0xFF0A0A0D),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ClapperboardPainter oldDelegate) {
    return oldDelegate.sudutAtas != sudutAtas;
  }
}
