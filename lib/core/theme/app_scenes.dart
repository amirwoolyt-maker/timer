// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'package:flutter/material.dart';

enum AppScene { cosmic, lantern, halloween, nowruz, anime, kawaii, ocean }

/// Stable identifiers are saved locally; unknown future/old values stay usable.
AppScene sceneFromId(String? value) => AppScene.values.firstWhere(
  (scene) => scene.name == value,
  orElse: () => AppScene.cosmic,
);

extension AppSceneDetails on AppScene {
  String get title => switch (this) {
    AppScene.cosmic => 'کهکشان',
    AppScene.lantern => 'شب فانوس‌ها',
    AppScene.halloween => 'هالووین',
    AppScene.nowruz => 'جشن نوروز',
    AppScene.anime => 'دنیای انیمه',
    AppScene.kawaii => 'دنیای کاوایی',
    AppScene.ocean => 'آرامش اقیانوس',
  };
  String get titleEn => switch (this) {
    AppScene.cosmic => 'Cosmic',
    AppScene.lantern => 'Lantern festival',
    AppScene.halloween => 'Halloween',
    AppScene.nowruz => 'Nowruz garden',
    AppScene.anime => 'Anime world',
    AppScene.kawaii => 'Kawaii dreams',
    AppScene.ocean => 'Ocean calm',
  };
  String get description => switch (this) {
    AppScene.cosmic => 'سحابی درخشان، شهاب‌سنگ و آسمان پرستاره',
    AppScene.lantern => 'فانوس‌های طلایی، ماه کامل و کوهستان رویایی',
    AppScene.halloween => 'کدوهای درخشان، قلعه جادویی و کرم‌های شب‌تاب',
    AppScene.nowruz => 'باغ بهاری، شکوفه‌ها و سفرهٔ نوروزی',
    AppScene.anime => 'اتاق مطالعه انیمه‌ای، پشت‌بام مدرسه و گلبرگ ساکورا',
    AppScene.kawaii => 'پاستلی و فانتزی؛ ابرهای صورتی، قلب و ستاره',
    AppScene.ocean => 'اعماق فیروزه‌ای، حباب‌های درخشان و نور خورشید',
  };
  String get descriptionEn => switch (this) {
    AppScene.cosmic => 'Glowing nebula, shooting stars and cosmic skies',
    AppScene.lantern => 'Golden sky lanterns, moonrise and misty peaks',
    AppScene.halloween => 'Glowing pumpkins, magic castle and fireflies',
    AppScene.nowruz => 'Spring blossoms, lush garden and Nowruz glow',
    AppScene.anime => 'Lo-fi anime study room, rooftop sky and sakura petals',
    AppScene.kawaii => 'Pastel clouds, dreamy sparkles and floating hearts',
    AppScene.ocean => 'Turquoise depths, rising bubbles and sunlit rays',
  };
  IconData get icon => switch (this) {
    AppScene.cosmic => Icons.auto_awesome_rounded,
    AppScene.lantern => Icons.festival_rounded,
    AppScene.halloween => Icons.nights_stay_rounded,
    AppScene.nowruz => Icons.local_florist_rounded,
    AppScene.anime => Icons.animation_rounded,
    AppScene.kawaii => Icons.favorite_rounded,
    AppScene.ocean => Icons.waves_rounded,
  };
  String assetPath(bool dark) =>
      'assets/themes/${name}_${dark ? 'dark' : 'light'}.webp';

  Color get accent => switch (this) {
    AppScene.cosmic => const Color(0xFF2DD4BF),
    AppScene.lantern => const Color(0xFFF6C46A),
    AppScene.halloween => const Color(0xFFFF9F4A),
    AppScene.nowruz => const Color(0xFF4ADE80),
    AppScene.anime => const Color(0xFFD0A8FF),
    AppScene.kawaii => const Color(0xFFFF9CD0),
    AppScene.ocean => const Color(0xFF5CE1F5),
  };

  Color get lightAccent => switch (this) {
    AppScene.cosmic => const Color(0xFF0F766E),
    AppScene.lantern => const Color(0xFFB44C2A),
    AppScene.halloween => const Color(0xFFB3470E),
    AppScene.nowruz => const Color(0xFF157347),
    AppScene.anime => const Color(0xFF5B3EA8),
    AppScene.kawaii => const Color(0xFFB02E6E),
    AppScene.ocean => const Color(0xFF0E6D82),
  };

  Color secondaryAccent(bool dark) => dark
      ? switch (this) {
          AppScene.cosmic => const Color(0xFF818CF8),
          AppScene.lantern => const Color(0xFFFB7185),
          AppScene.halloween => const Color(0xFFC084FC),
          AppScene.nowruz => const Color(0xFFFBBF24),
          AppScene.anime => const Color(0xFFF472B6),
          AppScene.kawaii => const Color(0xFFC4B5FD),
          AppScene.ocean => const Color(0xFF38BDF8),
        }
      : switch (this) {
          AppScene.cosmic => const Color(0xFF4F46E5),
          AppScene.lantern => const Color(0xFFD97706),
          AppScene.halloween => const Color(0xFF7C3AED),
          AppScene.nowruz => const Color(0xFF0D9488),
          AppScene.anime => const Color(0xFF2563EB),
          AppScene.kawaii => const Color(0xFF9333EA),
          AppScene.ocean => const Color(0xFF0284C7),
        };

  Color background(bool dark) => dark
      ? switch (this) {
          AppScene.cosmic => const Color(0xFF090B14),
          AppScene.lantern => const Color(0xFF190E16),
          AppScene.halloween => const Color(0xFF140D1E),
          AppScene.nowruz => const Color(0xFF0B1A16),
          AppScene.anime => const Color(0xFF121226),
          AppScene.kawaii => const Color(0xFF211428),
          AppScene.ocean => const Color(0xFF071926),
        }
      : switch (this) {
          AppScene.cosmic => const Color(0xFFF1F7F8),
          AppScene.lantern => const Color(0xFFFFF4E6),
          AppScene.halloween => const Color(0xFFFFF2E6),
          AppScene.nowruz => const Color(0xFFEDF9F0),
          AppScene.anime => const Color(0xFFEEF5FF),
          AppScene.kawaii => const Color(0xFFFFEFF7),
          AppScene.ocean => const Color(0xFFEAF8FC),
        };

  List<Color> backdropFallback(bool dark) => dark
      ? [
          Color.alphaBlend(
            secondaryAccent(true).withValues(alpha: .22),
            background(true),
          ),
          background(true),
        ]
      : [
          Color.alphaBlend(
            secondaryAccent(false).withValues(alpha: .10),
            background(false),
          ),
          background(false),
        ];

  /// Opaque surface for dialogs, menus and bottom sheets where readability must be absolute.
  Color solidSurface(bool dark) => Color.alphaBlend(
    (dark ? Colors.white : Colors.white).withValues(alpha: dark ? .085 : .92),
    background(dark),
  );

  /// Semi-translucent glassmorphic surface so illustrated themes remain vivid behind cards.
  Color surface(bool dark) => solidSurface(dark).withValues(
    alpha: dark ? .78 : .83,
  );

  Color borderColor(bool dark) =>
      (dark ? accent : lightAccent).withValues(alpha: dark ? .24 : .18);

  /// Scene-aware hero gradient for greeting cards and headers in both Dark & Light modes.
  List<Color> heroGradient(bool dark) {
    final primary = dark ? accent : lightAccent;
    final secondary = secondaryAccent(dark);
    if (dark) {
      return [
        Color.alphaBlend(primary.withValues(alpha: .30), background(true))
            .withValues(alpha: .88),
        Color.alphaBlend(secondary.withValues(alpha: .24), background(true))
            .withValues(alpha: .84),
      ];
    }
    return [
      primary.withValues(alpha: .90),
      Color.lerp(primary, secondary, .55)!.withValues(alpha: .88),
    ];
  }
}

/// Decorative art only: excluded from accessibility and input. Passing progress
/// from the shell keeps one shared, reduce-motion-aware animation controller.
/// Keeps a single CustomPaint descendant for live particle effects over the
/// static illustrated artwork RepaintBoundary.
class SceneBackground extends StatelessWidget {
  const SceneBackground({
    required this.scene,
    this.progress = 0,
    this.dark = true,
    this.preview = false,
    super.key,
  });
  final AppScene scene;
  final double progress;
  final bool dark;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final effectiveProgress =
        MediaQuery.maybeOf(context)?.disableAnimations == true
        ? 0.0
        : progress;
    final base = scene.background(dark);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          alignment: Alignment.topLeft,
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: scene.backdropFallback(dark),
                  ),
                ),
                child: Stack(
                  alignment: Alignment.topLeft,
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      scene.assetPath(dark),
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      gaplessPlayback: true,
                      cacheWidth: preview ? 380 : 762,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.36, 0.74, 1.0],
                          colors: dark
                              ? [
                                  base.withValues(alpha: preview ? .08 : .30),
                                  base.withValues(alpha: preview ? .04 : .22),
                                  base.withValues(alpha: preview ? .18 : .42),
                                  base.withValues(alpha: preview ? .36 : .62),
                                ]
                              : [
                                  base.withValues(alpha: preview ? .05 : .24),
                                  base.withValues(alpha: preview ? .03 : .18),
                                  base.withValues(alpha: preview ? .14 : .34),
                                  base.withValues(alpha: preview ? .28 : .48),
                                ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(
                painter: _SceneParticlePainter(
                  scene,
                  effectiveProgress,
                  dark,
                  preview,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SceneParticlePainter extends CustomPainter {
  const _SceneParticlePainter(
    this.scene,
    this.progress,
    this.dark,
    this.preview,
  );
  final AppScene scene;
  final double progress;
  final bool dark, preview;

  double get _phase => progress * math.pi * 2;
  double get _drift => math.sin(_phase);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 400, size.height / 800);
    switch (scene) {
      case AppScene.cosmic:
        _paintCosmic(canvas);
      case AppScene.lantern:
        _paintLantern(canvas);
      case AppScene.halloween:
        _paintHalloween(canvas);
      case AppScene.nowruz:
        _paintNowruz(canvas);
      case AppScene.anime:
        _paintAnime(canvas);
      case AppScene.kawaii:
        _paintKawaii(canvas);
      case AppScene.ocean:
        _paintOcean(canvas);
    }
    canvas.restore();
  }

  void _paintSparkle(Canvas c, Offset p, double r, Color color) {
    final path = Path()
      ..moveTo(p.dx, p.dy - r)
      ..quadraticBezierTo(p.dx, p.dy, p.dx + r, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + r)
      ..quadraticBezierTo(p.dx, p.dy, p.dx - r, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - r)
      ..close();
    c.drawPath(path, Paint()..color = color);
  }

  void _paintPetal(
    Canvas c,
    Offset p,
    double size,
    double angle,
    Color color,
  ) {
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(angle);
    final path = Path()
      ..moveTo(0, -size)
      ..cubicTo(size * .9, -size * .4, size * .8, size * .6, 0, size)
      ..cubicTo(-size * .8, size * .6, -size * .9, -size * .4, 0, -size)
      ..close();
    c.drawPath(path, Paint()..color = color);
    c.restore();
  }

  void _paintHeart(Canvas c, Offset p, double scale, Color color) {
    c.save();
    c.translate(p.dx, p.dy);
    c.scale(scale);
    final path = Path()
      ..moveTo(0, 8)
      ..cubicTo(-16, -2, -8, -14, 0, -6)
      ..cubicTo(8, -14, 16, -2, 0, 8)
      ..close();
    c.drawPath(path, Paint()..color = color);
    c.restore();
  }

  void _paintCosmic(Canvas c) {
    final random = math.Random(2026);
    final count = preview ? 26 : 52;
    for (var i = 0; i < count; i++) {
      final x = random.nextDouble() * 400;
      final y = random.nextDouble() * 760;
      final r = 0.8 + random.nextDouble() * 1.8;
      final twinkle = 0.25 + 0.65 * (0.5 + 0.5 * math.sin(_phase + i * 1.3));
      final tint = i % 5 == 0
          ? scene.accent
          : (dark ? const Color(0xFFE0F2FE) : const Color(0xFF0F766E));
      final color = tint.withValues(alpha: twinkle * (dark ? .85 : .5));
      if (i % 7 == 0) {
        _paintSparkle(c, Offset(x, y), r * 3.0, color);
      } else {
        c.drawCircle(Offset(x, y), r, Paint()..color = color);
      }
    }
    // Diagonal shooting star sweeping smoothly across upper sky.
    final t = (progress * 1.6) % 1.0;
    final start = Offset(340 - t * 230, 80 + t * 145);
    final tail = start + const Offset(56, -34);
    final shootAlpha = math.sin(t * math.pi) * (dark ? .8 : .45);
    final shootColor = (dark ? Colors.white : scene.lightAccent).withValues(
      alpha: shootAlpha,
    );
    c.drawLine(
      start,
      tail,
      Paint()
        ..shader = LinearGradient(
          colors: [shootColor, Colors.transparent],
        ).createShader(Rect.fromPoints(start, tail))
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    c.drawCircle(start, 2.2, Paint()..color = shootColor);
  }

  void _paintLantern(Canvas c) {
    final random = math.Random(709);
    final count = preview ? 18 : 34;
    for (var i = 0; i < count; i++) {
      final baseX = random.nextDouble() * 400;
      final baseY = random.nextDouble() * 800;
      final speed = 0.35 + (i % 4) * 0.18;
      final y = (baseY - progress * 220 * speed) % 820;
      final drawY = y < 0 ? y + 820 : y;
      final x = baseX + math.sin(_phase + i) * (8 + i % 7);
      final r = 1.4 + (i % 3) * 0.9;
      final pulse = 0.35 + 0.55 * (0.5 + 0.5 * math.sin(_phase * 1.4 + i));
      final ember = i.isEven
          ? const Color(0xFFFFD580)
          : const Color(0xFFFF965A);
      final glowColor = ember.withValues(alpha: pulse * (dark ? .35 : .24));
      c.drawCircle(Offset(x, drawY), r * 3.6, Paint()..color = glowColor);
      c.drawCircle(
        Offset(x, drawY),
        r,
        Paint()..color = ember.withValues(alpha: pulse * (dark ? .88 : .65)),
      );
    }
  }

  void _paintHalloween(Canvas c) {
    final random = math.Random(1031);
    final count = preview ? 16 : 30;
    for (var i = 0; i < count; i++) {
      final bx = random.nextDouble() * 400;
      final by = 90 + random.nextDouble() * 680;
      final x = bx + math.sin(_phase + i * 1.7) * 16;
      final y = by + math.cos(_phase + i * 1.3) * 14;
      final pulse = 0.2 + 0.75 * (0.5 + 0.5 * math.sin(_phase * 1.5 + i * 2.1));
      final color = i % 3 == 0
          ? const Color(0xFFC084FC)
          : const Color(0xFFFFB454);
      final r = 1.6 + (i % 3) * 0.8;
      c.drawCircle(
        Offset(x, y),
        r * 4.2,
        Paint()..color = color.withValues(alpha: pulse * (dark ? .26 : .18)),
      );
      c.drawCircle(
        Offset(x, y),
        r,
        Paint()..color = color.withValues(alpha: pulse * (dark ? .9 : .65)),
      );
    }
  }

  void _paintNowruz(Canvas c) {
    final random = math.Random(1405);
    final count = preview ? 16 : 30;
    for (var i = 0; i < count; i++) {
      final bx = random.nextDouble() * 400;
      final by = random.nextDouble() * 800;
      final y = (by + progress * 150 * (0.5 + (i % 3) * 0.25)) % 820;
      final x = (bx + progress * 75 + math.sin(_phase + i) * 14) % 410;
      final angle = _phase * 0.7 + i * 0.9;
      final color = i % 3 == 0
          ? const Color(0xFFFFC7DB)
          : i % 3 == 1
          ? const Color(0xFFFFF3C4)
          : const Color(0xFFA7F3D0);
      _paintPetal(
        c,
        Offset(x, y),
        3.5 + (i % 3) * 1.2,
        angle,
        color.withValues(alpha: dark ? .72 : .66),
      );
    }
  }

  void _paintAnime(Canvas c) {
    final random = math.Random(2025);
    final count = preview ? 18 : 34;
    for (var i = 0; i < count; i++) {
      final bx = random.nextDouble() * 400;
      final by = random.nextDouble() * 800;
      final speed = 0.5 + (i % 4) * 0.22;
      final y = (by + progress * 180 * speed) % 820;
      final x =
          (bx - progress * 90 * speed + math.sin(_phase + i * 1.1) * 16) % 420;
      final drawX = x < -10 ? x + 420 : x;
      final angle = _phase + i * 1.2;
      final petalColor = i % 4 == 0
          ? const Color(0xFFFFD6E8)
          : const Color(0xFFFFA8CE);
      _paintPetal(
        c,
        Offset(drawX, y),
        3.8 + (i % 3) * 1.3,
        angle,
        petalColor.withValues(alpha: dark ? .78 : .74),
      );
      if (i % 5 == 0) {
        final twinkle = 0.3 + 0.6 * (0.5 + 0.5 * math.sin(_phase + i));
        _paintSparkle(
          c,
          Offset((bx + 60) % 390, (by + 40) % 750),
          4.2,
          (dark ? const Color(0xFFE9D5FF) : Colors.white).withValues(
            alpha: twinkle * .75,
          ),
        );
      }
    }
  }

  void _paintKawaii(Canvas c) {
    final random = math.Random(888);
    final count = preview ? 16 : 28;
    for (var i = 0; i < count; i++) {
      final x = random.nextDouble() * 380 + 10;
      final baseY = random.nextDouble() * 760 + 20;
      final y = baseY + _drift * (6 + i % 8) * (i.isEven ? 1 : -1);
      final pulse = 0.35 + 0.55 * (0.5 + 0.5 * math.sin(_phase + i * 1.4));
      final color = i % 3 == 0
          ? const Color(0xFFFFA6D6)
          : i % 3 == 1
          ? const Color(0xFFC4B5FD)
          : const Color(0xFFFDE68A);
      if (i % 3 == 0) {
        _paintHeart(
          c,
          Offset(x, y),
          0.32 + (i % 2) * 0.14,
          color.withValues(alpha: pulse * (dark ? .72 : .58)),
        );
      } else {
        _paintSparkle(
          c,
          Offset(x, y),
          4.0 + (i % 3) * 1.6,
          color.withValues(alpha: pulse * (dark ? .82 : .65)),
        );
      }
    }
  }

  void _paintOcean(Canvas c) {
    // Soft diagonal underwater sun shafts at the top.
    final rayAlpha = dark ? .07 : .11;
    for (var i = 0; i < 3; i++) {
      final shift = _drift * 10;
      final startX = 65.0 + i * 115 + shift;
      final ray = Path()
        ..moveTo(startX, 0)
        ..lineTo(startX + 42, 0)
        ..lineTo(startX - 55, 420)
        ..lineTo(startX - 110, 420)
        ..close();
      c.drawPath(
        ray,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFFA5F3FC).withValues(alpha: rayAlpha),
              Colors.transparent,
            ],
          ).createShader(const Rect.fromLTWH(0, 0, 400, 420)),
      );
    }
    // Rising translucent bubbles with tiny highlights.
    final random = math.Random(404);
    final count = preview ? 16 : 30;
    for (var i = 0; i < count; i++) {
      final bx = random.nextDouble() * 380 + 10;
      final by = random.nextDouble() * 800;
      final speed = 0.4 + (i % 4) * 0.2;
      final rawY = (by - progress * 240 * speed) % 820;
      final y = rawY < 0 ? rawY + 820 : rawY;
      final x = bx + math.sin(_phase + i) * 7;
      final r = 2.4 + (i % 4) * 1.5;
      final bubbleColor = (dark
              ? const Color(0xFFA5F3FC)
              : const Color(0xFF0E7490))
          .withValues(alpha: dark ? .38 : .32);
      c.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..color = bubbleColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      c.drawCircle(
        Offset(x - r * .3, y - r * .3),
        r * .25,
        Paint()..color = Colors.white.withValues(alpha: dark ? .55 : .6),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SceneParticlePainter oldDelegate) =>
      oldDelegate.scene != scene ||
      oldDelegate.progress != progress ||
      oldDelegate.dark != dark ||
      oldDelegate.preview != preview;
}
