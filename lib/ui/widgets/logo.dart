import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The wallet from the brand files, for navy backgrounds.
class WalletSymbol extends StatelessWidget {
  const WalletSymbol({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: const _WalletPainter(),
    ),
  );
}

class _WalletPainter extends CustomPainter {
  const _WalletPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    const r14 = Radius.circular(14), r12 = Radius.circular(12);
    final body = Path()
      ..moveTo(10, 37)
      ..lineTo(76, 37)
      ..arcToPoint(const Offset(90, 51), radius: r14)
      ..lineTo(90, 53)
      ..lineTo(69, 53)
      ..arcToPoint(
        const Offset(69, 74),
        radius: const Radius.circular(10.5),
        clockwise: false,
      )
      ..lineTo(90, 74)
      ..arcToPoint(const Offset(76, 88), radius: r14)
      ..lineTo(24, 88)
      ..arcToPoint(const Offset(10, 74), radius: r14)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF34D399), Brand.emerald],
        ).createShader(const Rect.fromLTRB(12, 37, 86, 88)),
    );
    final flap = Path()
      ..moveTo(24, 14)
      ..lineTo(66, 14)
      ..arcToPoint(const Offset(78, 26), radius: r12)
      ..lineTo(78, 31)
      ..lineTo(12, 31)
      ..lineTo(12, 26)
      ..arcToPoint(const Offset(24, 14), radius: r12)
      ..close();
    canvas.drawPath(flap, Paint()..color = Brand.mint);
    canvas.drawCircle(
      const Offset(73, 63.5),
      5.5,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_WalletPainter old) => false;
}
