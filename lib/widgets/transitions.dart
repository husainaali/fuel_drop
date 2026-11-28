import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Page for the router's Navigator: the incoming screen fades in out of a blur
/// while growing slightly, and the screen underneath recedes (scale + blur), so
/// pages move in depth rather than one simply fading over a static one.
/// Based on BlurFadePageRoute from mullak_plus_app.
class BlurFadePage<T> extends Page<T> {
  const BlurFadePage({required this.child, super.key, super.name});
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => BlurFadeRoute<T>(page: this);
}

class BlurFadeRoute<T> extends PageRoute<T> {
  BlurFadeRoute({required BlurFadePage<T> page}) : super(settings: page);

  BlurFadePage<T> get _page => settings as BlurFadePage<T>;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 320);

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      _page.child;

  @override
  Widget buildTransitions(
      BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final enter = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final leave = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic);
    Widget page = AnimatedBuilder(
      animation: Listenable.merge([enter, leave]),
      child: child,
      builder: (context, child) {
        final blur = (1 - enter.value) * 10 + leave.value * 4;
        final scale = (0.96 + 0.04 * enter.value) * (1 - 0.03 * leave.value);
        Widget c = Transform.scale(scale: scale, child: child);
        // Skip the filter layer once settled — a zero-sigma blur still costs a pass.
        if (blur > 0.05) c = ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: c);
        return Opacity(opacity: enter.value, child: c);
      },
    );
    // A custom transition loses Cupertino's swipe-back, so add an edge swipe on iOS.
    if (defaultTargetPlatform == TargetPlatform.iOS && !isFirst) page = _EdgeSwipeBack(route: this, child: page);
    return page;
  }
}

class _EdgeSwipeBack extends StatefulWidget {
  const _EdgeSwipeBack({required this.route, required this.child});
  final ModalRoute<dynamic> route;
  final Widget child;

  @override
  State<_EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<_EdgeSwipeBack> {
  double _dx = 0;

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: 20,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) => _dx = 0,
            onHorizontalDragUpdate: (d) => _dx += d.delta.dx,
            onHorizontalDragEnd: (d) {
              if (widget.route.isCurrent && (_dx > 80 || (d.primaryVelocity ?? 0) > 600)) {
                Navigator.of(context).maybePop();
              }
            },
          ),
        ),
      ]);
}
