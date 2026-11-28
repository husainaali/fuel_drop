import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:visibility_detector/visibility_detector.dart';

enum EntranceMode {
  /// Start animation immediately upon build/init.
  immediate,

  /// Start animation when widget enters viewport.
  visibility,
}

/// A premium entrance animation widget featuring Fade, Slide, and optional Blur.
class EntranceFader extends StatefulWidget {
  final Widget child;

  /// Delay before animation starts once triggered.
  final Duration delay;

  /// Total duration of the animation.
  final Duration duration;

  /// Distance to slide up (pixels). Default 30.
  final double offset;

  /// Initial blur amount. Default 0 (no blur). Try 5-10 for subtle effect.
  final double blur;

  /// How to trigger the animation.
  final EntranceMode mode;

  /// Unique key for VisibilityDetector (required if mode is visibility).
  final Key? visibilityKey;

  /// Whether to start the animation (default true).
  /// If false, animation waits until this becomes true.
  final bool shouldAnimate;

  const EntranceFader({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 600),
    this.offset = 30.0,
    this.blur = 0.0,
    this.mode = EntranceMode.immediate,
    this.visibilityKey,
    this.shouldAnimate = true,
  }) : assert(
         mode == EntranceMode.immediate || visibilityKey != null,
         'visibilityKey is required when mode is visibility',
       );

  @override
  State<EntranceFader> createState() => _EntranceFaderState();
}

class _EntranceFaderState extends State<EntranceFader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _blurAnimation;

  bool _hasStarted = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);

    // Premium Ease Curve
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutQuart,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(curve);

    _slideAnimation = Tween<Offset>(
      begin: Offset(0, widget.offset),
      end: Offset.zero,
    ).animate(curve);

    if (widget.blur > 0) {
      _blurAnimation = Tween<double>(
        begin: widget.blur,
        end: 0.0,
      ).animate(curve);
    } else {
      _blurAnimation = ConstantTween(0.0).animate(curve);
    }

    if (widget.mode == EntranceMode.immediate && widget.shouldAnimate) {
      _startAnimation();
    }
  }

  @override
  void didUpdateWidget(EntranceFader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shouldAnimate && !oldWidget.shouldAnimate && !_hasStarted) {
      _startAnimation();
    }
  }

  void _startAnimation() {
    if (_hasStarted) return;
    _hasStarted = true;

    if (widget.delay == Duration.zero) {
      if (mounted) _controller.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    if (widget.shouldAnimate && !_hasStarted && info.visibleFraction > 0.1) {
      _startAnimation();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget content = FadeTransition(
      opacity: _fadeAnimation,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Transform.translate(
            offset: _slideAnimation.value,
            child: widget.blur > 0
                ? ImageFiltered(
                    imageFilter: ImageFilter.blur(
                      sigmaX: _blurAnimation.value,
                      sigmaY: _blurAnimation.value,
                    ),
                    child: child,
                  )
                : child,
          );
        },
        child: widget.child,
      ),
    );

    if (widget.mode == EntranceMode.visibility) {
      return VisibilityDetector(
        key: widget.visibilityKey!,
        onVisibilityChanged: _onVisibilityChanged,
        child: content,
      );
    }

    return content;
  }
}
