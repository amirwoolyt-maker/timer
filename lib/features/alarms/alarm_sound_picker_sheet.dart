// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/platform/platform_services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import 'alarm_meta.dart';

String formatAlarmClipTime(int milliseconds, {bool english = false}) {
  final seconds = (milliseconds / 1000).floor().clamp(0, 1 << 30);
  final minutes = seconds ~/ 60;
  final remainder = seconds % 60;
  final raw =
      '${minutes.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}';
  return english ? raw : faDigits(raw);
}

class AlarmSoundSelection {
  const AlarmSoundSelection({
    required this.soundType,
    required this.soundTitle,
    this.soundUri,
    this.soundStartMs = 0,
    this.soundEndMs = 0,
    this.soundDurationMs = 0,
  });

  final String soundType;
  final String soundTitle;
  final String? soundUri;
  final int soundStartMs;
  final int soundEndMs;
  final int soundDurationMs;

  AlarmMeta applyTo(AlarmMeta base) => base.copyWith(
    soundType: soundType,
    soundTitle: soundTitle,
    soundUri: soundUri,
    clearSoundUri: soundUri == null,
    soundStartMs: soundStartMs,
    soundEndMs: soundEndMs,
    soundDurationMs: soundDurationMs,
  );
}

/// Shows an interactive sound picker supporting:
/// 1) Android system default alarm/ringtone/notification sounds (`RingtoneManager`)
/// 2) Custom audio files with free start..end trimming (`RangeSlider`)
/// 3) Voice recording with free start..end trimming
/// 4) Resetting to the device default alarm sound
Future<AlarmSoundSelection?> showAlarmSoundPickerSheet({
  required BuildContext context,
  required String alarmId,
  required AlarmMeta currentMeta,
  bool english = false,
}) async {
  return showModalBottomSheet<AlarmSoundSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AlarmSoundPickerSheet(
      alarmId: alarmId,
      currentMeta: currentMeta,
      english: english,
    ),
  );
}

class _AlarmSoundPickerSheet extends StatefulWidget {
  const _AlarmSoundPickerSheet({
    required this.alarmId,
    required this.currentMeta,
    required this.english,
  });

  final String alarmId;
  final AlarmMeta currentMeta;
  final bool english;

  @override
  State<_AlarmSoundPickerSheet> createState() => _AlarmSoundPickerSheetState();
}

class _AlarmSoundPickerSheetState extends State<_AlarmSoundPickerSheet> {
  List<SystemAlarmSound> _systemSounds = const [];
  bool _loadingSounds = true;
  String? _previewingUri;
  String? _statusMessage;
  bool _busy = false;

  String tr(String fa, String en) => widget.english ? en : fa;

  @override
  void initState() {
    super.initState();
    _loadSystemSounds();
  }

  @override
  void dispose() {
    unawaited(PlatformServices.stopRingtonePreview());
    unawaited(PlatformServices.stopAlarmPreview(widget.alarmId));
    super.dispose();
  }

  Future<void> _loadSystemSounds() async {
    if (!PlatformServices.supportsBackgroundAlarms) {
      if (mounted) setState(() => _loadingSounds = false);
      return;
    }
    final sounds = await PlatformServices.listSystemAlarmSounds();
    if (!mounted) return;
    setState(() {
      _systemSounds = sounds;
      _loadingSounds = false;
    });
  }

  Future<void> _togglePreviewSystem(SystemAlarmSound sound) async {
    if (_previewingUri == sound.uri) {
      await PlatformServices.stopRingtonePreview();
      if (mounted) setState(() => _previewingUri = null);
      return;
    }
    await PlatformServices.stopAlarmPreview(widget.alarmId);
    final ok = await PlatformServices.previewRingtoneUri(sound.uri);
    if (!mounted) return;
    setState(() {
      _previewingUri = ok ? sound.uri : null;
      _statusMessage = ok
          ? null
          : tr(
              'پخش پیش‌نمایش این صدا ممکن نشد.',
              'Could not preview this system sound.',
            );
    });
  }

  Future<void> _selectSystemSound(SystemAlarmSound sound) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await PlatformServices.stopRingtonePreview();
      final duration = await PlatformServices.setSystemAlarmSound(
        widget.alarmId,
        uri: sound.uri,
        title: sound.title,
      );
      if (!mounted) return;
      final durationMs = (duration ?? 0).clamp(0, 1 << 30);
      Navigator.pop(
        context,
        AlarmSoundSelection(
          soundType: 'system',
          soundTitle: sound.title,
          soundUri: sound.uri,
          soundStartMs: 0,
          soundEndMs: durationMs,
          soundDurationMs: durationMs,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetToDefault() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await PlatformServices.stopRingtonePreview();
      await PlatformServices.stopAlarmPreview(widget.alarmId);
      await PlatformServices.resetAlarmSound(widget.alarmId);
      if (!mounted) return;
      Navigator.pop(
        context,
        const AlarmSoundSelection(
          soundType: 'default',
          soundTitle: '',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAndTrimCustom({required bool record}) async {
    if (_busy) return;
    if (!PlatformServices.supportsBackgroundAlarms) {
      setState(
        () => _statusMessage = tr(
          'انتخاب و برش فایل صوتی روی اندروید فعال است.',
          'Audio file selection and trimming are available on Android.',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    var editingSound = false;
    var committed = false;
    try {
      await PlatformServices.stopRingtonePreview();
      final pickedName = await PlatformServices.pickAlarmSound(
        widget.alarmId,
        record: record,
      );
      editingSound = pickedName != null;
      if (pickedName == null || !mounted) {
        if (mounted) {
          setState(
            () => _statusMessage = tr(
              'فایلی انتخاب نشد؛ فایل‌منیجر یا ضبط‌صدا را بررسی کن.',
              'No audio was selected.',
            ),
          );
        }
        return;
      }
      final duration = await PlatformServices.alarmSoundDuration(widget.alarmId);
      if (duration == null || duration <= 0 || !mounted) {
        if (mounted) {
          setState(
            () => _statusMessage = tr(
              'مدت فایل خوانده نشد؛ فایل صوتی دیگری انتخاب کن.',
              'Could not read audio duration.',
            ),
          );
        }
        return;
      }
      final range = await showAlarmAudioTrimmerDialog(
        context: context,
        alarmId: widget.alarmId,
        title: pickedName,
        durationMs: duration,
        initialStartMs: 0,
        initialEndMs: duration,
        english: widget.english,
      );
      await PlatformServices.stopAlarmPreview(widget.alarmId);
      if (range == null || !mounted) return;
      final saved = await PlatformServices.setAlarmSoundRange(
        widget.alarmId,
        startMs: range.startMs,
        endMs: range.endMs,
      );
      if (saved) {
        committed = await PlatformServices.finishAlarmSoundEdit(
          widget.alarmId,
          commit: true,
        );
      }
      if (!mounted) return;
      if (committed) {
        Navigator.pop(
          context,
          AlarmSoundSelection(
            soundType: 'custom',
            soundTitle: pickedName,
            soundStartMs: range.startMs,
            soundEndMs: range.endMs,
            soundDurationMs: duration,
          ),
        );
      } else {
        setState(
          () => _statusMessage = tr(
            'ذخیرهٔ بازهٔ انتخابی ممکن نشد.',
            'Could not save the trimmed range.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _statusMessage = tr(
            'فایل صدا آماده نشد؛ فایل دیگری را امتحان کن.',
            'Audio file could not be imported.',
          ),
        );
      }
    } finally {
      await PlatformServices.stopAlarmPreview(widget.alarmId);
      if (editingSound && !committed) {
        await PlatformServices.finishAlarmSoundEdit(
          widget.alarmId,
          commit: false,
        );
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _trimExistingCustom() async {
    if (_busy || widget.currentMeta.soundDurationMs <= 0) return;
    setState(() => _busy = true);
    try {
      await PlatformServices.stopRingtonePreview();
      if (!mounted) return;
      final duration = widget.currentMeta.soundDurationMs;
      final range = await showAlarmAudioTrimmerDialog(
        context: context,
        alarmId: widget.alarmId,
        title: widget.currentMeta.displaySoundTitle(english: widget.english),
        durationMs: duration,
        initialStartMs: widget.currentMeta.soundStartMs,
        initialEndMs: widget.currentMeta.soundEndMs > 0
            ? widget.currentMeta.soundEndMs
            : duration,
        english: widget.english,
      );
      await PlatformServices.stopAlarmPreview(widget.alarmId);
      if (range == null || !mounted) return;
      final ok = await PlatformServices.setAlarmSoundRange(
        widget.alarmId,
        startMs: range.startMs,
        endMs: range.endMs,
      );
      if (ok && mounted) {
        Navigator.pop(
          context,
          AlarmSoundSelection(
            soundType: widget.currentMeta.soundType,
            soundTitle: widget.currentMeta.soundTitle,
            soundUri: widget.currentMeta.soundUri,
            soundStartMs: range.startMs,
            soundEndMs: range.endMs,
            soundDurationMs: duration,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _categoryLabel(String category) => switch (category) {
    'alarm' => tr('زنگ آلارم', 'Alarm'),
    'ringtone' => tr('زنگ تماس', 'Ringtone'),
    'notification' => tr('اعلان سیستم', 'Notification'),
    _ => tr('سیستم', 'System'),
  };

  IconData _categoryIcon(String category) => switch (category) {
    'alarm' => Icons.alarm_rounded,
    'ringtone' => Icons.ring_volume_rounded,
    'notification' => Icons.notifications_rounded,
    _ => Icons.music_note_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = AppColors.mutedOf(context);
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final canTrimExisting =
        widget.currentMeta.soundType != 'default' &&
        widget.currentMeta.soundDurationMs > 500;

    final dark = Theme.of(context).brightness == Brightness.dark;
    final solidSurface = Color.alphaBlend(
      scheme.surface,
      dark ? const Color(0xFF14121B) : const Color(0xFFF6F4FA),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: Material(
        color: solidSurface,
        elevation: 8,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Icon(Icons.music_note_rounded, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('انتخاب و برش صدای زنگ', 'Choose & trim alarm sound'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _pickAndTrimCustom(record: false),
                    icon: const Icon(Icons.audio_file_rounded, size: 18),
                    label: Text(
                      tr('فایل صوتی دلخواه', 'Custom audio'),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _pickAndTrimCustom(record: true),
                    icon: const Icon(Icons.mic_rounded, size: 18),
                    label: Text(tr('ضبط ویس', 'Record voice')),
                  ),
                  if (canTrimExisting)
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _trimExistingCustom,
                      icon: const Icon(Icons.content_cut_rounded, size: 18),
                      label: Text(tr('برش بازهٔ فعلی', 'Trim current')),
                    ),
                ],
              ),
            ),
            if (_statusMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(color: AppColors.redOf(context), fontSize: 12),
                ),
              ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(
                  12,
                  8,
                  12,
                  math.max(bottomPad, 16),
                ),
                children: [
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: scheme.primary.withValues(alpha: 0.14),
                      child: Icon(
                        Icons.notifications_active_outlined,
                        color: scheme.primary,
                      ),
                    ),
                    title: Text(
                      tr('آهنگ زنگ پیش‌فرض دستگاه', 'Device default alarm'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      tr('صدای استاندارد آلارم اندروید', 'Standard system alarm'),
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                    trailing: widget.currentMeta.soundType == 'default'
                        ? Icon(Icons.check_circle_rounded, color: scheme.primary)
                        : null,
                    onTap: _busy ? null : _resetToDefault,
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Text(
                      tr(
                        'صداهای پیش‌فرض سیستم‌عامل اندروید',
                        'Android system sounds',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: muted,
                      ),
                    ),
                  ),
                  if (_loadingSounds)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_systemSounds.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        PlatformServices.supportsBackgroundAlarms
                            ? tr(
                                'لیست صداهای سیستم در این دستگاه در دسترس نبود.',
                                'No system sounds were returned on this device.',
                              )
                            : tr(
                                'فهرست صداهای سیستم در اندروید نمایش داده می‌شود.',
                                'System sounds are listed on Android devices.',
                              ),
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    )
                  else
                    ..._systemSounds.map((sound) {
                      final selected =
                          widget.currentMeta.soundType == 'system' &&
                          widget.currentMeta.soundUri == sound.uri;
                      final playing = _previewingUri == sound.uri;
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        selected: selected,
                        selectedTileColor: scheme.primary.withValues(alpha: 0.10),
                        leading: IconButton(
                          tooltip: playing
                              ? tr('توقف پخش', 'Stop preview')
                              : tr('پخش پیش‌نمایش', 'Preview'),
                          onPressed: _busy
                              ? null
                              : () => _togglePreviewSystem(sound),
                          icon: Icon(
                            playing
                                ? Icons.stop_circle_rounded
                                : Icons.play_circle_outline_rounded,
                            color: playing ? scheme.primary : muted,
                          ),
                        ),
                        title: Text(
                          sound.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Row(
                          children: [
                            Icon(
                              _categoryIcon(sound.category),
                              size: 13,
                              color: muted,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _categoryLabel(sound.category),
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                          ],
                        ),
                        trailing: selected
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: scheme.primary,
                              )
                            : null,
                        onTap: _busy ? null : () => _selectSystemSound(sound),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive audio trimmer dialog allowing the user to pick ANY `[startMs, endMs)`
/// section of an audio file (replacing the old hardcoded 30-second window).
Future<({int startMs, int endMs})?> showAlarmAudioTrimmerDialog({
  required BuildContext context,
  required String alarmId,
  required String title,
  required int durationMs,
  required int initialStartMs,
  required int initialEndMs,
  bool english = false,
}) {
  final safeDuration = math.max(durationMs, 1);
  final minClipMs = math.min(1000, safeDuration);
  var startMs = initialStartMs
      .clamp(0, math.max(0, safeDuration - minClipMs))
      .toInt();
  var endMs = (initialEndMs > startMs ? initialEndMs : safeDuration)
      .clamp(math.min(startMs + minClipMs, safeDuration), safeDuration)
      .toInt();
  String? previewStatus;
  var previewing = false;

  String tr(String fa, String en) => english ? en : fa;

  return showDialog<({int startMs, int endMs})>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, update) {
        final scheme = Theme.of(dialogContext).colorScheme;
        final muted = AppColors.mutedOf(dialogContext);
        final startFraction = (startMs / safeDuration).clamp(0.0, 1.0);
        final endFraction = (endMs / safeDuration).clamp(0.0, 1.0);
        final clipSeconds = ((endMs - startMs) / 1000).round();
        final divisions = (safeDuration ~/ 500).clamp(1, 240);

        return AlertDialog(
          title: Text(tr('برش دلخواه صدای زنگ', 'Trim alarm sound')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'کل فایل: ${formatAlarmClipTime(safeDuration, english: english)}',
                    'Total length: ${formatAlarmClipTime(safeDuration, english: english)}',
                  ),
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                const SizedBox(height: 12),
                // Stylized waveform highlight showing the selected clip window
                SizedBox(
                  height: 48,
                  child: CustomPaint(
                    painter: _TrimWaveformPainter(
                      startFraction: startFraction,
                      endFraction: endFraction,
                      activeColor: scheme.primary,
                      inactiveColor: scheme.onSurfaceVariant.withValues(
                        alpha: 0.28,
                      ),
                    ),
                  ),
                ),
                RangeSlider(
                  key: const Key('alarm-clip-range'),
                  values: RangeValues(
                    startMs.toDouble(),
                    endMs.toDouble(),
                  ),
                  min: 0,
                  max: safeDuration.toDouble(),
                  divisions: safeDuration > minClipMs ? divisions : null,
                  labels: RangeLabels(
                    formatAlarmClipTime(startMs, english: english),
                    formatAlarmClipTime(endMs, english: english),
                  ),
                  onChanged: safeDuration <= minClipMs
                      ? null
                      : (values) {
                          var nextStart = values.start.round();
                          var nextEnd = values.end.round();
                          if (nextEnd - nextStart < minClipMs) {
                            if (nextStart != startMs) {
                              nextStart = math.max(0, nextEnd - minClipMs);
                            } else {
                              nextEnd = math.min(
                                safeDuration,
                                nextStart + minClipMs,
                              );
                            }
                          }
                          update(() {
                            startMs = nextStart.clamp(0, safeDuration);
                            endMs = nextEnd.clamp(startMs, safeDuration);
                          });
                        },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr(
                        'شروع: ${formatAlarmClipTime(startMs, english: english)}',
                        'Start: ${formatAlarmClipTime(startMs, english: english)}',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      tr(
                        'طول: ${english ? '$clipSeconds s' : '${faDigits(clipSeconds)} ثانیه'}',
                        'Length: ${clipSeconds}s',
                      ),
                      style: TextStyle(fontSize: 11.5, color: scheme.primary),
                    ),
                    Text(
                      tr(
                        'پایان: ${formatAlarmClipTime(endMs, english: english)}',
                        'End: ${formatAlarmClipTime(endMs, english: english)}',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    if (previewing) {
                      await PlatformServices.stopAlarmPreview(alarmId);
                      if (dialogContext.mounted) {
                        update(() {
                          previewing = false;
                          previewStatus = null;
                        });
                      }
                      return;
                    }
                    final saved = await PlatformServices.setAlarmSoundRange(
                      alarmId,
                      startMs: startMs,
                      endMs: endMs,
                    );
                    if (!dialogContext.mounted) return;
                    if (!saved) {
                      update(
                        () => previewStatus = tr(
                          'ذخیرهٔ بازه ممکن نشد.',
                          'Could not save range.',
                        ),
                      );
                      return;
                    }
                    final started = await PlatformServices.startAlarmPreview(
                      alarmId,
                    );
                    if (!dialogContext.mounted) {
                      await PlatformServices.stopAlarmPreview(alarmId);
                      return;
                    }
                    update(() {
                      previewing = started;
                      previewStatus = started
                          ? tr(
                              'در حال پخش بازهٔ انتخابی...',
                              'Previewing selected clip...',
                            )
                          : tr(
                              'پیش‌نمایش شروع نشد؛ اگر زنگی فعال است اول آن را حل کن.',
                              'Could not start preview while an alarm is active.',
                            );
                    });
                  },
                  icon: Icon(
                    previewing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  ),
                  label: Text(
                    previewing
                        ? tr('توقف پیش‌نمایش', 'Stop preview')
                        : tr('پیش‌نمایش این بازه', 'Preview selected clip'),
                  ),
                ),
                if (previewStatus != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    previewStatus!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: previewing ? muted : AppColors.redOf(dialogContext),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('انصراف', 'Cancel')),
            ),
            FilledButton(
              key: const Key('alarm-clip-save'),
              onPressed: () => Navigator.pop(
                dialogContext,
                (startMs: startMs, endMs: endMs),
              ),
              child: Text(tr('ذخیرهٔ بازه', 'Save range')),
            ),
          ],
        );
      },
    ),
  );
}

class _TrimWaveformPainter extends CustomPainter {
  const _TrimWaveformPainter({
    required this.startFraction,
    required this.endFraction,
    required this.activeColor,
    required this.inactiveColor,
  });

  final double startFraction;
  final double endFraction;
  final Color activeColor;
  final Color inactiveColor;

  @override
  void paint(Canvas canvas, Size size) {
    const barCount = 44;
    final slot = size.width / barCount;
    final barWidth = math.max(2.0, slot * 0.56);
    final midY = size.height / 2;

    for (var i = 0; i < barCount; i++) {
      final frac = (i + 0.5) / barCount;
      final selected = frac >= startFraction && frac <= endFraction;
      final amp =
          0.26 +
          0.64 * (0.5 + 0.5 * math.sin(i * 0.65) * math.cos(i * 0.29)).abs();
      final barHeight = math.max(6.0, size.height * amp);
      final left = i * slot + (slot - barWidth) / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, midY - barHeight / 2, barWidth, barHeight),
        const Radius.circular(99),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = selected ? activeColor : inactiveColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TrimWaveformPainter old) =>
      old.startFraction != startFraction ||
      old.endFraction != endFraction ||
      old.activeColor != activeColor;
}
