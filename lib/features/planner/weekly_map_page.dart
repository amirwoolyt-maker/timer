// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:uuid/uuid.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';

const List<String> kWeeklyDayNamesFa = [
  'شنبه',
  'یکشنبه',
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنج‌شنبه',
  'جمعه',
];

const List<String> kWeeklyDayNamesEn = [
  'Saturday',
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
];

const List<(String start, String end)> kDefaultTimeBlocks = [
  ('08:00', '10:00'),
  ('10:00', '12:00'),
  ('12:00', '14:00'),
  ('14:00', '16:00'),
  ('16:00', '18:00'),
  ('18:00', '20:00'),
  ('20:00', '22:00'),
];

/// Converts a [DateTime] weekday to Jalali week index: 0 = Saturday .. 6 = Friday.
int jalaliDayIndex(DateTime date) => (date.weekday + 1) % 7;

String weeklyDateIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _shortJalaliDate(Jalali j, {bool english = false}) {
  final day = english ? '${j.day}' : faDigits(j.day);
  final month = j.formatter.mN;
  return '$day $month';
}

class WeeklySlot {
  const WeeklySlot({
    required this.id,
    required this.dayIndex,
    required this.slotType,
    required this.startTime,
    required this.endTime,
    required this.title,
    this.subtitle = '',
    this.icon = 'study',
    this.color = '#6366F1',
    this.repeatWeekly = true,
  });

  final String id;
  final int dayIndex; // 0..6 (Sat..Fri)
  final String slotType; // 'timed' | 'routine' | 'fullDay'
  final String startTime;
  final String endTime;
  final String title;
  final String subtitle;
  final String icon;
  final String color;
  final bool repeatWeekly;

  WeeklySlot copyWith({
    String? id,
    int? dayIndex,
    String? slotType,
    String? startTime,
    String? endTime,
    String? title,
    String? subtitle,
    String? icon,
    String? color,
    bool? repeatWeekly,
  }) {
    return WeeklySlot(
      id: id ?? this.id,
      dayIndex: dayIndex ?? this.dayIndex,
      slotType: slotType ?? this.slotType,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      repeatWeekly: repeatWeekly ?? this.repeatWeekly,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'dayIndex': dayIndex,
    'slotType': slotType,
    'startTime': startTime,
    'endTime': endTime,
    'title': title,
    'subtitle': subtitle,
    'icon': icon,
    'color': color,
    'repeatWeekly': repeatWeekly,
  };

  factory WeeklySlot.fromJson(Map<String, dynamic> json) => WeeklySlot(
    id: '${json['id'] ?? ''}',
    dayIndex: ((json['dayIndex'] as num?)?.toInt() ?? 0).clamp(0, 6),
    slotType: '${json['slotType'] ?? 'timed'}',
    startTime: '${json['startTime'] ?? '08:00'}',
    endTime: '${json['endTime'] ?? '10:00'}',
    title: '${json['title'] ?? ''}',
    subtitle: '${json['subtitle'] ?? ''}',
    icon: '${json['icon'] ?? 'study'}',
    color: '${json['color'] ?? '#6366F1'}',
    repeatWeekly: json['repeatWeekly'] != false,
  );
}

class WeeklyException {
  const WeeklyException({
    required this.id,
    required this.date,
    this.slotId,
    this.reason = '',
  });

  final String id;
  final String date; // yyyy-MM-dd
  final String? slotId; // null = entire day exception
  final String reason;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    if (slotId != null && slotId!.isNotEmpty) 'slotId': slotId,
    'reason': reason,
  };

  factory WeeklyException.fromJson(Map<String, dynamic> json) => WeeklyException(
    id: '${json['id'] ?? ''}',
    date: '${json['date'] ?? ''}',
    slotId: (json['slotId'] as String?)?.trim().isEmpty == true
        ? null
        : json['slotId'] as String?,
    reason: '${json['reason'] ?? ''}',
  );
}

List<WeeklySlot> parseWeeklySlots(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key == 'weekly.slots' && pref.value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(pref.value);
        if (decoded is! List) return const [];
        return decoded
            .whereType<Map>()
            .map((e) => WeeklySlot.fromJson(Map<String, dynamic>.from(e)))
            .where((s) => s.title.trim().isNotEmpty)
            .toList();
      } catch (_) {
        return const [];
      }
    }
  }
  return const [];
}

List<WeeklyException> parseWeeklyExceptions(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key == 'weekly.exceptions' && pref.value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(pref.value);
        if (decoded is! List) return const [];
        return decoded
            .whereType<Map>()
            .map((e) => WeeklyException.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.date.isNotEmpty)
            .toList();
      } catch (_) {
        return const [];
      }
    }
  }
  return const [];
}

Future<void> saveWeeklySlots(WidgetRef ref, List<WeeklySlot> slots) async {
  await ref
      .read(databaseProvider)
      .savePreference(
        'weekly.slots',
        jsonEncode(slots.map((s) => s.toJson()).toList()),
      );
}

Future<void> saveWeeklyExceptions(
  WidgetRef ref,
  List<WeeklyException> exceptions,
) async {
  await ref
      .read(databaseProvider)
      .savePreference(
        'weekly.exceptions',
        jsonEncode(exceptions.map((e) => e.toJson()).toList()),
      );
}

class WeeklyMapPage extends ConsumerStatefulWidget {
  const WeeklyMapPage({super.key});

  @override
  ConsumerState<WeeklyMapPage> createState() => _WeeklyMapPageState();
}

class _WeeklyMapPageState extends ConsumerState<WeeklyMapPage> {
  int _weekOffset = 0;

  DateTime _startOfWeek(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final idx = jalaliDayIndex(today);
    return today.subtract(Duration(days: idx)).add(Duration(days: _weekOffset * 7));
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final prefs =
        ref.watch(preferencesProvider).asData?.value ?? const <AppPreference>[];
    final slots = parseWeeklySlots(prefs);
    final exceptions = parseWeeklyExceptions(prefs);

    final weekStart = _startOfWeek(DateTime.now());
    final weekDays = List.generate(7, (i) => weekStart.add(Duration(days: i)));
    final firstJ = Jalali.fromDateTime(weekDays.first);
    final lastJ = Jalali.fromDateTime(weekDays.last);

    final primary = Theme.of(context).colorScheme.primary;
    final muted = AppColors.mutedOf(context);
    final purple = AppColors.purpleOf(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        // Hero header
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                primary.withValues(alpha: .15),
                purple.withValues(alpha: .10),
              ],
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: primary.withValues(alpha: .28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.view_week_rounded,
                      color: primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english ? 'Weekly study map' : 'نقشه برنامه هفتگی',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          english
                              ? '${_shortJalaliDate(firstJ, english: true)} – ${_shortJalaliDate(lastJ, english: true)}'
                              : '${_shortJalaliDate(firstJ)} تا ${_shortJalaliDate(lastJ)}',
                          style: TextStyle(color: muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: english ? 'Previous week' : 'هفته قبل',
                    onPressed: () => setState(() => _weekOffset--),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                  IconButton(
                    tooltip: english ? 'Next week' : 'هفته بعد',
                    onPressed: () => setState(() => _weekOffset++),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('add-weekly-slot'),
                      onPressed: () => _openSlotEditor(
                        context,
                        slots: slots,
                        exceptions: exceptions,
                        weekDays: weekDays,
                        initialDayIndex: jalaliDayIndex(DateTime.now()),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(english ? 'Add time block' : 'افزودن بازه'),
                    ),
                  ),
                  if (_weekOffset != 0) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => setState(() => _weekOffset = 0),
                      child: Text(english ? 'This week' : 'امروز'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (var dayIdx = 0; dayIdx < 7; dayIdx++)
          _WeeklyDayRow(
            dayIndex: dayIdx,
            date: weekDays[dayIdx],
            slots: slots.where((s) => s.dayIndex == dayIdx).toList()
              ..sort((a, b) => a.startTime.compareTo(b.startTime)),
            exceptions: exceptions,
            english: english,
            onAddSlot: () => _openSlotEditor(
              context,
              slots: slots,
              exceptions: exceptions,
              weekDays: weekDays,
              initialDayIndex: dayIdx,
            ),
            onInspectSlot: (slot) => _openSlotEditor(
              context,
              slots: slots,
              exceptions: exceptions,
              weekDays: weekDays,
              initialDayIndex: dayIdx,
              existing: slot,
            ),
            onToggleDayException: () => _toggleDayException(
              context,
              date: weekDays[dayIdx],
              exceptions: exceptions,
              english: english,
            ),
          ),
      ],
    );
  }

  Future<void> _toggleDayException(
    BuildContext context, {
    required DateTime date,
    required List<WeeklyException> exceptions,
    required bool english,
  }) async {
    final iso = weeklyDateIso(date);
    final existingIdx = exceptions.indexWhere(
      (e) => e.date == iso && e.slotId == null,
    );
    if (existingIdx >= 0) {
      final updated = [...exceptions]..removeAt(existingIdx);
      await saveWeeklyExceptions(ref, updated);
      return;
    }
    final reasonCtrl = TextEditingController(
      text: english ? 'Day off / exception' : 'کلاس تعطیل است / استثنا',
    );
    final confirmed = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(english ? 'Day exception' : 'ثبت استثنا برای این روز'),
        content: TextField(
          key: const Key('exception-reason-field'),
          controller: reasonCtrl,
          decoration: InputDecoration(
            labelText: english ? 'Reason' : 'توضیح استثنا',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(english ? 'Cancel' : 'لغو'),
          ),
          FilledButton(
            key: const Key('exception-save-btn'),
            onPressed: () => Navigator.pop(ctx, reasonCtrl.text.trim()),
            child: Text(english ? 'Save' : 'ثبت'),
          ),
        ],
      ),
    );
    reasonCtrl.dispose();
    if (confirmed == null) return;
    final reasonText = confirmed;
    await saveWeeklyExceptions(ref, [
      ...exceptions,
      WeeklyException(
        id: const Uuid().v4(),
        date: iso,
        reason: reasonText.isEmpty
            ? (english ? 'Exception' : 'استثنا')
            : reasonText,
      ),
    ]);
  }

  Future<void> _openSlotEditor(
    BuildContext context, {
    required List<WeeklySlot> slots,
    required List<WeeklyException> exceptions,
    required List<DateTime> weekDays,
    required int initialDayIndex,
    WeeklySlot? existing,
  }) async {
    final english = ref.read(languageProvider);
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final subCtrl = TextEditingController(text: existing?.subtitle ?? '');
    var dayIndex = existing?.dayIndex ?? initialDayIndex;
    var slotType = existing?.slotType ?? 'timed';
    var startTime = existing?.startTime ?? '08:00';
    var endTime = existing?.endTime ?? '10:00';
    var iconKey = existing?.icon ?? 'study';
    var colorHex = existing?.color ?? '#6366F1';
    var repeatWeekly = existing?.repeatWeekly ?? true;

    final startCtrl = TextEditingController(text: startTime);
    final endCtrl = TextEditingController(text: endTime);

    final targetDate = weekDays[dayIndex];
    final targetIso = weeklyDateIso(targetDate);
    var hasSlotException =
        existing != null &&
        exceptions.any((e) => e.date == targetIso && e.slotId == existing.id);
    final exReasonCtrl = TextEditingController(
      text: existing == null
          ? (english ? 'Cancelled today' : 'امروز تعطیل است')
          : (exceptions
                    .where((e) => e.date == targetIso && e.slotId == existing.id)
                    .map((e) => e.reason)
                    .firstOrNull ??
                (english ? 'Cancelled today' : 'امروز تعطیل است')),
    );

    final formKey = GlobalKey<FormState>();

    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _WeeklySheetControllers(
        controllers: [titleCtrl, subCtrl, startCtrl, endCtrl, exReasonCtrl],
        child: StatefulBuilder(
          builder: (ctx, setSheet) {
            final muted = AppColors.mutedOf(ctx);
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
                ),
                child: Material(
                  color: Theme.of(ctx).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(26),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).dividerColor,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              existing == null
                                  ? (english
                                        ? 'New schedule block'
                                        : 'افزودن به نقشه هفتگی')
                                  : (english
                                        ? 'Edit schedule block'
                                        : 'ویرایش برنامه'),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (existing != null)
                            IconButton(
                              tooltip: english ? 'Delete' : 'حذف',
                              onPressed: () =>
                                  Navigator.pop(sheetCtx, {'action': 'delete'}),
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: AppColors.redOf(ctx),
                              ),
                            ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                        child: Form(
                          key: formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextFormField(
                                key: const Key('weekly-slot-title'),
                                controller: titleCtrl,
                                maxLength: 60,
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Subject or title'
                                      : 'عنوان درس یا برنامه',
                                ),
                                validator: (v) =>
                                    v == null || v.trim().isEmpty
                                    ? (english
                                          ? 'Enter a title'
                                          : 'عنوان را وارد کن')
                                    : null,
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: subCtrl,
                                maxLength: 100,
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Note (optional)'
                                      : 'توضیح کوتاه (اختیاری)',
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                english ? 'Day of week' : 'روز هفته',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: List.generate(7, (i) {
                                  final selected = dayIndex == i;
                                  return ChoiceChip(
                                    label: Text(
                                      english
                                          ? kWeeklyDayNamesEn[i].substring(0, 3)
                                          : kWeeklyDayNamesFa[i],
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    selected: selected,
                                    onSelected: (_) =>
                                        setSheet(() => dayIndex = i),
                                  );
                                }),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                english ? 'Block type' : 'نوع برنامه',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                children: [
                                  ChoiceChip(
                                    label: Text(
                                      english ? 'Time slot' : 'بازه ساعتی',
                                    ),
                                    selected: slotType == 'timed',
                                    onSelected: (_) =>
                                        setSheet(() => slotType = 'timed'),
                                  ),
                                  ChoiceChip(
                                    label: Text(
                                      english
                                          ? 'Daily routine'
                                          : 'روتین روزانه / مشق شب',
                                    ),
                                    selected: slotType == 'routine',
                                    onSelected: (_) =>
                                        setSheet(() => slotType = 'routine'),
                                  ),
                                  ChoiceChip(
                                    label: Text(
                                      english ? 'Full day' : 'تمام روز',
                                    ),
                                    selected: slotType == 'fullDay',
                                    onSelected: (_) =>
                                        setSheet(() => slotType = 'fullDay'),
                                  ),
                                ],
                              ),
                              if (slotType == 'timed') ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final block in kDefaultTimeBlocks)
                                      ChoiceChip(
                                        label: Text(
                                          english
                                              ? '${block.$1}-${block.$2}'
                                              : '${faDigits(block.$1)} تا ${faDigits(block.$2)}',
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        selected:
                                            startTime == block.$1 &&
                                            endTime == block.$2,
                                        onSelected: (_) => setSheet(() {
                                          startTime = block.$1;
                                          endTime = block.$2;
                                          startCtrl.text = block.$1;
                                          endCtrl.text = block.$2;
                                        }),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: startCtrl,
                                        decoration: InputDecoration(
                                          labelText: english
                                              ? 'Start (HH:MM)'
                                              : 'شروع (مثلاً ۰۸:۰۰)',
                                        ),
                                        onChanged: (v) =>
                                            startTime = v.trim(),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextFormField(
                                        controller: endCtrl,
                                        decoration: InputDecoration(
                                          labelText: english
                                              ? 'End (HH:MM)'
                                              : 'پایان (مثلاً ۱۰:۰۰)',
                                        ),
                                        onChanged: (v) => endTime = v.trim(),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 12),
                              SwitchListTile.adaptive(
                                key: const Key('weekly-repeat-toggle'),
                                contentPadding: EdgeInsets.zero,
                                value: repeatWeekly,
                                onChanged: (v) =>
                                    setSheet(() => repeatWeekly = v),
                                title: Text(
                                  english
                                      ? 'Repeat every week'
                                      : 'هر هفته اجرا شود',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                subtitle: Text(
                                  english
                                      ? 'Automatically appears on this weekday.'
                                      : 'این برنامه به صورت خودکار در همین روز هفته تکرار می‌شود.',
                                  style: TextStyle(color: muted, fontSize: 11),
                                ),
                              ),
                              if (existing != null) ...[
                                const Divider(),
                                SwitchListTile.adaptive(
                                  key: const Key('weekly-slot-exception-toggle'),
                                  contentPadding: EdgeInsets.zero,
                                  value: hasSlotException,
                                  onChanged: (v) =>
                                      setSheet(() => hasSlotException = v),
                                  title: Text(
                                    english
                                        ? 'Exception for this date'
                                        : 'استثنا برای این روز',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  subtitle: Text(
                                    english
                                        ? 'Mark as cancelled or skipped on $targetIso'
                                        : 'برای تاریخ ${formatJalali(targetDate)} استثنا ثبت کن',
                                    style: TextStyle(color: muted, fontSize: 11),
                                  ),
                                ),
                                if (hasSlotException)
                                  TextField(
                                    controller: exReasonCtrl,
                                    decoration: InputDecoration(
                                      labelText: english
                                          ? 'Exception reason'
                                          : 'دلیل استثنا',
                                    ),
                                  ),
                              ],
                              const SizedBox(height: 14),
                              IconColorPickerInline(
                                selectedIconKey: iconKey,
                                selectedColorHex: colorHex,
                                english: english,
                                onIconSelected: (k) =>
                                    setSheet(() => iconKey = k),
                                onColorSelected: (c) =>
                                    setSheet(() => colorHex = c),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const Key('weekly-slot-save'),
                          onPressed: () {
                            if (!formKey.currentState!.validate()) return;
                            Navigator.pop(sheetCtx, {
                              'action': 'save',
                              'title': titleCtrl.text.trim(),
                              'subtitle': subCtrl.text.trim(),
                              'start': startCtrl.text.trim(),
                              'end': endCtrl.text.trim(),
                              'exReason': exReasonCtrl.text.trim(),
                            });
                          },
                          child: Text(english ? 'Save' : 'ذخیره برنامه'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
          );
          },
        ),
      ),
    );

    if (result == null) return;
    final action = result['action'];
    final cleanTitle = result['title'] ?? '';
    final cleanSub = result['subtitle'] ?? '';
    final rawStart = result['start'] ?? '';
    final cleanStart = rawStart.isEmpty ? '08:00' : rawStart;
    final rawEnd = result['end'] ?? '';
    final cleanEnd = rawEnd.isEmpty ? '10:00' : rawEnd;
    final cleanExReason = result['exReason'] ?? '';

    if (action == 'delete' && existing != null) {
      await saveWeeklySlots(
        ref,
        slots.where((s) => s.id != existing.id).toList(),
      );
      await saveWeeklyExceptions(
        ref,
        exceptions.where((e) => e.slotId != existing.id).toList(),
      );
      return;
    }

    if (action == 'save') {
      final slotId = existing?.id ?? const Uuid().v4();
      final nextSlot = WeeklySlot(
        id: slotId,
        dayIndex: dayIndex,
        slotType: slotType,
        startTime: slotType == 'timed' ? cleanStart : '00:00',
        endTime: slotType == 'timed' ? cleanEnd : '23:59',
        title: cleanTitle,
        subtitle: cleanSub,
        icon: iconKey,
        color: colorHex,
        repeatWeekly: repeatWeekly,
      );
      final updatedSlots = existing == null
          ? [...slots, nextSlot]
          : slots.map((s) => s.id == existing.id ? nextSlot : s).toList();
      await saveWeeklySlots(ref, updatedSlots);

      if (existing != null) {
        final filtered = exceptions
            .where((e) => !(e.date == targetIso && e.slotId == existing.id))
            .toList();
        if (hasSlotException) {
          filtered.add(
            WeeklyException(
              id: const Uuid().v4(),
              date: targetIso,
              slotId: existing.id,
              reason: cleanExReason.isEmpty
                  ? (english ? 'Exception' : 'استثنا')
                  : cleanExReason,
            ),
          );
        }
        await saveWeeklyExceptions(ref, filtered);
      }
    }
  }
}

class _WeeklyDayRow extends StatelessWidget {
  const _WeeklyDayRow({
    required this.dayIndex,
    required this.date,
    required this.slots,
    required this.exceptions,
    required this.english,
    required this.onAddSlot,
    required this.onInspectSlot,
    required this.onToggleDayException,
  });

  final int dayIndex;
  final DateTime date;
  final List<WeeklySlot> slots;
  final List<WeeklyException> exceptions;
  final bool english;
  final VoidCallback onAddSlot;
  final ValueChanged<WeeklySlot> onInspectSlot;
  final VoidCallback onToggleDayException;

  @override
  Widget build(BuildContext context) {
    final j = Jalali.fromDateTime(date);
    final iso = weeklyDateIso(date);
    final todayIso = weeklyDateIso(DateTime.now());
    final isToday = iso == todayIso;
    final dayException = exceptions
        .where((e) => e.date == iso && e.slotId == null)
        .firstOrNull;
    final fullDaySlots = slots.where((s) => s.slotType == 'fullDay').toList();
    final routineSlots = slots.where((s) => s.slotType == 'routine').toList();
    final timedSlots = slots.where((s) => s.slotType == 'timed').toList();

    final primary = Theme.of(context).colorScheme.primary;
    final muted = AppColors.mutedOf(context);
    final red = AppColors.redOf(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: dayException != null
              ? red.withValues(alpha: .45)
              : isToday
              ? primary.withValues(alpha: .55)
              : Theme.of(context).dividerColor,
          width: isToday ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Right-aligned day & Jalali date column (first child in RTL)
              Container(
                width: 82,
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: dayIndex == 6
                      ? const Color(0xFF15803D).withValues(alpha: .88)
                      : isToday
                      ? primary.withValues(alpha: .18)
                      : const Color(0xFF10B981).withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      english
                          ? kWeeklyDayNamesEn[dayIndex].substring(0, 3)
                          : kWeeklyDayNamesFa[dayIndex],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: dayIndex == 6
                            ? Colors.white
                            : isToday
                            ? primary
                            : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _shortJalaliDate(j, english: english),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: dayIndex == 6
                            ? Colors.white.withValues(alpha: .9)
                            : muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Horizontally scrollable time-slot strip / Friday full-day banner
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      if (fullDaySlots.isNotEmpty)
                        for (final s in fullDaySlots)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: _SlotCard(
                              slot: s,
                              isException:
                                  dayException != null ||
                                  exceptions.any(
                                    (e) => e.date == iso && e.slotId == s.id,
                                  ),
                              english: english,
                              fullDayBanner: true,
                              onTap: () => onInspectSlot(s),
                            ),
                          ),
                      if (timedSlots.isNotEmpty)
                        for (final s in timedSlots)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: _SlotCard(
                              slot: s,
                              isException:
                                  dayException != null ||
                                  exceptions.any(
                                    (e) => e.date == iso && e.slotId == s.id,
                                  ),
                              english: english,
                              onTap: () => onInspectSlot(s),
                            ),
                          ),
                      if (fullDaySlots.isEmpty && timedSlots.isEmpty)
                        InkWell(
                          onTap: onAddSlot,
                          borderRadius: BorderRadius.circular(11),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: dayIndex == 6
                                  ? const Color(0xFF10B981).withValues(alpha: .12)
                                  : Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest.withValues(alpha: .55),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: dayIndex == 6
                                    ? const Color(0xFF10B981).withValues(alpha: .35)
                                    : Theme.of(context).dividerColor,
                              ),
                            ),
                            child: Text(
                              dayIndex == 6
                                  ? (english
                                        ? 'Full day: Exam + Review'
                                        : 'تمام روز: آزمون + تحلیل و رفع اشکال')
                                  : (english
                                        ? '+ Add time block'
                                        : '+ افزودن بازه ساعتی'),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: dayIndex == 6
                                    ? const Color(0xFF047857)
                                    : muted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Left-aligned fixed side badges: مشق شب & روال روزانه + quick actions
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _SideBadge(
                    label: english ? 'Homework' : 'مشق شب',
                    color: const Color(0xFF3B82F6),
                    active: routineSlots.isNotEmpty,
                    onTap: routineSlots.isNotEmpty
                        ? () => onInspectSlot(routineSlots.first)
                        : onAddSlot,
                  ),
                  const SizedBox(height: 4),
                  _SideBadge(
                    label: english ? 'Routine' : 'روال روزانه',
                    color: const Color(0xFF0EA5E9),
                    active: routineSlots.length > 1,
                    onTap: routineSlots.length > 1
                        ? () => onInspectSlot(routineSlots[1])
                        : onAddSlot,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (dayException != null)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: red.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      dayException.reason.isEmpty
                          ? (english ? 'Day exception' : 'استثنا برای این روز')
                          : dayException.reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: red,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                )
              else
                const Spacer(),
              IconButton(
                tooltip: dayException != null
                    ? (english ? 'Remove day exception' : 'حذف استثنای روز')
                    : (english ? 'Mark day exception' : 'ثبت استثنای روز'),
                onPressed: onToggleDayException,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 28),
                icon: Icon(
                  dayException != null
                      ? Icons.event_busy_rounded
                      : Icons.event_available_outlined,
                  size: 17,
                  color: dayException != null ? red : muted,
                ),
              ),
              IconButton(
                tooltip: english ? 'Add block' : 'افزودن بازه',
                onPressed: onAddSlot,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 28),
                icon: Icon(
                  Icons.add_circle_outline_rounded,
                  size: 18,
                  color: primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SideBadge extends StatelessWidget {
  const _SideBadge({
    required this.label,
    required this.color,
    required this.active,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(6),
    child: Container(
      width: 68,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: active ? .22 : .10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: color.withValues(alpha: active ? .45 : .20),
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
          color: color,
        ),
      ),
    ),
  );
}

class _SlotCard extends StatelessWidget {
  const _SlotCard({
    required this.slot,
    required this.isException,
    required this.english,
    required this.onTap,
    this.fullDayBanner = false,
  });

  final WeeklySlot slot;
  final bool isException;
  final bool english;
  final VoidCallback onTap;
  final bool fullDayBanner;

  @override
  Widget build(BuildContext context) {
    final color = resolveColorByHex(slot.color);
    final icon = resolveIconByKey(slot.icon);
    final muted = AppColors.mutedOf(context);
    final red = AppColors.redOf(context);
    final accent = isException ? red : color;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        constraints: BoxConstraints(
          minWidth: fullDayBanner ? 190 : 122,
          maxWidth: fullDayBanner ? 260 : 164,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: fullDayBanner ? .16 : .10),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: accent.withValues(alpha: .36),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Time range above subject name (matching konkur reference image)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    isException
                        ? (english ? 'Exception' : 'استثنا')
                        : fullDayBanner
                        ? (english ? 'Full day' : 'تمام روز')
                        : (english
                              ? '${slot.startTime}–${slot.endTime}'
                              : '${faDigits(slot.startTime)} تا ${faDigits(slot.endTime)}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      color: isException ? red : muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (slot.repeatWeekly && !isException) ...[
                  const SizedBox(width: 3),
                  Icon(Icons.repeat_rounded, size: 10, color: muted),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .20),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(icon, size: 13, color: accent),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    slot.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                      decoration: isException
                          ? TextDecoration.lineThrough
                          : null,
                      color: isException ? muted : null,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WeeklySheetControllers extends StatefulWidget {
  const _WeeklySheetControllers({
    required this.controllers,
    required this.child,
  });

  final List<TextEditingController> controllers;
  final Widget child;

  @override
  State<_WeeklySheetControllers> createState() =>
      _WeeklySheetControllersState();
}

class _WeeklySheetControllersState extends State<_WeeklySheetControllers> {
  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
