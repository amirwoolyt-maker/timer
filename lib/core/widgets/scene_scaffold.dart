// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../state/app_state.dart';
import '../theme/app_scenes.dart';
import '../theme/app_theme.dart';

/// Shared scaffold wrapper for pushed sub-pages so the active illustrated scene
/// and edge-to-edge system bar handling remain consistent across every route.
class SceneScaffold extends ConsumerStatefulWidget {
  const SceneScaffold({
    required this.body,
    this.title,
    this.actions,
    this.appBar,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.resizeToAvoidBottomInset = true,
    this.maxWidth = 720,
    super.key,
  });

  final Widget body;
  final String? title;
  final List<Widget>? actions;
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;
  final bool resizeToAvoidBottomInset;
  final double? maxWidth;

  @override
  ConsumerState<SceneScaffold> createState() => _SceneScaffoldState();
}

class _SceneScaffoldState extends ConsumerState<SceneScaffold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    value: 0.15,
    duration: const Duration(seconds: 5),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ambient.stop();
    } else if (!_ambient.isAnimating && _ambient.value < 0.85) {
      _ambient.animateTo(0.85, curve: Curves.easeInOut);
    }
  }

  @override
  void dispose() {
    _ambient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = ref.watch(appSceneProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bar =
        widget.appBar ??
        (widget.title != null
            ? AppBar(
                title: Text(widget.title!),
                actions: widget.actions,
                backgroundColor: scene
                    .solidSurface(dark)
                    .withValues(alpha: dark ? .52 : .65),
                systemOverlayStyle: buildSystemOverlayStyle(
                  dark: dark,
                  scene: scene,
                ),
              )
            : null);

    Widget content = widget.body;
    if (widget.maxWidth != null) {
      final viewportW = MediaQuery.sizeOf(context).width;
      final resolvedMaxWidth = widget.maxWidth == 720 && viewportW >= 960
          ? 1120.0
          : widget.maxWidth!;
      content = Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: resolvedMaxWidth),
          child: content,
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _ambient,
            builder: (context, _) => SceneBackground(
              scene: scene,
              progress: _ambient.value,
              dark: dark,
            ),
          ),
        ),
        Scaffold(
          backgroundColor: Colors.transparent,
          extendBody: true,
          resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
          appBar: bar,
          floatingActionButton: widget.floatingActionButton,
          bottomNavigationBar: widget.bottomNavigationBar,
          body: content,
        ),
      ],
    );
  }
}
