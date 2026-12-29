// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'package:flutter/material.dart';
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

class _BubbleSpec {
  const _BubbleSpec({
    required this.cx,
    required this.cy,
    required this.rx,
    required this.ry,
    required this.radius,
    required this.phase,
    required this.speed,
    required this.colorIndex,
  });

  final double cx;
  final double cy;
  final double rx;
  final double ry;
  final double radius;
  final double phase;
  final double speed;
  final int colorIndex;
}

/// Animated connecting-bubble (metaball) background strictly clipped to its
/// enclosing frame. Bubbles drift organically and join with smooth Bezier necks
/// when close. Respects `MediaQuery.disableAnimationsOf(context)`.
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
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final alphaBase = (dark ? 0.24 : 0.20) * widget.intensity.clamp(0.2, 1.3);
    final colors = [
      scheme.primary.withValues(alpha: alphaBase),
      scheme.tertiary.withValues(alpha: alphaBase * 0.86),
      scheme.secondary.withValues(alpha: alphaBase * 0.78),
    ];

    return IgnorePointer(
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: widget.borderRadius,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              painter: _BubbleMetaballPainter(
                progress: _controller.value,
                colors: colors,
                dark: dark,
                seed: widget.seed,
              ),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

class _BubbleMetaballPainter extends CustomPainter {
  const _BubbleMetaballPainter({
    required this.progress,
    required this.colors,
    required this.dark,
    required this.seed,
  });

  final double progress;
  final List<Color> colors;
  final bool dark;
  final int seed;

  static const _specs = <_BubbleSpec>[
    _BubbleSpec(cx: 0.16, cy: 0.22, rx: 0.12, ry: 0.10, radius: 0.19, phase: 0.0, speed: 1.0, colorIndex: 0),
    _BubbleSpec(cx: 0.30, cy: 0.30, rx: 0.14, ry: 0.10, radius: 0.14, phase: 1.1, speed: 1.0, colorIndex: 0),
    _BubbleSpec(cx: 0.84, cy: 0.20, rx: 0.12, ry: 0.11, radius: 0.17, phase: 2.3, speed: 1.0, colorIndex: 1),
    _BubbleSpec(cx: 0.74, cy: 0.36, rx: 0.11, ry: 0.12, radius: 0.12, phase: 3.1, speed: 2.0, colorIndex: 1),
    _BubbleSpec(cx: 0.18, cy: 0.78, rx: 0.13, ry: 0.10, radius: 0.16, phase: 4.2, speed: 1.0, colorIndex: 2),
    _BubbleSpec(cx: 0.50, cy: 0.62, rx: 0.15, ry: 0.12, radius: 0.15, phase: 5.0, speed: 1.0, colorIndex: 0),
    _BubbleSpec(cx: 0.82, cy: 0.78, rx: 0.11, ry: 0.10, radius: 0.16, phase: 0.7, speed: 2.0, colorIndex: 2),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final base = math.min(size.width, size.height);
    final t = progress * math.pi * 2;
    final centers = <Offset>[];
    final radii = <double>[];

    for (var i = 0; i < _specs.length; i++) {
      final s = _specs[i];
      final r = (s.radius * base).clamp(16.0, 88.0);
      final phase = s.phase + seed * 0.73;
      final rawX = (s.cx + math.sin(t * s.speed + phase) * s.rx) * size.width;
      final rawY = (s.cy + math.cos(t * s.speed + phase * 1.17) * s.ry) * size.height;
      // Keep every bubble strictly inside container bounds (including soft blur halo).
      final pad = r + 10.0;
      final x = rawX.clamp(pad, math.max(pad, size.width - pad)).toDouble();
      final y = rawY.clamp(pad, math.max(pad, size.height - pad)).toDouble();
      centers.add(Offset(x, y));
      radii.add(r);
    }

    // Group metaballs by color so overlapping circles and concave Bezier necks
    // melt into one silky organic shape inside each saved layer (zero harsh seams).
    final colorGroups = <int, List<int>>{};
    for (var i = 0; i < _specs.length; i++) {
      colorGroups.putIfAbsent(_specs[i].colorIndex, () => []).add(i);
    }

    for (final entry in colorGroups.entries) {
      final color = colors[entry.key];
      final group = entry.value;
      final groupPath = Path();
      for (final i in group) {
        groupPath.addOval(Rect.fromCircle(center: centers[i], radius: radii[i]));
      }
      // Add smooth concave tangent necks connecting nearby bubbles in the same cluster.
      for (var a = 0; a < group.length; a++) {
        for (var b = a + 1; b < group.length; b++) {
          final i = group[a];
          final j = group[b];
          final bridge = _metaballNeck(centers[i], radii[i], centers[j], radii[j]);
          if (bridge != null) {
            groupPath.addPath(bridge, Offset.zero);
          }
        }
      }
      // Softly draw the merged organic shape using a gentle blur for a liquid-glass glow.
      canvas.drawPath(
        groupPath,
        Paint()
          ..color = color
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
      canvas.drawPath(
        groupPath,
        Paint()..color = color.withValues(alpha: color.a * 0.42),
      );
    }

    // Delicate glossy floating micro-bubbles (no harsh outlines crossing text).
    final speckColor = Colors.white.withValues(alpha: dark ? 0.14 : 0.34);
    for (var i = 0; i < centers.length; i++) {
      final c = centers[i];
      final r = radii[i] * 0.24;
      final angle = t * (i.isEven ? 1 : -1) + i * 1.1;
      final offset = Offset(math.cos(angle) * radii[i] * 0.65, math.sin(angle) * radii[i] * 0.65);
      final bubblePos = Offset(
        (c.dx + offset.dx).clamp(r + 6.0, math.max(r + 6.0, size.width - r - 6.0)).toDouble(),
        (c.dy + offset.dy).clamp(r + 6.0, math.max(r + 6.0, size.height - r - 6.0)).toDouble(),
      );
      canvas.drawCircle(
        bubblePos,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.35),
            colors: [
              speckColor,
              colors[_specs[i].colorIndex].withValues(alpha: dark ? 0.08 : 0.12),
              Colors.transparent,
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(Rect.fromCircle(center: bubblePos, radius: r)),
      );
    }
  }

  Path? _metaballNeck(Offset c1, double r1, Offset c2, double r2) {
    final diff = c2 - c1;
    final d = diff.distance;
    final maxDist = (r1 + r2) * 1.85;
    if (d <= (r1 - r2).abs() || d >= maxDist || d <= 1.0) return null;
    final unit = diff / d;
    final normal = Offset(-unit.dy, unit.dx);
    final t = ((d - (r1 + r2) * 0.35) / (maxDist - (r1 + r2) * 0.35)).clamp(0.0, 1.0);
    final pinch = 0.72 - 0.52 * t;
    final p1a = c1 + normal * (r1 * 0.72);
    final p1b = c1 - normal * (r1 * 0.72);
    final p2a = c2 + normal * (r2 * 0.72);
    final p2b = c2 - normal * (r2 * 0.72);
    final mid = Offset.lerp(c1, c2, 0.5)!;
    final ctrlA = mid + normal * (math.min(r1, r2) * pinch);
    final ctrlB = mid - normal * (math.min(r1, r2) * pinch);

    return Path()
      ..moveTo(p1a.dx, p1a.dy)
      ..quadraticBezierTo(ctrlA.dx, ctrlA.dy, p2a.dx, p2a.dy)
      ..lineTo(p2b.dx, p2b.dy)
      ..quadraticBezierTo(ctrlB.dx, ctrlB.dy, p1b.dx, p1b.dy)
      ..close();
  }

  @override
  bool shouldRepaint(covariant _BubbleMetaballPainter old) =>
      old.progress != progress || old.dark != dark || old.seed != seed;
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
            ? 'Tap a bubble to enter manually (max 23:59:59)'
            : 'برای ورود دستی روی حباب عدد بزن (سقف ۲۳:۵۹:۵۹)';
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
