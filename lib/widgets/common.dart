import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../router.dart';
import '../theme.dart';

/// Stroke icons from the design files (24×24 viewBox path data).
class Ic {
  static const back = 'M15 6l-6 6 6 6';
  static const eye = '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>';
  static const eyeOff =
      'M3 3l18 18M10.6 5.1A10 10 0 0 1 12 5c6 0 10 7 10 7a17 17 0 0 1-3.2 4M6.6 6.6C3.8 8.4 2 12 2 12s4 7 10 7a9.7 9.7 0 0 0 4.4-1M9.9 9.9a3 3 0 0 0 4.2 4.2';
  static const chevron = 'M9 6l6 6-6 6';
  static const arrow = 'M5 12h14M13 6l6 6-6 6';
  static const bolt = 'M13 2L4 14h7l-1 8 9-12h-7z';
  static const calendar = '<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/>';
  static const bell = 'M6 16V11a6 6 0 1 1 12 0v5l2 2H4zM10 21h4';
  static const home = 'M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z';
  static const drop = 'M12 3c3 4 6 7 6 11a6 6 0 0 1-12 0c0-4 3-7 6-11z';
  static const grid =
      '<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/><rect x="14" y="14" width="7" height="7" rx="2"/>';
  static const pin = 'M12 21s-7-6-7-12a7 7 0 0 1 14 0c0 6-7 12-7 12z<circle cx="12" cy="9" r="2.5"/>';
  static const nfc = 'M6 8a8 8 0 0 1 0 8M9.5 6a12 12 0 0 1 0 12M13 4a16 16 0 0 1 0 16';
  static const phone = 'M5 4h4l2 5-3 2a11 11 0 0 0 5 5l2-3 5 2v4a2 2 0 0 1-2 2A17 17 0 0 1 3 6a2 2 0 0 1 2-2z';
  static const message = 'M4 5h16v11H9l-5 4z';
  static const navigate = 'M3 11l18-8-8 18-2-8z';
  static const monitor = '<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>';
  static const camera = '<rect x="3" y="6" width="18" height="14" rx="3"/><circle cx="12" cy="13" r="3.5"/><path d="M8 6l2-3h4l2 3"/>';
  static const tick = 'M5 12l5 5 9-10';
  static const plus = 'M12 5v14M5 12h14';
  static const truck =
      '<rect x="2" y="7" width="12" height="9" rx="3"/><path d="M14 10h4l3 3v3h-7"/><circle cx="6" cy="18" r="2"/><circle cx="17" cy="18" r="2"/>';
  static const building = 'M3 21V8l6-4 6 4v13M15 12h6v9M7 11h4M7 15h4M3 21h18';
  static const office = '<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M8 21h8M12 17v4M7 13l3-3 3 2 4-4"/>';
  static const kanban =
      '<rect x="3" y="4" width="5" height="16" rx="1.5"/><rect x="10" y="4" width="5" height="10" rx="1.5"/><rect x="17" y="4" width="4" height="13" rx="1.5"/>';
  static const ledger = 'M4 4h16v16H4zM4 9h16M9 9v11';
  static const download = 'M12 4v11M7 10l5 5 5-5M5 20h14';
  static const user = '<path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/>';
  static const lock = '<rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>';
  static const shield = 'M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z';
  static const info = '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>';
  static const trash = 'M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3';
  static const logout = 'M15 4h4a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1h-4M10 17l-5-5 5-5M5 12h11';

  static const kinds = {
    'vehicle': 'M3 13l2-5h14l2 5v5H3zM7 18v2M17 18v2M6 14h2M16 14h2',
    'boat': 'M3 17l2 3h14l2-3zM6 17V9l6-5v13M12 8l6 9',
    'generator': 'M3 7h18v12H3zM7 7V4h10v3M13 10l-3 4h4l-3 4',
    'machine': 'M3 18h10v-6H7l-4 4zM13 15h4l3-7M9 12V8h4M5 20a2 2 0 1 0 0-.1M11 20a2 2 0 1 0 0-.1',
    'tank': 'M5 6c0-2 14-2 14 0v12c0 2-14 2-14 0zM5 6c0 2 14 2 14 0M5 12c0 2 14 2 14 0',
    'other': 'M12 5v14M5 12h14',
  };
}

class FdIcon extends StatelessWidget {
  const FdIcon(this.data, {super.key, this.size = 20, this.color, this.stroke = 1.8});
  final String data;
  final double size;
  final Color? color;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? FD.navy;
    final body = data.startsWith('<') ? data : _wrap(data);
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" '
        'stroke-width="$stroke" stroke-linecap="round" stroke-linejoin="round">$body</svg>';
    return SvgPicture.string(svg, width: size, height: size, colorFilter: ColorFilter.mode(c, BlendMode.srcIn));
  }

  // Path data may carry trailing elements (e.g. pin + circle).
  static String _wrap(String d) {
    final i = d.indexOf('<');
    return i < 0 ? '<path d="$d"/>' : '<path d="${d.substring(0, i)}"/>${d.substring(i)}';
  }
}

/// Location-pin-becomes-hose mark. [window] colours the nozzle trigger window.
/// Calligraphy logo (assets/brand/logo_source.svg): stroke width and path data.
/// Index 3 is the pump gauge, tinted with [FdLogo.window] when given.
const _logoPaths = [
  (19.6, 'M 347.1 778.3 C 347.1 778.3 115.1 843.1 89.8 730.5 C 55.7 578.8 461.1 538.3 541.7 420.0 C 603.0 330.2 566.0 244.0 495.9 213.8 C 422.0 182.0 312.8 211.5 302.5 330.3 C 294.9 418.1 422.8 629.4 576.7 722.0 C 699.5 795.9 845.6 762.9 866.3 610.4'),
  (19.1, 'M 239.0 522.0 C 122.7 345.2 195.5 88.6 416.4 79.1 C 699.6 66.9 737.7 361.1 639.3 524.7 C 540.9 688.3 433.5 777.8 433.5 777.8 C 433.5 777.8 306.4 623.4 270.6 573.2'),
  (18.2, 'M 1016.3 388.7 C 1016.3 388.7 985.2 368.3 961.4 362.5 C 930.9 355.1 897.6 374.1 895.7 399.3 C 892.0 450.3 899.7 572.7 899.7 572.7 C 899.7 572.7 870.4 615.3 836.2 576.2 C 831.8 524.0 835.7 412.9 835.7 412.9 C 835.7 412.9 810.6 389.3 802.7 368.9 C 798.5 358.0 825.5 281.3 837.3 250.7 C 848.5 221.9 894.0 257.4 917.0 199.0 C 963.3 198.9 990.9 237.0 994.2 242.7 C 997.6 248.4 961.9 279.4 982.1 291.6 C 1019.9 314.6 1016.3 388.7 1016.3 388.7 Z'),
  (15.1, 'M 910.1 542.9 C 910.1 542.9 985.1 542.9 985.1 542.9 C 985.1 542.9 1009.0 544.9 1013.5 515.7 C 1018.0 486.6 1014.3 393.4 1014.3 393.4 C 1014.3 393.4 975.4 373.4 975.4 373.4 C 975.4 373.4 943.0 397.3 938.5 417.8 C 934.0 438.2 969.2 501.3 969.2 501.3'),
  (15.8, 'M 942.4 202.8 C 942.4 202.8 983.5 123.2 1000.3 109.3 C 1017.1 95.4 1100.6 55.5 1109.6 58.3 C 1118.5 61.2 1125.6 100.4 1118.2 108.8 C 1110.9 117.2 1052.1 135.0 1036.0 147.6 C 1020.0 160.2 982.7 226.1 982.7 226.1 C 982.7 226.1 942.4 202.8 942.4 202.8 Z'),
];

class FdLogo extends StatelessWidget {
  const FdLogo({super.key, this.width = 56, this.color = FD.navy, this.window});
  final double width;
  final Color color;
  final Color? window;

  String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  Widget build(BuildContext context) {
    // The artwork's strokes are ~1.6% of its width: thicken them at small sizes
    // so the line never renders thinner than ~1.6 logical px.
    final boost = (1.6 / (17 * width / _vbW)).clamp(1.0, 3.0);
    final paths = [
      for (final (i, (w, d)) in _logoPaths.indexed)
        '<path d="$d" stroke-width="${(w * boost).toStringAsFixed(1)}" '
            'stroke="${_hex(i == 3 && window != null ? window! : color)}"/>'
    ].join();
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="60 40 $_vbW $_vbH" fill="none" '
        'stroke-linecap="round" stroke-linejoin="round" opacity="${color.a}">$paths</svg>';
    return SvgPicture.string(svg, width: width, height: width * _vbH / _vbW);
  }
}

const double _vbW = 1080, _vbH = 770;

/// 44×44 rounded square icon button (back, notifications…).
class SquareButton extends StatelessWidget {
  const SquareButton({
    super.key,
    required this.icon,
    this.onTap,
    this.label,
    this.dark = false,
    this.filled = false,
  });
  final String icon;
  final VoidCallback? onTap;
  final String? label;
  final bool dark;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? (dark ? FD.navy : FD.paper) : (dark ? FD.paper : FD.navy);
    final bg = filled ? (dark ? FD.paper : FD.navy) : (dark ? Colors.transparent : FD.card);
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: filled ? BorderSide.none : BorderSide(color: dark ? FD.nightLine : FD.line, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap ?? () => Navigator.maybePop(context),
          child: SizedBox(width: 44, height: 44, child: Center(child: FdIcon(icon, color: fg, stroke: 2))),
        ),
      ),
    );
  }
}

enum BtnKind { amber, navy, outline, outlineDark, paper, ghostDark }

class FdButton extends StatelessWidget {
  const FdButton(
    this.text, {
    super.key,
    this.onTap,
    this.kind = BtnKind.amber,
    this.height = 56,
    this.icon,
    this.trailingIcon,
    this.busy = false,
    this.radius = 18,
    this.fontSize = 16,
  });
  final String text;
  final VoidCallback? onTap;
  final BtnKind kind;
  final double height;
  final String? icon;
  final String? trailingIcon;
  final bool busy;
  final double radius;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    final (Color bg, Color fg, BorderSide side) = switch (kind) {
      BtnKind.amber => (FD.amber, FD.navy, BorderSide.none),
      BtnKind.navy => (FD.navy, FD.paper, BorderSide.none),
      BtnKind.paper => (FD.paper, FD.navy, BorderSide.none),
      BtnKind.outline => (FD.card, FD.navy, const BorderSide(color: FD.line, width: 1.5)),
      BtnKind.outlineDark => (Colors.transparent, FD.paper, const BorderSide(color: FD.navyBorder, width: 1.5)),
      BtnKind.ghostDark => (FD.navy, FD.nightMuted, const BorderSide(color: FD.nightLine, width: 1.5)),
    };
    return Opacity(
      opacity: disabled && kind != BtnKind.ghostDark ? 0.5 : 1,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: side),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: busy ? null : onTap,
          child: SizedBox(
            height: height,
            child: Center(
              child: busy
                  ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: fg))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (icon != null) ...[FdIcon(icon!, size: 18, color: fg, stroke: 2), const SizedBox(width: 8)],
                      Flexible(
                        child: Text(text,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: FD.ui(fontSize, color: fg, weight: FontWeight.w800)),
                      ),
                      if (trailingIcon != null) ...[
                        const SizedBox(width: 10),
                        FdIcon(trailingIcon!, size: 20, color: fg, stroke: 2.2)
                      ],
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.bg = FD.navy, this.fg = FD.paper, this.border, this.size = 10});
  final String text;
  final Color bg, fg;
  final Color? border;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: border == null ? null : Border.all(color: border!, width: 1.5),
        ),
        child: Text(text, style: FD.mono(size, color: fg, weight: FontWeight.w700)),
      );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing, this.dark = false});
  final String text;
  final Widget? trailing;
  final bool dark;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: Text(text.toUpperCase(), style: FD.label(color: dark ? FD.nightMuted : FD.muted))),
          if (trailing != null) trailing!,
        ],
      );
}

/// Vertical tube tank gauge (14×52 in the design).
class TubeGauge extends StatelessWidget {
  const TubeGauge(this.pct, {super.key, this.width = 14, this.height = 52});
  final double pct;
  final double width, height;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: FD.sand,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: FD.navy, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.bottomCenter,
        child: FractionallySizedBox(
          heightFactor: (pct / 100).clamp(0, 1),
          widthFactor: 1,
          child: ColoredBox(color: pct < 25 ? FD.amber : FD.teal),
        ),
      );
}

/// Horizontal bar gauge (tanker compartments, ledger rows).
class BarGauge extends StatelessWidget {
  const BarGauge(this.pct, {super.key, this.color = FD.navy, this.track = FD.sand, this.height = 10, this.border});
  final double pct;
  final Color color, track;
  final double height;
  final Color? border;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        decoration: BoxDecoration(
          color: track,
          borderRadius: BorderRadius.circular(height / 2),
          border: border == null ? null : Border.all(color: border!, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: (pct / 100).clamp(0, 1),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.horizontal(right: Radius.circular(height / 2))),
          ),
        ),
      );
}

class DashedLine extends StatelessWidget {
  const DashedLine({super.key, this.color = const Color(0xFFC9C3B5), this.dash = 6, this.gap = 5, this.thickness = 2});
  final Color color;
  final double dash, gap, thickness;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(double.infinity, thickness), painter: _DashPainter(color, dash, gap, thickness));
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, this.dash, this.gap, this.thickness);
  final Color color;
  final double dash, gap, thickness;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = thickness;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(Offset(x, size.height / 2), Offset(math.min(x + dash, size.width), size.height / 2), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// The dotted "hose" line under the welcome screen.
class DottedHose extends StatelessWidget {
  const DottedHose({super.key, this.color = FD.navy});
  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 70, width: double.infinity, child: CustomPaint(painter: _HosePainter(color)));
}

class _HosePainter extends CustomPainter {
  _HosePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 390, sy = size.height / 70;
    final path = Path()
      ..moveTo(-10 * sx, 40 * sy)
      ..cubicTo(60 * sx, 70 * sy, 120 * sx, 10 * sy, 200 * sx, 34 * sy)
      ..cubicTo(280 * sx, 58 * sy, 330 * sx, 64 * sy, 400 * sx, 20 * sy);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10) {
        canvas.drawCircle(m.getTangentForOffset(d)!.position, 1.5, p);
      }
    }
  }

  @override
  bool shouldRepaint(_HosePainter old) => false;
}

/// Circular pump-dial meter: 270° arc, amber progress.
class PumpDial extends StatelessWidget {
  const PumpDial({super.key, required this.value, required this.target, this.size = 300, required this.child});
  final double value, target, size;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: target <= 0 ? 0 : (value / target).clamp(0, 1)),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (_, f, _) => CustomPaint(size: Size.square(size), painter: _DialPainter(f)),
          ),
          child,
        ]),
      );
}

class _DialPainter extends CustomPainter {
  _DialPainter(this.f);
  final double f;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 300;
    final c = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: c, radius: 126 * s);
    const start = 135 * math.pi / 180, sweep = 270 * math.pi / 180;
    final track = Paint()
      ..color = FD.nightTrack
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, start, sweep, false, track);
    if (f > 0) canvas.drawArc(rect, start, sweep * f, false, track..color = FD.amber);
    final tick = Paint()
      ..color = FD.nightLine
      ..strokeWidth = 2 * s;
    canvas.drawLine(Offset(150 * s, 6 * s), Offset(150 * s, 20 * s), tick);
    canvas.drawLine(Offset(44 * s, 66 * s), Offset(54 * s, 74 * s), tick);
    canvas.drawLine(Offset(256 * s, 66 * s), Offset(246 * s, 74 * s), tick);
  }

  @override
  bool shouldRepaint(_DialPainter old) => old.f != f;
}

/// Two-option segmented control on sand background.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.index, required this.onChanged, this.icons});
  final List<String> options;
  final List<String>? icons;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: FD.sand, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Material(
                color: i == index ? FD.navy : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onChanged(i),
                  child: SizedBox(
                    height: 44,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (icons != null) ...[
                        FdIcon(icons![i], size: 16, color: i == index ? FD.paper : FD.navy, stroke: 2.2),
                        const SizedBox(width: 8)
                      ],
                      Text(options[i],
                          style: FD.ui(14,
                              color: i == index ? FD.paper : FD.navy,
                              weight: i == index ? FontWeight.w800 : FontWeight.w600)),
                    ]),
                  ),
                ),
              ),
            ),
          ]
        ]),
      );
}

class NavItem {
  const NavItem(this.label, this.icon, this.route);
  final String label, icon, route;
}

class FdBottomNav extends StatelessWidget {
  const FdBottomNav({super.key, required this.items, required this.current});
  final List<NavItem> items;
  final int current;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(color: FD.card, border: Border(top: BorderSide(color: FD.line))),
        padding: EdgeInsets.fromLTRB(8, 8, 8, 8 + MediaQuery.paddingOf(context).bottom),
        child: Row(children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: i == current ? null : () => context.go(items[i].route),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    FdIcon(items[i].icon, size: 22, color: i == current ? FD.navy : FD.muted, stroke: i == current ? 2 : 1.8),
                    const SizedBox(height: 4),
                    Text(items[i].label,
                        style: FD.ui(11,
                            color: i == current ? FD.navy : FD.muted,
                            weight: i == current ? FontWeight.w800 : FontWeight.w600)),
                  ]),
                ),
              ),
            ),
        ]),
      );
}

/// Text field styled like the design inputs.
class FdField extends StatelessWidget {
  const FdField({
    super.key,
    required this.controller,
    this.label,
    this.mono = false,
    this.suffix,
    this.keyboard,
    this.hint,
    this.dark = false,
    this.focused = false,
    this.onChanged,
    this.obscure = false,
    this.suffixIcon,
    this.autofillHints,
    this.inputFormatters,
    this.action,
    this.onSubmitted,
  });
  final TextEditingController controller;
  final String? label, suffix, hint;
  final bool mono, dark, focused, obscure;
  final TextInputType? keyboard;
  final ValueChanged<String>? onChanged, onSubmitted;
  final Widget? suffixIcon;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? action;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? FD.paper : FD.navy;
    final field = TextField(
      controller: controller,
      keyboardType: keyboard,
      onChanged: onChanged,
      obscureText: obscure,
      autofillHints: autofillHints,
      inputFormatters: inputFormatters,
      textInputAction: action,
      onSubmitted: onSubmitted,
      style: mono ? FD.mono(16, color: fg, weight: FontWeight.w700) : FD.ui(15, color: fg, weight: FontWeight.w600),
      cursorColor: dark ? FD.amber : FD.navy,
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: FD.ui(15, color: dark ? FD.nightMuted : FD.grey),
        suffixText: suffix,
        suffixIcon: suffixIcon,
        suffixStyle: FD.ui(13, color: dark ? FD.nightMuted : FD.muted),
        filled: true,
        fillColor: dark ? FD.navy : FD.card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: dark ? FD.nightLine : (focused ? FD.navy : FD.line), width: 1.5)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: dark ? FD.amber : FD.navy, width: 1.5)),
      ),
    );
    if (label == null) return field;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label!, style: FD.ui(13, color: fg, weight: FontWeight.w700)),
      const SizedBox(height: 8),
      field,
    ]);
  }
}

/// StreamBuilder that shows a quiet spinner while waiting and the error text on failure.
class Live<T> extends StatelessWidget {
  const Live(this.stream, {super.key, required this.builder, this.dark = false});
  final Stream<T> stream;
  final Widget Function(BuildContext, T) builder;
  final bool dark;

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
        stream: stream,
        builder: (context, s) {
          if (s.hasError) {
            return Center(
                child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('${s.error}', style: FD.ui(13, color: dark ? FD.nightMuted : FD.red)),
            ));
          }
          if (!s.hasData) {
            return Center(
                child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: dark ? FD.amber : FD.navy)));
          }
          return builder(context, s.data as T);
        },
      );
}

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg, style: FD.ui(14, color: FD.paper))));

/// Caps content width on wide screens so phone layouts don't stretch on web.
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child, this.bg = FD.paper});
  final Widget child;
  final Color bg;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: bg,
        child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: child)),
      );
}
