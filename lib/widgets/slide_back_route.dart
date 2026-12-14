import 'package:flutter/cupertino.dart';

// Route kustom berbasis CupertinoPageRoute agar geser kanan dari area mana saja
// di layar tetap menampilkan halaman sebelumnya secara nyata di belakang (parallax)
class SlideBackPageRoute<T> extends CupertinoPageRoute<T> {
  bool _sedangMenggeser = false;

  SlideBackPageRoute({
    required super.builder,
    super.settings,
  });

  @override
  bool get popGestureEnabled => false;

  void _mulaiGeser() {
    final NavigatorState? nav = navigator;
    final AnimationController? ctrl = controller;
    if (nav == null || ctrl == null || !isCurrent || isFirst) return;
    if (nav.userGestureInProgress) return;
    _sedangMenggeser = true;
    nav.didStartUserGesture();
  }

  void _updateGeser(BuildContext context, DragUpdateDetails details) {
    final AnimationController? ctrl = controller;
    if (ctrl == null || !isCurrent || isFirst) return;

    // Hanya mulai gestur jika pengguna menggeser ke kanan (dx > 0)
    if (!_sedangMenggeser) {
      if (details.delta.dx <= 0) return;
      _mulaiGeser();
      if (!_sedangMenggeser) return;
    }

    final double lebarLayar = MediaQuery.of(context).size.width;
    if (lebarLayar <= 0) return;
    ctrl.value = (ctrl.value - (details.delta.dx / lebarLayar)).clamp(0.0, 1.0);
  }

  void _selesaiGeser(DragEndDetails details) {
    if (!_sedangMenggeser) return;
    _sedangMenggeser = false;

    final NavigatorState? nav = navigator;
    final AnimationController? ctrl = controller;
    if (nav == null || ctrl == null) return;

    final double kecepatanX = details.primaryVelocity ?? 0;
    final bool cukupUntukKembali =
        kecepatanX > 320 || (ctrl.value < 0.72 && kecepatanX >= -100);

    if (cukupUntukKembali) {
      FocusManager.instance.primaryFocus?.unfocus();
      nav.pop();
      nav.didStopUserGesture();
    } else {
      ctrl
          .animateTo(
            1.0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
        if (nav.userGestureInProgress) {
          nav.didStopUserGesture();
        }
      });
    }
  }

  void _batalGeser() {
    if (!_sedangMenggeser) return;
    _sedangMenggeser = false;

    final NavigatorState? nav = navigator;
    final AnimationController? ctrl = controller;
    if (nav == null || ctrl == null) return;

    ctrl
        .animateTo(
          1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
      if (nav.userGestureInProgress) {
        nav.didStopUserGesture();
      }
    });
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final Widget transisi = super.buildTransitions(
      context,
      animation,
      secondaryAnimation,
      child,
    );

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (details) => _updateGeser(context, details),
      onHorizontalDragEnd: _selesaiGeser,
      onHorizontalDragCancel: _batalGeser,
      child: transisi,
    );
  }
}
