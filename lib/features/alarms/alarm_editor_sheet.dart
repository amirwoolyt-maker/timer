// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import '../../core/platform/platform_services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/bubble_clock.dart';
import 'alarm_meta.dart';
import 'alarm_sound_picker_sheet.dart';

class AlarmEditorResult {
  const AlarmEditorResult({
    required this.alarmId,
    required this.hour,
    required this.minute,
    required this.label,
    required this.challengeLevel,
    required this.meta,
  });

  final String alarmId;
  final int hour;
  final int minute;
  final String label;
  final String challengeLevel;
  final AlarmMeta meta;
}

/// Sleek bottom-sheet alarm editor directly modeled on the reference alarm UI
/// (`media_1798546587910_64fe5974.png`) with animated connected-bubble backdrop,
/// glossy bubble digit capsules, tap-to-edit manual numeric clamping (`00..23`,
/// `00..59`), per-alarm ringtone & trimmer, vibration, and delete-after-solving.
Future<AlarmEditorResult?> showAlarmEditorSheet({
  required BuildContext context,
  required String alarmId,
  required bool isNew,
  required int initialHour,
  required int initialMinute,
  required String initialLabel,
  required String initialLevel,
  required bool enabled,
  required bool easyOnly,
  required AlarmMeta initialMeta,
  bool english = false,
}) {
  return showModalBottomSheet<AlarmEditorResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AlarmEditorSheet(
      alarmId: alarmId,
      isNew: isNew,
      initialHour: initialHour,
      initialMinute: initialMinute,
      initialLabel: initialLabel,
      initialLevel: initialLevel,
      enabled: enabled,
      easyOnly: easyOnly,
      initialMeta: initialMeta,
      english: english,
    ),
  );
}

class _AlarmEditorSheet extends StatefulWidget {
  const _AlarmEditorSheet({
    required this.alarmId,
    required this.isNew,
    required this.initialHour,
    required this.initialMinute,
    required this.initialLabel,
    required this.initialLevel,
    required this.enabled,
    required this.easyOnly,
    required this.initialMeta,
    required this.english,
  });

  final String alarmId;
  final bool isNew;
  final int initialHour;
  final int initialMinute;
  final String initialLabel;
  final String initialLevel;
  final bool enabled;
  final bool easyOnly;
  final AlarmMeta initialMeta;
  final bool english;

  @override
  State<_AlarmEditorSheet> createState() => _AlarmEditorSheetState();
}

class _AlarmEditorSheetState extends State<_AlarmEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController = TextEditingController(
    text: widget.initialLabel,
  );
  late int _hour = clampClockHour(widget.initialHour);
  late int _minute = clampClockSexagesimal(widget.initialMinute);
  late String _level = widget.easyOnly ? 'آسان' : widget.initialLevel;
  late AlarmMeta _meta = widget.initialMeta;
  bool _soundChangedInSheet = false;

  String tr(String fa, String en) => widget.english ? en : fa;

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  String _countdownSubtitle() {
    if (!widget.enabled && !widget.isNew) {
      return tr('خاموش', 'Off');
    }
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, _hour, _minute);
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    final diff = target.difference(now);
    final h = diff.inHours;
    final m = diff.inMinutes % 60;
    if (widget.english) {
      return h > 0 ? 'Rings in ${h}h ${m}m' : 'Rings in ${m}m';
    }
    if (h > 0 && m > 0) {
      return 'زنگ تا ${faDigits(h)} ساعت و ${faDigits(m)} دقیقه دیگر';
    }
    if (h > 0) {
      return 'زنگ تا ${faDigits(h)} ساعت دیگر';
    }
    return 'زنگ تا ${faDigits(m == 0 ? 1 : m)} دقیقه دیگر';
  }

  Future<void> _pickSound() async {
    final selection = await showAlarmSoundPickerSheet(
      context: context,
      alarmId: widget.alarmId,
      currentMeta: _meta,
      english: widget.english,
    );
    if (selection == null || !mounted) return;
    setState(() {
      _meta = selection.applyTo(_meta);
      _soundChangedInSheet = true;
    });
  }

  Future<void> _cancelAndClose() async {
    if (widget.isNew && _soundChangedInSheet) {
      await PlatformServices.resetAlarmSound(widget.alarmId);
    }
    if (mounted) Navigator.pop(context);
  }

  void _confirmAndSave() {
    final formOk = _formKey.currentState?.validate() ?? true;
    if (!formOk) return;
    final label = _labelController.text.trim();
    Navigator.pop(
      context,
      AlarmEditorResult(
        alarmId: widget.alarmId,
        hour: clampClockHour(_hour),
        minute: clampClockSexagesimal(_minute),
        label: label.isEmpty ? (widget.english ? 'Morning alarm' : 'آلارم صبحگاهی') : label,
        challengeLevel: widget.easyOnly ? 'آسان' : _level,
        meta: _meta,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = AppColors.mutedOf(context);
    final cardColor = Color.alphaBlend(
      scheme.surfaceContainerHigh.withValues(alpha: dark ? 0.88 : 0.92),
      scheme.surface,
    );
    final dividerColor = scheme.outlineVariant.withValues(alpha: 0.45);
    final levelItems = widget.easyOnly ? ['آسان'] : ['آسان', 'متوسط', 'سخت'];
    final safeLevel = levelItems.contains(_level) ? _level : 'آسان';

    return BubbleClockSheetFrame(
      title: widget.isNew
          ? tr('آلارم جدید', 'New alarm')
          : tr('ویرایش هشدار', 'Edit alarm'),
      subtitle: _countdownSubtitle(),
      english: widget.english,
      confirmKey: const Key('alarm-editor-save'),
      cancelKey: const Key('alarm-editor-cancel'),
      seed: widget.alarmId.hashCode & 0xFF,
      onConfirm: _confirmAndSave,
      onCancel: _cancelAndClose,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Dual Wheel Picker with Bubble Digit Capsules
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    BubbleWheelColumn(
                      capsuleKey: const Key('alarm-hour-capsule'),
                      label: tr('ساعت', 'Hour'),
                      value: _hour,
                      max: 23,
                      english: widget.english,
                      onChanged: (v) =>
                          setState(() => _hour = clampClockHour(v)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 24, left: 6, right: 6),
                      child: Text(
                        ':',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                    BubbleWheelColumn(
                      capsuleKey: const Key('alarm-minute-capsule'),
                      label: tr('دقیقه', 'Minute'),
                      value: _minute,
                      max: 59,
                      english: widget.english,
                      onChanged: (v) =>
                          setState(() => _minute = clampClockSexagesimal(v)),
                    ),
                  ],
                ),
              ),
            ),
            Text(
              tr(
                'برای ورود دستی، مستقیماً روی حباب ساعت یا دقیقه بزن.',
                'Tap the hour or minute bubble to type manually.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: muted),
            ),
            const SizedBox(height: 14),
            // Primary grouped settings card (matches reference screenshot layout)
            Material(
              color: cardColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _SheetOptionRow(
                    title: tr('صدای زنگ', 'Ringtone'),
                    trailingText: _meta.displaySoundTitle(
                      english: widget.english,
                    ),
                    subtitle: _meta.hasCustomTrim
                        ? tr(
                            'بازهٔ برش‌خورده: ${formatAlarmClipTime(_meta.soundStartMs)} تا ${formatAlarmClipTime(_meta.soundEndMs)}',
                            'Trimmed: ${formatAlarmClipTime(_meta.soundStartMs, english: true)}–${formatAlarmClipTime(_meta.soundEndMs, english: true)}',
                          )
                        : null,
                    onTap: _pickSound,
                  ),
                  Divider(height: 1, indent: 16, endIndent: 16, color: dividerColor),
                  _SheetOptionRow(
                    title: tr('تکرار', 'Repeat'),
                    trailingText: _meta.deleteAfterFiring
                        ? tr('یکبار', 'Once')
                        : tr('هر روز', 'Daily'),
                    onTap: () => setState(
                      () => _meta = _meta.copyWith(
                        deleteAfterFiring: !_meta.deleteAfterFiring,
                      ),
                    ),
                  ),
                  Divider(height: 1, indent: 16, endIndent: 16, color: dividerColor),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('چالش ریاضی', 'Math challenge'),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                widget.easyOnly
                                    ? tr(
                                        'پایه نهم و پایین‌تر: ضرب و تقسیم ساده',
                                        'Grades 1–9: easy multiplication & division',
                                      )
                                    : tr(
                                        'آسان: ضرب · متوسط: معادله · سخت: مثلثات',
                                        'Easy: arithmetic · Medium: algebra · Hard: trig',
                                      ),
                                style: TextStyle(fontSize: 10.5, color: muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 112,
                          child: DropdownButtonFormField<String>(
                            menuMaxHeight: 280,
                            initialValue: safeLevel,
                            isDense: true,
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                            ),
                            items: levelItems
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text(v),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => _level = value);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, indent: 16, endIndent: 16, color: dividerColor),
                  SwitchListTile.adaptive(
                    key: const Key('alarm-vibrate-switch'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    title: Text(
                      tr(
                        'لرزش در هنگام به صدا درآمدن هشدار',
                        'Vibrate when alarm rings',
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    value: _meta.vibrate,
                    onChanged: (v) =>
                        setState(() => _meta = _meta.copyWith(vibrate: v)),
                  ),
                  Divider(height: 1, indent: 16, endIndent: 16, color: dividerColor),
                  SwitchListTile.adaptive(
                    key: const Key('alarm-delete-after-switch'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    title: Text(
                      tr(
                        'حذف پس از به صدا درآمدن',
                        'Delete after firing',
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      tr(
                        'پس از حل چالش ریاضی، این زنگ خودکار حذف می‌شود.',
                        'Automatically deleted after you solve the math challenge.',
                      ),
                      style: TextStyle(fontSize: 10.5, color: muted),
                    ),
                    value: _meta.deleteAfterFiring,
                    onChanged: (v) => setState(
                      () => _meta = _meta.copyWith(deleteAfterFiring: v),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Separate Label card (matches reference screenshot)
            Material(
              color: cardColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                children: [
                  Text(
                    tr('برچسب', 'Label'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _labelController,
                      maxLength: 100,
                      textAlign: TextAlign.end,
                      decoration: InputDecoration(
                        hintText: tr('برچسب را وارد کنید', 'Enter label'),
                        counterText: '',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? tr('عنوان را وارد کن.', 'Enter a label.')
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetOptionRow extends StatelessWidget {
  const _SheetOptionRow({
    required this.title,
    required this.trailingText,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String trailingText;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.mutedOf(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(fontSize: 10.5, color: muted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 165),
              child: Text(
                trailingText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: muted),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: muted,
            ),
          ],
        ),
      ),
    );
  }
}
