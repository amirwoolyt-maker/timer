// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tactile, teenager-friendly stadium capsule with press bounce,
/// glowing gradient selection state, optional icon, and live count badge.
class AnimatedCapsule extends StatefulWidget {
  const AnimatedCapsule({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.badgeText,
    this.accentColor,
    this.enabled = true,
    this.compact = false,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final String? badgeText;
  final Color? accentColor;
  final bool enabled;
  final bool compact;

  @override
  State<AnimatedCapsule> createState() => _AnimatedCapsuleState();
}

class _AnimatedCapsuleState extends State<AnimatedCapsule> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || widget.onTap == null) return;
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = widget.accentColor ?? scheme.primary;
    final secondary = Color.lerp(accent, scheme.tertiary, .42) ?? accent;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 190);
    final interactive = widget.enabled && widget.onTap != null;
    final fg = widget.selected
        ? scheme.onPrimary
        : (interactive
              ? scheme.onSurface
              : scheme.onSurface.withValues(alpha: .42));

    return Semantics(
      button: true,
      selected: widget.selected,
      enabled: interactive,
      label: widget.label,
      child: AnimatedScale(
        scale: _pressed && !reduceMotion ? 0.94 : 1.0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 110),
        curve: Curves.easeOutBack,
        child: Material(
          color: Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            onTap: interactive
                ? () {
                    HapticFeedback.selectionClick();
                    widget.onTap?.call();
                  }
                : null,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            customBorder: const StadiumBorder(),
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 11 : 14,
                vertical: widget.compact ? 7 : 9,
              ),
              decoration: ShapeDecoration(
                shape: StadiumBorder(
                  side: BorderSide(
                    color: widget.selected
                        ? accent.withValues(alpha: .9)
                        : accent.withValues(alpha: dark ? .28 : .22),
                    width: widget.selected ? 1.2 : 1.0,
                  ),
                ),
                gradient: widget.selected
                    ? LinearGradient(
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                        colors: [accent, secondary],
                      )
                    : null,
                color: widget.selected
                    ? null
                    : scheme.surface.withValues(alpha: dark ? .78 : .86),
                shadows: widget.selected
                    ? [
                        BoxShadow(
                          color: accent.withValues(alpha: dark ? .36 : .26),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    AnimatedScale(
                      scale: widget.selected && !reduceMotion ? 1.12 : 1.0,
                      duration: duration,
                      curve: Curves.easeOutBack,
                      child: Icon(
                        widget.icon,
                        size: widget.compact ? 15 : 17,
                        color: widget.selected ? fg : accent,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: widget.compact ? 12 : 12.5,
                        fontWeight: widget.selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                  if (widget.badgeText != null &&
                      widget.badgeText!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    AnimatedContainer(
                      duration: duration,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: widget.selected
                            ? scheme.onPrimary.withValues(alpha: .20)
                            : accent.withValues(alpha: dark ? .20 : .13),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        widget.badgeText!,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: widget.selected ? fg : accent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CapsuleSegment<T> {
  const CapsuleSegment({
    required this.value,
    required this.label,
    this.icon,
    this.key,
  });
  final T value;
  final String label;
  final IconData? icon;
  final Key? key;
}

/// Frosted stadium segmented control with a smoothly sliding glowing active pill.
class AnimatedCapsuleSegmented<T> extends StatelessWidget {
  const AnimatedCapsuleSegmented({
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final List<CapsuleSegment<T>> segments;
  final T selected;
  final ValueChanged<T>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    assert(segments.isNotEmpty);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = scheme.primary;
    final secondary = Color.lerp(accent, scheme.tertiary, .42) ?? accent;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 240);
    final activeIndex = segments
        .indexWhere((s) => s.value == selected)
        .clamp(0, segments.length - 1);
    final alignmentX = segments.length == 1
        ? 0.0
        : -1.0 + (2.0 * activeIndex) / (segments.length - 1);
    final interactive = enabled && onChanged != null;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        color: scheme.surface.withValues(alpha: dark ? .82 : .88),
        shape: StadiumBorder(
          side: BorderSide(color: accent.withValues(alpha: dark ? .26 : .20)),
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: AlignmentDirectional(alignmentX, 0),
              duration: duration,
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / segments.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: [accent, secondary],
                    ),
                    shadows: [
                      BoxShadow(
                        color: accent.withValues(alpha: dark ? .35 : .24),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: segments.map((segment) {
              final isSelected = segment.value == selected;
              final fg = isSelected
                  ? scheme.onPrimary
                  : (interactive
                        ? scheme.onSurface
                        : scheme.onSurface.withValues(alpha: .45));
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: isSelected,
                  enabled: interactive,
                  label: segment.label,
                  child: InkWell(
                    key: segment.key,
                    customBorder: const StadiumBorder(),
                    onTap: interactive && !isSelected
                        ? () {
                            HapticFeedback.selectionClick();
                            onChanged?.call(segment.value);
                          }
                        : null,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: segments.length >= 3 ? 5 : 8,
                        vertical: 10,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (segment.icon != null) ...[
                              Icon(segment.icon, size: 16, color: fg),
                              SizedBox(width: segments.length >= 3 ? 4 : 5),
                            ],
                            Text(
                              segment.label,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: isSelected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

/// Glowing floating stadium CTA capsule with spring press bounce.
class GlowingActionCapsule extends StatefulWidget {
  const GlowingActionCapsule({
    required this.label,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  State<GlowingActionCapsule> createState() => _GlowingActionCapsuleState();
}

class _GlowingActionCapsuleState extends State<GlowingActionCapsule> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = scheme.primary;
    final secondary = Color.lerp(accent, scheme.tertiary, .45) ?? accent;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onPressed != null;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: AnimatedScale(
        scale: _pressed && !reduceMotion ? 0.94 : 1.0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 110),
        curve: Curves.easeOutBack,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: enabled
                  ? [accent, secondary]
                  : [
                      scheme.onSurface.withValues(alpha: .16),
                      scheme.onSurface.withValues(alpha: .12),
                    ],
            ),
            shadows: enabled
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: dark ? .45 : .34),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: enabled
                  ? () {
                      HapticFeedback.lightImpact();
                      widget.onPressed?.call();
                    }
                  : null,
              onTapDown: (_) {
                if (enabled) setState(() => _pressed = true);
              },
              onTapUp: (_) => setState(() => _pressed = false),
              onTapCancel: () => setState(() => _pressed = false),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(widget.icon, size: 20, color: scheme.onPrimary),
                    const SizedBox(width: 8),
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact rounded mini-capsule tag for categories, priorities, dates & ranks.
class MiniCapsuleBadge extends StatelessWidget {
  const MiniCapsuleBadge({
    required this.label,
    required this.color,
    this.icon,
    super.key,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? .16 : .11),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: dark ? .34 : .26)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Smoothly animates numeric dashboard counters when values change.
class AnimatedCountText extends StatelessWidget {
  const AnimatedCountText({
    required this.value,
    required this.formatter,
    this.style,
    super.key,
  });

  final int value;
  final String Function(int value) formatter;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Text(formatter(value), style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.toDouble()),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) =>
          Text(formatter(animated.round()), style: style),
    );
  }
}
