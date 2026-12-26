import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Pure-Flutter professional circular profile photo cropper & editor.
/// Supports gallery/camera picking, pinch-zoom, pan, rotation, brightness,
/// contrast tint, ring border frame selection, and 512x512 PNG export.
class AvatarPhotoEditor extends StatefulWidget {
  const AvatarPhotoEditor({
    required this.initialFile,
    required this.outputName,
    this.english = false,
    super.key,
  });

  final File initialFile;
  final String outputName;
  final bool english;

  static Future<String?> pickAndEdit(
    BuildContext context, {
    required ImageSource source,
    required String outputName,
    bool english = false,
  }) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 92,
    );
    if (picked == null || !context.mounted) return null;
    return Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        fullscreenDialog: true,
        builder: (_) => AvatarPhotoEditor(
          initialFile: File(picked.path),
          outputName: outputName,
          english: english,
        ),
      ),
    );
  }

  @override
  State<AvatarPhotoEditor> createState() => _AvatarPhotoEditorState();
}

class _AvatarPhotoEditorState extends State<AvatarPhotoEditor> {
  final _captureKey = GlobalKey();
  final _transform = TransformationController();
  double _rotation = 0.0;
  double _brightness = 1.0;
  double _saturation = 1.0;
  int _ringIndex = 0;
  bool _saving = false;
  bool _showGrid = true;

  static const _ringColors = <Color>[
    Color(0xFF10B981),
    Color(0xFFA78BFA),
    Color(0xFFF5B942),
    Color(0xFFFB7185),
    Color(0xFF38BDF8),
    Colors.white,
    Colors.transparent,
  ];

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _transform.value = Matrix4.identity();
      _rotation = 0.0;
      _brightness = 1.0;
      _saturation = 1.0;
      _ringIndex = 0;
    });
  }

  void _rotate90() {
    setState(() {
      _rotation = ((_rotation + 90) % 360);
      if (_rotation > 180) _rotation -= 360;
    });
  }

  ColorFilter _buildColorFilter() {
    // Combined brightness + saturation matrix.
    final b = _brightness;
    final s = _saturation;
    final invSat = 1 - s;
    const rW = 0.2126, gW = 0.7152, bW = 0.0722;
    return ColorFilter.matrix([
      (invSat * rW + s) * b, invSat * gW * b, invSat * bW * b, 0, 0,
      invSat * rW * b, (invSat * gW + s) * b, invSat * bW * b, 0, 0,
      invSat * rW * b, invSat * gW * b, (invSat * bW + s) * b, 0, 0,
      0, 0, 0, 1, 0,
    ]);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _showGrid = false;
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          _captureKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return;
      final pixelRatio = (512.0 / boundary.size.width).clamp(1.0, 3.0);
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) return;

      final dir = await getApplicationDocumentsDirectory();
      final avatarsDir = Directory('${dir.path}${Platform.pathSeparator}avatars');
      if (!avatarsDir.existsSync()) {
        avatarsDir.createSync(recursive: true);
      }
      final safeName = widget.outputName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final outFile = File(
        '${avatarsDir.path}${Platform.pathSeparator}${safeName}_$stamp.png',
      );
      await outFile.writeAsBytes(data.buffer.asUint8List(), flush: true);
      if (mounted) Navigator.of(context).pop(outFile.path);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.english
                  ? 'Could not save photo. Try another image.'
                  : 'ذخیرهٔ عکس انجام نشد؛ تصویر دیگری امتحان کن.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _showGrid = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = widget.english;
    final ringColor = _ringColors[_ringIndex];
    final size = (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 340.0);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0E),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(en ? 'Adjust profile photo' : 'تنظیم حرفه‌ای عکس پروفایل'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _reset,
            child: Text(en ? 'Reset' : 'بازنشانی'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            children: [
              Text(
                en
                    ? 'Pinch to zoom and drag to center your face.'
                    : 'با دو انگشت زوم کن و تصویر را داخل دایره تنظیم کن.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              const SizedBox(height: 18),
              Center(
                child: RepaintBoundary(
                  key: _captureKey,
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF151822),
                      border: ringColor == Colors.transparent
                          ? null
                          : Border.all(color: ringColor, width: 5),
                    ),
                    child: ClipOval(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          InteractiveViewer(
                            transformationController: _transform,
                            minScale: 0.8,
                            maxScale: 4.5,
                            boundaryMargin: const EdgeInsets.all(240),
                            child: Transform.rotate(
                              angle: _rotation * math.pi / 180,
                              child: ColorFiltered(
                                colorFilter: _buildColorFilter(),
                                child: Image.file(
                                  widget.initialFile,
                                  fit: BoxFit.cover,
                                  width: size,
                                  height: size,
                                ),
                              ),
                            ),
                          ),
                          if (_showGrid)
                            const IgnorePointer(
                              child: CustomPaint(painter: _CropGridPainter()),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              _EditorSlider(
                icon: Icons.rotate_right_rounded,
                label: en ? 'Rotation' : 'چرخش',
                valueText: '${_rotation.round()}°',
                value: _rotation,
                min: -180,
                max: 180,
                onChanged: (v) => setState(() => _rotation = v),
                trailing: IconButton(
                  tooltip: en ? 'Rotate 90°' : 'چرخش ۹۰ درجه',
                  onPressed: _rotate90,
                  icon: const Icon(Icons.rotate_90_degrees_cw_rounded, color: Colors.white),
                ),
              ),
              _EditorSlider(
                icon: Icons.brightness_6_rounded,
                label: en ? 'Brightness' : 'روشنایی',
                valueText: '${(_brightness * 100).round()}%',
                value: _brightness,
                min: 0.55,
                max: 1.45,
                onChanged: (v) => setState(() => _brightness = v),
              ),
              _EditorSlider(
                icon: Icons.palette_outlined,
                label: en ? 'Saturation' : 'غلظت رنگ',
                valueText: '${(_saturation * 100).round()}%',
                value: _saturation,
                min: 0.0,
                max: 1.6,
                onChanged: (v) => setState(() => _saturation = v),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    en ? 'Frame ring:' : 'قاب رنگی:',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: List.generate(_ringColors.length, (i) {
                        final c = _ringColors[i];
                        final selected = i == _ringIndex;
                        return InkWell(
                          onTap: () => setState(() => _ringIndex = i),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c == Colors.transparent
                                  ? Colors.white12
                                  : c,
                              border: Border.all(
                                color: selected ? Colors.white : Colors.white24,
                                width: selected ? 2.5 : 1,
                              ),
                            ),
                            child: c == Colors.transparent
                                ? const Icon(Icons.block, size: 15, color: Colors.white70)
                                : selected
                                ? const Icon(Icons.check, size: 15, color: Colors.black87)
                                : null,
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(
                    _saving
                        ? (en ? 'Saving…' : 'در حال ذخیره…')
                        : (en ? 'Save profile photo' : 'ذخیره عکس پروفایل'),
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

class _EditorSlider extends StatelessWidget {
  const _EditorSlider({
    required this.icon,
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, color: Colors.white70, size: 19),
          const SizedBox(width: 8),
          SizedBox(
            width: 68,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 42,
            child: Text(
              valueText,
              textAlign: TextAlign.end,
              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _CropGridPainter extends CustomPainter {
  const _CropGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .28)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(size.width / 3, 0),
      Offset(size.width / 3, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 2 / 3, 0),
      Offset(size.width * 2 / 3, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(0, size.height / 3),
      Offset(size.width, size.height / 3),
      paint,
    );
    canvas.drawLine(
      Offset(0, size.height * 2 / 3),
      Offset(size.width, size.height * 2 / 3),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
