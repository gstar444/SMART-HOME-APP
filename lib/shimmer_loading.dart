import 'package:flutter/material.dart';

/// यूट्यूब जैसा हल्का शिमर: धूसर ब्लॉक पर चमकती पट्टी बाएँ से दाएँ घूमती है।
class ShimmerLoading extends StatefulWidget {
  const ShimmerLoading({super.key, required this.child});

  final Widget child;

  @override
  State<ShimmerLoading> createState() => _ShimmerLoadingState();
}

class _ShimmerLoadingState extends State<ShimmerLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF232832) : const Color(0xFFE2E7F0);
    final shine = dark ? const Color(0xFF3A4150) : const Color(0xFFFFFFFF);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value * 2 - 1;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(-1.0 + t * 2, 0),
            end: Alignment(1.0 + t * 2, 0),
            colors: [base, shine.withValues(alpha: 0.9), base],
            stops: const [0.35, 0.5, 0.65],
          ).createShader(rect),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// शिमर के लिए धूसर ब्लॉक (टॉप बार, कार्ड, टाइलें)।
class ShimmerBlock extends StatelessWidget {
  const ShimmerBlock({super.key, required this.height, this.radius = 16});

  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF232832) : const Color(0xFFE2E7F0),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
