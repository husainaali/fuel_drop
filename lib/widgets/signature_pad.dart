import 'package:flutter/material.dart';

import '../theme.dart';

/// Signature capture. Strokes are stored compactly as
/// "x,y x,y …;x,y …" with coordinates normalised to 0–1000.
class SignatureController extends ChangeNotifier {
  final List<List<Offset>> strokes = [];
  bool get isEmpty => strokes.every((s) => s.length < 2);

  void clear() {
    strokes.clear();
    notifyListeners();
  }

  String encode(Size size) => strokes
      .where((s) => s.length > 1)
      .map((s) => s
          .map((p) => '${(p.dx / size.width * 1000).round()},${(p.dy / size.height * 1000).round()}')
          .join(' '))
      .join(';');
}

List<List<Offset>> decodeSignature(String data, Size size) => data
    .split(';')
    .where((s) => s.isNotEmpty)
    .map((s) => s.split(' ').map((p) {
          final xy = p.split(',');
          return Offset(double.parse(xy[0]) / 1000 * size.width, double.parse(xy[1]) / 1000 * size.height);
        }).toList())
    .toList();

class SignaturePad extends StatefulWidget {
  const SignaturePad({super.key, required this.controller, this.height = 150});
  final SignatureController controller;
  final double height;

  @override
  State<SignaturePad> createState() => SignaturePadState();
}

class SignaturePadState extends State<SignaturePad> {
  Size size = Size.zero;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Container(
      height: widget.height,
      decoration: BoxDecoration(color: FD.paper, borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, box) {
        size = box.biggest;
        return Stack(children: [
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Container(height: 1.5, color: FD.grey.withValues(alpha: 0.6)),
          ),
          if (c.isEmpty)
            Center(child: Text('Customer signs here', style: FD.ui(13, color: FD.grey, weight: FontWeight.w600))),
          GestureDetector(
            onPanStart: (d) => setState(() => c.strokes.add([d.localPosition])),
            onPanUpdate: (d) => setState(() => c.strokes.last.add(d.localPosition)),
            child: CustomPaint(size: box.biggest, painter: StrokesPainter(c.strokes)),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              color: FD.sand,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(c.clear),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text('Clear', style: FD.ui(12, color: FD.navy, weight: FontWeight.w700)),
                ),
              ),
            ),
          ),
        ]);
      }),
    );
  }
}

class StrokesPainter extends CustomPainter {
  StrokesPainter(this.strokes, {this.width = 3});
  final List<List<Offset>> strokes;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = FD.navy
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length < 2) continue;
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length - 1; i++) {
        final mid = (s[i] + s[i + 1]) / 2;
        path.quadraticBezierTo(s[i].dx, s[i].dy, mid.dx, mid.dy);
      }
      path.lineTo(s.last.dx, s.last.dy);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(StrokesPainter old) => true;
}

/// Read-only rendering of a stored signature (receipt).
class SignatureView extends StatelessWidget {
  const SignatureView(this.data, {super.key, this.width = 120, this.height = 40});
  final String data;
  final double width, height;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: height,
        child: CustomPaint(painter: StrokesPainter(decodeSignature(data, Size(width, height)), width: 1.6)),
      );
}
