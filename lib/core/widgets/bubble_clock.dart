// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Converts Persian (`۰-۹`) and Arabic-Indic (`٠-٩`) digits to ASCII `0-9`.
String asciiClockDigits(String raw) {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    final ch = String.fromCharCode(rune);
    final faIdx = fa.indexOf(ch);
    if (faIdx != -1) {
      buffer.write(faIdx);
      continue;
    }
    final arIdx = ar.indexOf(ch);
    if (arIdx != -1) {
      buffer.write(arIdx);
      continue;
    }
    buffer.write(ch);
  }
  return buffer.toString();
}

/// Clamps an hour value into `[0, 23]`. Any value above `23` becomes `23`.
int clampClockHour(int value) => value.clamp(0, 23);

/// Clamps a minute or second value into `[0, 59]`. Any value above `59` becomes `59`.
int clampClockSexagesimal(int value) => value.clamp(0, 59);

/// Parses localized digits and clamps into `[0, max]`.
/// Returns `null` if [raw] contains no digits.
int? parseAndClampClockSegment(String raw, {required int max}) {
  final digitsOnly = asciiClockDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
  if (digitsOnly.isEmpty) return null;
  final parsed = int.tryParse(digitsOnly);
  if (parsed == null) return null;
  return parsed.clamp(0, max);
}

String _formatTwoDigits(int value, {required bool english}) {
  final padded = value.clamp(0, 99).toString().padLeft(2, '0');
  return english ? padded : faDigits(padded);
}

class _WaterBubble {
  _WaterBubble({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.baseRadius,
    required this.phase,
    required this.colorIndex,
  }) : radius = baseRadius;

  double x;
  double y;
  double vx;
  double vy;
  final double baseRadius;
  double radius;
  final double phase;
  final int colorIndex;

  // Damped spring oscillator for realistic squash-and-stretch wobble on bumps.
  double wobble = 0.0;
  double wobbleVel = 0.0;
  double wobbleAngle = 0.0;

  double get mass => radius * radius;

  void impulseWobble(double amount, double angle) {
    wobbleVel = (wobbleVel + amount).clamp(-2.8, 2.8);
    wobbleAngle = angle;
  }
}

/// Realistic physics-driven water/soap bubbles strictly contained inside their
/// frame. Complete spherical Fresnel bubbles float with buoyancy, water drag,
/// elastic wall bounces, bubble-to-bubble momentum collisions, spring
/// squash-and-stretch wobble, and luminous surface-tension sheen when close.
/// Respects `MediaQuery.disableAnimationsOf(context)`.
class BubbleMetaballField extends StatefulWidget {
  const BubbleMetaballField({
    this.borderRadius = BorderRadius.zero,
    this.intensity = 1.0,
    this.seed = 0,
    super.key,
  });

  final BorderRadius borderRadius;
  final double intensity;
  final int seed;

  @override
  State<BubbleMetaballField> createState() => _BubbleMetaballFieldState();
}

class _BubbleMetaballFieldState extends State<BubbleMetaballField>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final List<_WaterBubble> _bubbles = [];
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  Size _lastSize = Size.zero;
  Duration? _lastElapsed;
  double _time = 0.0;
  bool _reduceMotion = false;

  void _initBubbles(Size size) {
    _bubbles.clear();
    final rng = math.Random(1337 + widget.seed * 97);
    final minSide = math.min(size.width, size.height);
    // Natural mix of hero, medium, and micro complete round bubbles.
    const count = 11;
    final radiiFactors = <double>[
      0.088, 0.072, 0.068, 0.056, 0.050, 0.045, 0.038, 0.034, 0.028, 0.024, 0.020,
    ];
    for (var i = 0; i < count; i++) {
      final r = (radiiFactors[i] * minSide).clamp(7.0, 34.0);
      final pad = r + 4.0;
      final spanW = math.max(1.0, size.width - pad * 2);
      final spanH = math.max(1.0, size.height - pad * 2);
      // Place bubbles evenly around edges and corners first so digits stay legible.
      double px;
      double py;
      if (i < 4) {
        final col = i.isEven ? 0.14 : 0.86;
        final row = i < 2 ? 0.22 : 0.78;
        px = pad + spanW * (col + (rng.nextDouble() - 0.5) * 0.18).clamp(0.0, 1.0);
        py = pad + spanH * (row + (rng.nextDouble() - 0.5) * 0.20).clamp(0.0, 1.0);
      } else {
        px = pad + spanW * rng.nextDouble();
        py = pad + spanH * rng.nextDouble();
      }
      final speed = 14.0 + rng.nextDouble() * 18.0;
      final angle = rng.nextDouble() * math.pi * 2;
      _bubbles.add(
        _WaterBubble(
          x: px,
          y: py,
          vx: math.cos(angle) * speed,
          vy: math.sin(angle) * speed - 6.0,
          baseRadius: r,
          phase: rng.nextDouble() * math.pi * 2,
          colorIndex: i % 3,
        ),
      );
    }
    // Give the static reduced-motion snapshot one gently kissing pair near a corner.
    if (_bubbles.length >= 2) {
      final a = _bubbles[0];
      final b = _bubbles[1];
      final pad = math.max(a.radius, b.radius) + 6.0;
      a.x = pad + a.radius * 0.4;
      a.y = pad + a.radius * 0.6;
      b.x = a.x + a.radius + b.radius - 2.0;
      b.y = a.y + b.radius * 0.35;
    }
    // Gently separate any accidental initial overlaps.
    for (var pass = 0; pass < 4; pass++) {
      _resolveCollisions(size, impartWobble: false);
    }
  }

  void _onTick(Duration elapsed) {
    if (_reduceMotion || _bubbles.isEmpty || _lastSize.isEmpty) {
      _lastElapsed = elapsed;
      return;
    }
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    if (prev == null) return;
    final dt = ((elapsed - prev).inMicroseconds / 1e6).clamp(0.001, 0.05);
    _time += dt;
    _stepPhysics(_lastSize, dt);
    _frame.value++;
  }

  void _stepPhysics(Size size, double dt) {
    const dragPerSec = 0.94;
    final drag = math.pow(dragPerSec, dt).toDouble();

    for (final b in _bubbles) {
      // Gentle underwater current sway + subtle breathing radius.
      final swayX = math.sin(_time * 0.65 + b.phase) * 14.0;
      final swayY = math.cos(_time * 0.48 + b.phase * 1.37) * 10.0 - 4.0;
      b.vx += swayX * dt;
      b.vy += swayY * dt;

      // Soft speed cap keeps motion calm and liquid.
      final speed = math.sqrt(b.vx * b.vx + b.vy * b.vy);
      if (speed > 44.0) {
        final scale = 44.0 / speed;
        b.vx *= scale;
        b.vy *= scale;
      } else if (speed < 8.0) {
        final boost = 1.0 + (8.0 - speed) * 0.08 * dt;
        b.vx *= boost;
        b.vy *= boost;
      }

      b.vx *= drag;
      b.vy *= drag;
      b.x += b.vx * dt;
      b.y += b.vy * dt;

      // Subtle volume breathing.
      b.radius = b.baseRadius * (1.0 + math.sin(_time * 1.15 + b.phase) * 0.03);

      // Elastic damped wall bounces strictly inside the enclosing frame.
      final pad = b.radius + 3.0;
      if (b.x < pad) {
        b.x = pad;
        if (b.vx < 0) {
          final impact = (-b.vx / 48.0).clamp(0.15, 0.9);
          b.vx = -b.vx * 0.88;
          b.impulseWobble(impact * 1.4, 0.0);
        }
      } else if (b.x > size.width - pad) {
        b.x = math.max(pad, size.width - pad);
        if (b.vx > 0) {
          final impact = (b.vx / 48.0).clamp(0.15, 0.9);
          b.vx = -b.vx * 0.88;
          b.impulseWobble(impact * 1.4, 0.0);
        }
      }
      if (b.y < pad) {
        b.y = pad;
        if (b.vy < 0) {
          final impact = (-b.vy / 48.0).clamp(0.15, 0.9);
          b.vy = -b.vy * 0.86;
          b.impulseWobble(impact * 1.4, math.pi / 2);
        }
      } else if (b.y > size.height - pad) {
        b.y = math.max(pad, size.height - pad);
        if (b.vy > 0) {
          final impact = (b.vy / 48.0).clamp(0.15, 0.9);
          b.vy = -b.vy * 0.88;
          b.impulseWobble(impact * 1.4, math.pi / 2);
        }
      }

      // Spring-damper squash-and-stretch wobble integration.
      const stiffness = 36.0;
      const damping = 5.4;
      final accel = -stiffness * b.wobble - damping * b.wobbleVel;
      b.wobbleVel += accel * dt;
      b.wobble = (b.wobble + b.wobbleVel * dt).clamp(-0.085, 0.085);
    }

    _resolveCollisions(size, impartWobble: true);
  }

  void _resolveCollisions(Size size, {required bool impartWobble}) {
    for (var i = 0; i < _bubbles.length; i++) {
      for (var j = i + 1; j < _bubbles.length; j++) {
        final a = _bubbles[i];
        final b = _bubbles[j];
        final dx = b.x - a.x;
        final dy = b.y - a.y;
        final distSq = dx * dx + dy * dy;
        final minDist = a.radius + b.radius + 1.0;
        if (distSq >= minDist * minDist || distSq < 0.0001) continue;

        final dist = math.sqrt(distSq);
        final nx = dx / dist;
        final ny = dy / dist;
        final overlap = minDist - dist;
        final totalMass = a.mass + b.mass;
        final ratioA = b.mass / totalMass;
        final ratioB = a.mass / totalMass;

        // Soft positional separation keeps every sphere intact & round.
        a.x -= nx * overlap * ratioA * 0.85;
        a.y -= ny * overlap * ratioA * 0.85;
        b.x += nx * overlap * ratioB * 0.85;
        b.y += ny * overlap * ratioB * 0.85;

        // Relative velocity along contact normal.
        final rvx = b.vx - a.vx;
        final rvy = b.vy - a.vy;
        final velAlongNormal = rvx * nx + rvy * ny;
        if (velAlongNormal < 0) {
          const restitution = 0.84;
          final jImpulse = -(1 + restitution) * velAlongNormal / (1 / a.mass + 1 / b.mass);
          a.vx -= (jImpulse / a.mass) * nx;
          a.vy -= (jImpulse / a.mass) * ny;
          b.vx += (jImpulse / b.mass) * nx;
          b.vy += (jImpulse / b.mass) * ny;
          if (impartWobble) {
            final angle = math.atan2(ny, nx);
            final kick = (-velAlongNormal / 42.0).clamp(0.18, 0.95);
            a.impulseWobble(kick * 1.15, angle);
            b.impulseWobble(kick * 1.15, angle);
          }
        }
      }
    }
    // Re-clamp defensively against frame bounds.
    for (final b in _bubbles) {
      final pad = b.radius + 3.0;
      b.x = b.x.clamp(pad, math.max(pad, size.width - pad)).toDouble();
      b.y = b.y.clamp(pad, math.max(pad, size.height - pad)).toDouble();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      if (_ticker.isActive) _ticker.stop();
    } else {
      if (!_ticker.isActive) {
        _lastElapsed = null;
        _ticker.start();
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final strength = widget.intensity.clamp(0.35, 1.25);

    return IgnorePointer(
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: widget.borderRadius,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(
                constraints.maxWidth.isFinite ? constraints.maxWidth : 0,
                constraints.maxHeight.isFinite ? constraints.maxHeight : 0,
              );
              if (size.width > 8 && size.height > 8 && _bubbles.isEmpty) {
                _lastSize = size;
                _initBubbles(size);
              } else if (size.width > 8 &&
                  size.height > 8 &&
                  ((_lastSize.width - size.width).abs() > 1 ||
                      (_lastSize.height - size.height).abs() > 1)) {
                _lastSize = size;
                for (final b in _bubbles) {
                  final pad = b.radius + 3.0;
                  b.x = b.x.clamp(pad, math.max(pad, size.width - pad)).toDouble();
                  b.y = b.y.clamp(pad, math.max(pad, size.height - pad)).toDouble();
                }
              }
              return CustomPaint(
                painter: _WaterBubblePainter(
                  repaint: _frame,
                  bubbles: _bubbles,
                  primary: scheme.primary,
                  tertiary: scheme.tertiary,
                  secondary: scheme.secondary,
                  dark: dark,
                  strength: strength,
                ),
                size: Size.infinite,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WaterBubblePainter extends CustomPainter {
  _WaterBubblePainter({
    required Listenable repaint,
    required this.bubbles,
    required this.primary,
    required this.tertiary,
    required this.secondary,
    required this.dark,
    required this.strength,
  }) : super(repaint: repaint);

  final List<_WaterBubble> bubbles;
  final Color primary;
  final Color tertiary;
  final Color secondary;
  final bool dark;
  final double strength;

  static const _aquaHint = Color(0xFF7DD3FC);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || bubbles.isEmpty) return;

    final palette = [
      Color.lerp(primary, _aquaHint, 0.35)!,
      Color.lerp(tertiary, _aquaHint, 0.28)!,
      Color.lerp(secondary, primary, 0.45)!,
    ];

    // 1. Subtle luminous water meniscus sheen when two complete bubbles kiss/approach.
    for (var i = 0; i < bubbles.length; i++) {
      for (var j = i + 1; j < bubbles.length; j++) {
        final a = bubbles[i];
        final b = bubbles[j];
        final dx = b.x - a.x;
        final dy = b.y - a.y;
        final dist = math.sqrt(dx * dx + dy * dy);
        final reach = a.radius + b.radius + 20.0;
        if (dist <= 0.1 || dist >= reach) continue;
        final prox = (1.0 - (dist / reach)).clamp(0.0, 1.0);
        final t = a.radius / (a.radius + b.radius);
        final contact = Offset(a.x + dx * t, a.y + dy * t);
        final filmRadius = (math.min(a.radius, b.radius) * 0.55) * (0.65 + 0.35 * prox);
        final glowColor = Color.lerp(
          palette[a.colorIndex],
          palette[b.colorIndex],
          0.5,
        )!;
        canvas.drawCircle(
          contact,
          filmRadius,
          Paint()
            ..shader = RadialGradient(
              colors: [
                Colors.white.withValues(alpha: (dark ? 0.18 : 0.32) * prox * strength),
                glowColor.withValues(alpha: (dark ? 0.14 : 0.18) * prox * strength),
                Colors.transparent,
              ],
              stops: const [0.0, 0.45, 1.0],
            ).createShader(Rect.fromCircle(center: contact, radius: filmRadius)),
        );
      }
    }

    // 2. Render every bubble as a crisp, complete, optical Fresnel water sphere.
    for (final b in bubbles) {
      final r = b.radius;
      final tint = palette[b.colorIndex];
      final shimmer = Color.lerp(tint, Colors.white, dark ? 0.45 : 0.25)!;
      final edgeAlpha = (dark ? 0.32 : 0.28) * strength;

      canvas.save();
      canvas.translate(b.x, b.y);
      if (b.wobble.abs() > 0.002) {
        canvas.rotate(b.wobbleAngle);
        canvas.scale(1.0 + b.wobble, 1.0 - b.wobble);
        canvas.rotate(-b.wobbleAngle);
      }

      final rect = Rect.fromCircle(center: Offset.zero, radius: r);

      // (a) Crystal-clear Fresnel body (transparent center, tinted inner wall)
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.18, -0.18),
            radius: 1.0,
            colors: [
              Colors.transparent,
              tint.withValues(alpha: (dark ? 0.03 : 0.04) * strength),
              tint.withValues(alpha: (dark ? 0.13 : 0.12) * strength),
              shimmer.withValues(alpha: edgeAlpha),
            ],
            stops: const [0.0, 0.56, 0.84, 1.0],
          ).createShader(rect),
      );

      // (b) Subtle iridescent soap-film ring along inner perimeter
      canvas.drawCircle(
        Offset.zero,
        r - 1.2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (r * 0.11).clamp(1.2, 3.0)
          ..shader = SweepGradient(
            colors: [
              _aquaHint.withValues(alpha: (dark ? 0.16 : 0.18) * strength),
              primary.withValues(alpha: (dark ? 0.18 : 0.16) * strength),
              tertiary.withValues(alpha: (dark ? 0.15 : 0.14) * strength),
              Colors.white.withValues(alpha: (dark ? 0.20 : 0.34) * strength),
              _aquaHint.withValues(alpha: (dark ? 0.16 : 0.18) * strength),
            ],
          ).createShader(rect),
      );

      // (c) Crisp outer water-glass rim
      canvas.drawCircle(
        Offset.zero,
        r - 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r >= 18 ? 1.15 : 0.9
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: (dark ? 0.42 : 0.65) * strength),
              tint.withValues(alpha: (dark ? 0.20 : 0.26) * strength),
              shimmer.withValues(alpha: (dark ? 0.30 : 0.42) * strength),
            ],
          ).createShader(rect),
      );

      // (d) Lower-right caustic bounce crescent (refracted light exiting bottom of bubble)
      if (r >= 10) {
        final bounceRect = Rect.fromCircle(
          center: Offset.zero,
          radius: r * 0.78,
        );
        canvas.drawArc(
          bounceRect,
          0.32,
          1.12,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = (r * 0.085).clamp(1.0, 2.2)
            ..color = Color.lerp(Colors.white, _aquaHint, 0.35)!
                .withValues(alpha: (dark ? 0.22 : 0.36) * strength),
        );
      }

      // (e) Sharp upper-left glossy window specular highlight + crisp droplet dot
      canvas.save();
      canvas.translate(-r * 0.36, -r * 0.38);
      canvas.rotate(-0.68);
      final glintW = (r * 0.42).clamp(3.2, 13.0);
      final glintH = (r * 0.19).clamp(1.6, 5.6);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: glintW, height: glintH),
        Paint()
          ..color = Colors.white.withValues(alpha: (dark ? 0.56 : 0.78) * strength),
      );
      canvas.restore();

      if (r >= 12) {
        canvas.drawCircle(
          Offset(-r * 0.16, -r * 0.55),
          (r * 0.075).clamp(1.0, 2.4),
          Paint()
            ..color = Colors.white.withValues(alpha: (dark ? 0.48 : 0.70) * strength),
        );
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _WaterBubblePainter old) =>
      old.dark != dark ||
      old.primary != primary ||
      old.tertiary != tertiary ||
      old.strength != strength;
}

/// Glossy bubble capsule displaying a clock segment (`00..23` or `00..59`).
/// When [onChanged] is provided, tapping directly activates inline manual
/// numeric input with instant upper-bound clamping (`> 23 -> 23`, `> 59 -> 59`).
class BubbleDigitCapsule extends StatefulWidget {
  const BubbleDigitCapsule({
    required this.value,
    required this.max,
    required this.english,
    this.label,
    this.onChanged,
    this.onTap,
    this.width = 82,
    this.height = 68,
    this.fontSize = 36,
    this.active = true,
    this.semanticLabel,
    super.key,
  });

  final int value;
  final int max;
  final bool english;
  final String? label;
  final ValueChanged<int>? onChanged;
  final VoidCallback? onTap;
  final double width;
  final double height;
  final double fontSize;
  final bool active;
  final String? semanticLabel;

  @override
  State<BubbleDigitCapsule> createState() => _BubbleDigitCapsuleState();
}

class _BubbleDigitCapsuleState extends State<BubbleDigitCapsule> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && _editing) {
      _commit();
    }
  }

  void _beginEdit() {
    if (widget.onChanged == null) {
      widget.onTap?.call();
      return;
    }
    final clamped = widget.value.clamp(0, widget.max);
    _controller.text = clamped.toString().padLeft(2, '0');
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _handleChanged(String raw) {
    final ascii = asciiClockDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
    if (ascii.isEmpty) return;
    final parsed = int.tryParse(ascii);
    if (parsed == null) return;
    if (parsed > widget.max) {
      final clampedText = widget.max.toString().padLeft(2, '0');
      _controller.value = TextEditingValue(
        text: clampedText,
        selection: TextSelection.collapsed(offset: clampedText.length),
      );
      widget.onChanged?.call(widget.max);
    } else if (ascii.length >= 2) {
      final trimmed = ascii.substring(ascii.length - 2);
      final twoDigit = int.tryParse(trimmed) ?? parsed;
      final clamped = twoDigit.clamp(0, widget.max);
      if (clamped != twoDigit || raw != trimmed) {
        final text = clamped.toString().padLeft(2, '0');
        _controller.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
      widget.onChanged?.call(clamped);
    } else {
      widget.onChanged?.call(parsed);
    }
  }

  void _commit() {
    final parsed = parseAndClampClockSegment(_controller.text, max: widget.max);
    if (parsed != null) {
      widget.onChanged?.call(parsed);
    }
    if (mounted) setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = scheme.primary;
    final display = _formatTwoDigits(widget.value, english: widget.english);
    final bubbleRadius = BorderRadius.circular(widget.height * 0.42);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final bgTop = Color.alphaBlend(
      primary.withValues(alpha: _editing ? (dark ? 0.30 : 0.24) : (dark ? 0.20 : 0.14)),
      scheme.surface,
    );
    final bgBottom = Color.alphaBlend(
      scheme.tertiary.withValues(alpha: dark ? 0.16 : 0.10),
      scheme.surfaceContainerHigh,
    );
    final fg = widget.active ? scheme.onSurface : AppColors.mutedOf(context);

    return Semantics(
      label: widget.semanticLabel ?? widget.label,
      button: widget.onChanged != null || widget.onTap != null,
      value: display,
      child: GestureDetector(
        onTap: _editing ? null : _beginEdit,
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 180),
          width: widget.width,
          height: widget.height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: bubbleRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [bgTop, bgBottom],
            ),
            border: Border.all(
              color: _editing
                  ? primary
                  : primary.withValues(alpha: dark ? 0.42 : 0.32),
              width: _editing ? 2.0 : 1.25,
            ),
            boxShadow: [
              BoxShadow(
                color: primary.withValues(
                  alpha: _editing ? 0.34 : (dark ? 0.20 : 0.12),
                ),
                blurRadius: _editing ? 18 : 12,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: dark ? 0.08 : 0.55),
                blurRadius: 1,
                offset: const Offset(0, -1),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Subtle top specular bubble sheen
              Positioned(
                top: widget.height * 0.11,
                left: widget.width * 0.16,
                right: widget.width * 0.16,
                child: IgnorePointer(
                  child: Container(
                    height: widget.height * 0.20,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: dark ? 0.18 : 0.50),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (_editing)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      maxLength: 3,
                      style: TextStyle(
                        fontSize: widget.fontSize,
                        fontWeight: FontWeight.w800,
                        color: fg,
                        height: 1.0,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isCollapsed: true,
                        counterText: '',
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: _handleChanged,
                      onSubmitted: (_) => _commit(),
                      onTapOutside: (_) => _commit(),
                    ),
                  ),
                )
              else
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      display,
                      style: TextStyle(
                        fontSize: widget.fontSize,
                        fontWeight: FontWeight.w800,
                        color: fg,
                        height: 1.0,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Circular scroll wheel column inspired by modern Android alarm editors,
/// paired with a tappable central [BubbleDigitCapsule] for direct numeric entry.
class BubbleWheelColumn extends StatefulWidget {
  const BubbleWheelColumn({
    required this.label,
    required this.value,
    required this.max,
    required this.english,
    required this.onChanged,
    this.width = 92,
    this.height = 216,
    this.capsuleKey,
    super.key,
  });

  final String label;
  final int value;
  final int max;
  final bool english;
  final ValueChanged<int> onChanged;
  final double width;
  final double height;
  final Key? capsuleKey;

  @override
  State<BubbleWheelColumn> createState() => _BubbleWheelColumnState();
}

class _BubbleWheelColumnState extends State<BubbleWheelColumn> {
  static const double _itemExtent = 44;
  late FixedExtentScrollController _scrollController;
  bool _syncingFromExternal = false;

  int get _count => widget.max + 1;

  @override
  void initState() {
    super.initState();
    _scrollController = FixedExtentScrollController(
      initialItem: widget.value.clamp(0, widget.max),
    );
  }

  @override
  void didUpdateWidget(covariant BubbleWheelColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    final current = _scrollController.hasClients
        ? (_scrollController.selectedItem % _count + _count) % _count
        : oldWidget.value;
    if (widget.value != current && _scrollController.hasClients) {
      _syncingFromExternal = true;
      _scrollController.jumpToItem(widget.value.clamp(0, widget.max));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncingFromExternal = false;
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _applyDirectValue(int next) {
    final clamped = next.clamp(0, widget.max);
    widget.onChanged(clamped);
    if (_scrollController.hasClients) {
      _syncingFromExternal = true;
      _scrollController.jumpToItem(clamped);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncingFromExternal = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.mutedOf(context);
    return SizedBox(
      width: widget.width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: muted,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: widget.height,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Scrolling faded wheel digits behind the active bubble capsule
                ListWheelScrollView.useDelegate(
                  controller: _scrollController,
                  itemExtent: _itemExtent,
                  perspective: 0.0028,
                  diameterRatio: 1.9,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: (index) {
                    if (_syncingFromExternal) return;
                    final normalized = (index % _count + _count) % _count;
                    if (normalized != widget.value) {
                      HapticFeedback.selectionClick();
                      widget.onChanged(normalized);
                    }
                  },
                  childDelegate: ListWheelChildLoopingListDelegate(
                    children: List.generate(_count, (index) {
                      final distance = math.min(
                        (index - widget.value).abs(),
                        _count - (index - widget.value).abs(),
                      );
                      final opacity = switch (distance) {
                        0 => 0.0,
                        1 => 0.56,
                        2 => 0.28,
                        _ => 0.14,
                      };
                      final fontSize = switch (distance) {
                        1 => 22.0,
                        2 => 18.0,
                        _ => 15.0,
                      };
                      return Center(
                        child: Opacity(
                          opacity: opacity,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              _formatTwoDigits(index, english: widget.english),
                              style: TextStyle(
                                fontSize: fontSize,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.onSurface,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                // Tappable glossy bubble capsule for the selected digit
                BubbleDigitCapsule(
                  key: widget.capsuleKey,
                  value: widget.value,
                  max: widget.max,
                  english: widget.english,
                  semanticLabel: widget.label,
                  width: widget.width - 6,
                  height: 56,
                  fontSize: 30,
                  onChanged: _applyDirectValue,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable bottom-sheet container matching the reference alarm editor layout
/// with clipped connected-bubble metaball animation, top checkmark/close bar,
/// and solid high-contrast Rahyar theme surface.
class BubbleClockSheetFrame extends StatelessWidget {
  const BubbleClockSheetFrame({
    required this.title,
    required this.subtitle,
    required this.child,
    required this.onConfirm,
    required this.onCancel,
    this.english = false,
    this.confirmKey,
    this.cancelKey,
    this.seed = 0,
    super.key,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final bool english;
  final Key? confirmKey;
  final Key? cancelKey;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final solidBase = dark ? const Color(0xFF14121B) : const Color(0xFFF6F4FA);
    final surface = Color.alphaBlend(
      scheme.primary.withValues(alpha: dark ? 0.045 : 0.025),
      Color.alphaBlend(scheme.surface, solidBase),
    );
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
        ),
        child: Material(
          color: surface,
          elevation: 8,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // Animated connected bubble field strictly clipped inside the sheet
              Positioned.fill(
                child: BubbleMetaballField(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  intensity: 0.95,
                  seed: seed,
                ),
              ),
              SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  10,
                  16,
                  math.max(bottomPad, 16) + 8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Drag handle
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Top action bar: Checkmark on left, title centered, Close on right
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        children: [
                          IconButton(
                            key: confirmKey,
                            tooltip: english ? 'Save' : 'تأیید',
                            onPressed: onConfirm,
                            icon: Icon(
                              Icons.check_rounded,
                              size: 28,
                              color: scheme.primary,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (subtitle.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitle,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.mutedOf(context),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            key: cancelKey,
                            tooltip: english ? 'Cancel' : 'انصراف',
                            onPressed: onCancel,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 26,
                              color: scheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    child,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Drop-in replacement for `showTimePicker` using the sleek Rahyar Bubble Wheel sheet.
Future<TimeOfDay?> showBubbleTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String? title,
  bool english = false,
}) {
  var hour = clampClockHour(initialTime.hour);
  var minute = clampClockSexagesimal(initialTime.minute);
  return showModalBottomSheet<TimeOfDay>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final formatted =
            '${_formatTwoDigits(hour, english: english)}:${_formatTwoDigits(minute, english: english)}';
        return BubbleClockSheetFrame(
          title: title ?? (english ? 'Select time' : 'انتخاب زمان'),
          subtitle: english
              ? 'Tap digits to type · $formatted'
              : 'برای تایپ دستی روی عدد بزن · $formatted',
          english: english,
          confirmKey: const Key('bubble-clock-confirm'),
          cancelKey: const Key('bubble-clock-cancel'),
          onCancel: () => Navigator.pop(ctx),
          onConfirm: () => Navigator.pop(
            ctx,
            TimeOfDay(
              hour: clampClockHour(hour),
              minute: clampClockSexagesimal(minute),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  BubbleWheelColumn(
                    capsuleKey: const Key('bubble-hour-capsule'),
                    label: english ? 'Hour' : 'ساعت',
                    value: hour,
                    max: 23,
                    english: english,
                    onChanged: (v) => setSheet(() => hour = clampClockHour(v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 24, left: 6, right: 6),
                    child: Text(
                      ':',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(ctx).colorScheme.primary,
                      ),
                    ),
                  ),
                  BubbleWheelColumn(
                    capsuleKey: const Key('bubble-minute-capsule'),
                    label: english ? 'Minute' : 'دقیقه',
                    value: minute,
                    max: 59,
                    english: english,
                    onChanged: (v) =>
                        setSheet(() => minute = clampClockSexagesimal(v)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Sleek 3-column (`HH : MM : SS`) duration wheel picker using bubble capsules.
Future<Duration?> showBubbleDurationPicker({
  required BuildContext context,
  required Duration initialDuration,
  String? title,
  bool english = false,
  Duration minDuration = const Duration(seconds: 1),
  bool showSeconds = true,
}) {
  final totalSec = initialDuration.inSeconds.clamp(0, 86399);
  var hours = clampClockHour(totalSec ~/ 3600);
  var minutes = clampClockSexagesimal((totalSec % 3600) ~/ 60);
  var seconds = showSeconds ? clampClockSexagesimal(totalSec % 60) : 0;

  return showModalBottomSheet<Duration>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final colWidth = showSeconds ? 78.0 : 92.0;
        final subtitle = english
            ? 'Tap a bubble to type (max 23:59:59)'
            : 'روی حباب عدد بزن (سقف ۲۳:۵۹:۵۹)';
        return BubbleClockSheetFrame(
          title: title ?? (english ? 'Set duration' : 'تنظیم زمان'),
          subtitle: subtitle,
          english: english,
          confirmKey: const Key('bubble-duration-confirm'),
          cancelKey: const Key('bubble-duration-cancel'),
          seed: 3,
          onCancel: () => Navigator.pop(ctx),
          onConfirm: () {
            var candidate = Duration(
              hours: clampClockHour(hours),
              minutes: clampClockSexagesimal(minutes),
              seconds: showSeconds ? clampClockSexagesimal(seconds) : 0,
            );
            if (candidate < minDuration) candidate = minDuration;
            Navigator.pop(ctx, candidate);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    BubbleWheelColumn(
                      capsuleKey: const Key('bubble-dur-hour'),
                      label: english ? 'Hour' : 'ساعت',
                      value: hours,
                      max: 23,
                      width: colWidth,
                      english: english,
                      onChanged: (v) =>
                          setSheet(() => hours = clampClockHour(v)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 24, left: 4, right: 4),
                      child: Text(
                        ':',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(ctx).colorScheme.primary,
                        ),
                      ),
                    ),
                    BubbleWheelColumn(
                      capsuleKey: const Key('bubble-dur-minute'),
                      label: english ? 'Min' : 'دقیقه',
                      value: minutes,
                      max: 59,
                      width: colWidth,
                      english: english,
                      onChanged: (v) =>
                          setSheet(() => minutes = clampClockSexagesimal(v)),
                    ),
                    if (showSeconds) ...[
                      Padding(
                        padding: const EdgeInsets.only(
                          top: 24,
                          left: 4,
                          right: 4,
                        ),
                        child: Text(
                          ':',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Theme.of(ctx).colorScheme.primary,
                          ),
                        ),
                      ),
                      BubbleWheelColumn(
                        capsuleKey: const Key('bubble-dur-second'),
                        label: english ? 'Sec' : 'ثانیه',
                        value: seconds,
                        max: 59,
                        width: colWidth,
                        english: english,
                        onChanged: (v) =>
                            setSheet(() => seconds = clampClockSexagesimal(v)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
