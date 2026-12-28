// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../data/konkoor_db/konkoor_db.dart';
import 'planner_assets.dart';

enum BlockSheetAction { save, delete }

class BlockSheetResult {
  const BlockSheetResult({
    required this.action,
    required this.dayIndex,
    required this.columnId,
    required this.slotType,
    required this.title,
    required this.subtitle,
    required this.startMinutes,
    required this.endMinutes,
    required this.iconKey,
    required this.colorHex,
    required this.tags,
    required this.isCompleted,
    required this.repeatWeekly,
    required this.hasSlotException,
    required this.exceptionReason,
  });

  final BlockSheetAction action;
  final int dayIndex;
  final String columnId;
  final String slotType; // 'timed' | 'routine' | 'fullDay'
  final String title;
  final String subtitle;
  final int startMinutes;
  final int endMinutes;
  final String iconKey;
  final String colorHex;
  final List<String> tags;
  final bool isCompleted;
  final bool repeatWeekly;
  final bool hasSlotException;
  final String exceptionReason;
}

enum ColumnSheetAction { save, delete }

class ColumnSheetResult {
  const ColumnSheetResult({
    required this.action,
    required this.column,
    required this.applyToAllWeekDays,
  });

  final ColumnSheetAction action;
  final ScheduleColumn column;
  final bool applyToAllWeekDays;
}

enum RemoveColumnChoice { cancel, keepBlocks, removeBlocks }

enum RemoveIntervalChoice { cancel, keepBlocks, removeBlocks }

String _defaultSlotTypeForColumn(ScheduleColumn column) =>
    switch (column.type) {
      ScheduleColumnType.exam => 'fullDay',
      ScheduleColumnType.homework || ScheduleColumnType.routine => 'routine',
      _ => 'timed',
    };

Future<BlockSheetResult?> showPlannerBlockEditor(
  BuildContext context, {
  required bool english,
  required List<String> dayNamesFa,
  required List<String> dayNamesEn,
  required List<DateTime> weekDays,
  required List<ScheduleColumn> columns,
  required List<TimeSlotRange> timeIntervals,
  required int initialDayIndex,
  required bool Function(int dayIdx, String blockId) hasExceptionForBlock,
  required String Function(int dayIdx, String blockId) exceptionReasonForBlock,
  String? initialColumnId,
  TimeSlotRange? initialInterval,
  StudyBlock? existing,
  bool initialRepeatWeekly = true,
  bool isFullDay = false,
  String? initialSlotType,
}) {
  final baseColumns = columns.isEmpty
      ? DailySchedule.defaultKonkoorColumns
      : columns;
  final hasExistingColumn =
      existing != null &&
      existing.columnId.trim().isNotEmpty &&
      baseColumns.any((c) => c.id == existing.columnId);
  final effectiveColumns = <ScheduleColumn>[
    ...baseColumns,
    if (existing != null &&
        existing.columnId.trim().isNotEmpty &&
        !hasExistingColumn)
      ScheduleColumn(
        id: existing.columnId,
        title: english ? 'Other (current)' : 'بدون ستون (فعلی)',
        type: ScheduleColumnType.custom,
        colorHex: existing.colorHex,
      ),
  ];

  var dayIndex = initialDayIndex.clamp(0, 6);
  var columnId = existing?.columnId ??
      initialColumnId ??
      (effectiveColumns.any((c) => c.id == kColumnTimeSlotId)
          ? kColumnTimeSlotId
          : effectiveColumns.first.id);
  if (!effectiveColumns.any((c) => c.id == columnId)) {
    columnId = effectiveColumns.first.id;
  }

  final matchedCol = effectiveColumns.firstWhere(
    (c) => c.id == columnId,
    orElse: () => effectiveColumns.first,
  );

  String resolveInitialSlotType() {
    if (initialSlotType != null) return initialSlotType;
    if (existing != null) {
      if (existing.startMinutes == 0 && existing.endMinutes >= 1440) {
        return matchedCol.type == ScheduleColumnType.exam
            ? 'fullDay'
            : 'routine';
      }
      return 'timed';
    }
    if (initialInterval != null) return 'timed';
    if (isFullDay) return 'fullDay';
    if (initialColumnId != null) return _defaultSlotTypeForColumn(matchedCol);
    return 'timed';
  }

  var slotType = resolveInitialSlotType();
  var userPickedSlotType = existing != null || initialInterval != null;
  var iconKey = existing?.iconKey ?? 'study';
  var colorHex = existing?.colorHex ?? matchedCol.colorHex;
  var isCompleted = existing?.isCompleted ?? false;
  var repeatWeekly = initialRepeatWeekly;

  final initStartMinutes =
      existing != null &&
          !(existing.startMinutes == 0 && existing.endMinutes >= 1440)
      ? existing.startMinutes
      : initialInterval?.startMinutes ?? 8 * 60;
  final initEndMinutes =
      existing != null &&
          !(existing.startMinutes == 0 && existing.endMinutes >= 1440)
      ? existing.endMinutes
      : initialInterval?.endMinutes ?? 10 * 60;

  var startTime = StudyBlock.formatMinutesHHmm(initStartMinutes);
  var endTime = StudyBlock.formatMinutesHHmm(initEndMinutes);

  final titleCtrl = TextEditingController(text: existing?.subjectTitle ?? '');
  final subCtrl = TextEditingController(text: existing?.note ?? '');
  final tagsCtrl = TextEditingController(
    text: existing?.customTags.join(', ') ?? '',
  );
  final startCtrl = TextEditingController(text: startTime);
  final endCtrl = TextEditingController(text: endTime);

  var hasSlotException =
      existing != null && hasExceptionForBlock(dayIndex, existing.id);
  final exReasonCtrl = TextEditingController(
    text: existing == null
        ? (english ? 'Cancelled today' : 'امروز تعطیل است')
        : (exceptionReasonForBlock(dayIndex, existing.id).isEmpty
              ? (english ? 'Cancelled today' : 'امروز تعطیل است')
              : exceptionReasonForBlock(dayIndex, existing.id)),
  );

  final formKey = GlobalKey<FormState>();

  return showModalBottomSheet<BlockSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => _SheetControllers(
      controllers: [
        titleCtrl,
        subCtrl,
        tagsCtrl,
        startCtrl,
        endCtrl,
        exReasonCtrl,
      ],
      child: StatefulBuilder(
        builder: (ctx, setSheet) {
          final muted = AppColors.mutedOf(ctx);
          final targetDate = weekDays[dayIndex];
          final targetIso = DailySchedule.formatDateIso(targetDate);
          final rangePresets = timeIntervals.isEmpty
              ? TimeSlotRange.defaults
              : timeIntervals;

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.92,
              ),
              child: Material(
                color:
                    Theme.of(ctx).bottomSheetTheme.backgroundColor ??
                    Theme.of(ctx).colorScheme.surface,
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
                                          : 'افزودن به برنامه کنکور')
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
                                key: const Key('weekly-slot-delete'),
                                tooltip: english ? 'Delete' : 'حذف',
                                onPressed: () => Navigator.pop(
                                  sheetCtx,
                                  BlockSheetResult(
                                    action: BlockSheetAction.delete,
                                    dayIndex: dayIndex,
                                    columnId: columnId,
                                    slotType: slotType,
                                    title: titleCtrl.text.trim(),
                                    subtitle: subCtrl.text.trim(),
                                    startMinutes: initStartMinutes,
                                    endMinutes: initEndMinutes,
                                    iconKey: iconKey,
                                    colorHex: colorHex,
                                    tags: StudyBlock.normalizeTags(
                                      _splitTags(tagsCtrl.text),
                                    ),
                                    isCompleted: isCompleted,
                                    repeatWeekly: repeatWeekly,
                                    hasSlotException: false,
                                    exceptionReason: '',
                                  ),
                                ),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppColors.redOf(ctx),
                                ),
                              ),
                            IconButton(
                              tooltip: english ? 'Close' : 'بستن',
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
                                const SizedBox(height: 8),
                                TextFormField(
                                  key: const Key('weekly-slot-tags'),
                                  controller: tagsCtrl,
                                  maxLength: 120,
                                  decoration: InputDecoration(
                                    labelText: english
                                        ? 'Tags (comma separated)'
                                        : 'برچسب‌ها (مثلاً تست، مرور)',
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
                                    return ChoiceChip(
                                      label: Text(
                                        english
                                            ? dayNamesEn[i].substring(0, 3)
                                            : dayNamesFa[i],
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      selected: dayIndex == i,
                                      onSelected: (_) => setSheet(() {
                                        dayIndex = i;
                                        if (existing != null) {
                                          hasSlotException =
                                              hasExceptionForBlock(
                                                dayIndex,
                                                existing.id,
                                              );
                                          final nextReason =
                                              exceptionReasonForBlock(
                                                dayIndex,
                                                existing.id,
                                              );
                                          exReasonCtrl.text =
                                              nextReason.isEmpty
                                              ? (english
                                                    ? 'Cancelled today'
                                                    : 'امروز تعطیل است')
                                              : nextReason;
                                        }
                                      }),
                                    );
                                  }),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  english ? 'Table column' : 'ستون جدول',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final col in effectiveColumns)
                                      ChoiceChip(
                                        key: Key('block-col-chip-${col.id}'),
                                        avatar: Icon(
                                          iconForColumn(col),
                                          size: 16,
                                          color: columnAccentColor(col),
                                        ),
                                        label: Text(
                                          displayColumnTitle(
                                            col,
                                            english: english,
                                          ),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                          ),
                                        ),
                                        selected: columnId == col.id,
                                        onSelected: (_) => setSheet(() {
                                          columnId = col.id;
                                          colorHex = col.colorHex;
                                          if (!userPickedSlotType) {
                                            slotType =
                                                _defaultSlotTypeForColumn(col);
                                          }
                                        }),
                                      ),
                                  ],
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
                                  runSpacing: 6,
                                  children: [
                                    ChoiceChip(
                                      label: Text(
                                        english ? 'Time slot' : 'بازه ساعتی',
                                      ),
                                      selected: slotType == 'timed',
                                      onSelected: (_) => setSheet(() {
                                        userPickedSlotType = true;
                                        slotType = 'timed';
                                      }),
                                    ),
                                    ChoiceChip(
                                      label: Text(
                                        english
                                            ? 'Daily routine'
                                            : 'روتین روزانه / مشق شب',
                                      ),
                                      selected: slotType == 'routine',
                                      onSelected: (_) => setSheet(() {
                                        userPickedSlotType = true;
                                        slotType = 'routine';
                                      }),
                                    ),
                                    ChoiceChip(
                                      label: Text(
                                        english ? 'Full day' : 'تمام روز',
                                      ),
                                      selected: slotType == 'fullDay',
                                      onSelected: (_) => setSheet(() {
                                        userPickedSlotType = true;
                                        slotType = 'fullDay';
                                      }),
                                    ),
                                  ],
                                ),
                                if (slotType == 'timed') ...[
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final range in rangePresets)
                                        ChoiceChip(
                                          label: Text(
                                            formatTimeRangeLabel(
                                              range,
                                              english: english,
                                              compact: true,
                                            ),
                                            style: const TextStyle(
                                              fontSize: 11,
                                            ),
                                          ),
                                          selected:
                                              StudyBlock.parseHHmmToMinutes(
                                                    startTime,
                                                    allowEndOfDay: false,
                                                  ) ==
                                                  range.startMinutes &&
                                              StudyBlock.parseHHmmToMinutes(
                                                    endTime,
                                                    allowEndOfDay: true,
                                                  ) ==
                                                  range.endMinutes,
                                          onSelected: (_) => setSheet(() {
                                            startTime = range.startTime;
                                            endTime = range.endTime;
                                            startCtrl.text = range.startTime;
                                            endCtrl.text = range.endTime;
                                          }),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          key: const Key('weekly-slot-start'),
                                          controller: startCtrl,
                                          keyboardType: TextInputType.datetime,
                                          decoration: InputDecoration(
                                            labelText: english
                                                ? 'Start (HH:MM)'
                                                : 'شروع (مثلاً ۰۸:۰۰)',
                                          ),
                                          onChanged: (v) => setSheet(
                                            () => startTime = v.trim(),
                                          ),
                                          validator: (v) {
                                            if (slotType != 'timed') {
                                              return null;
                                            }
                                            final raw = (v ?? '').trim();
                                            if (raw.isEmpty) {
                                              return english
                                                  ? 'Use HH:MM'
                                                  : 'فرمت HH:MM';
                                            }
                                            final parsed =
                                                StudyBlock.parseHHmmToMinutes(
                                                  raw,
                                                  allowEndOfDay: false,
                                                );
                                            if (parsed == null) {
                                              return english
                                                  ? 'Use HH:MM'
                                                  : 'فرمت HH:MM';
                                            }
                                            return null;
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: TextFormField(
                                          key: const Key('weekly-slot-end'),
                                          controller: endCtrl,
                                          keyboardType: TextInputType.datetime,
                                          decoration: InputDecoration(
                                            labelText: english
                                                ? 'End (HH:MM)'
                                                : 'پایان (مثلاً ۱۰:۰۰)',
                                          ),
                                          onChanged: (v) => setSheet(
                                            () => endTime = v.trim(),
                                          ),
                                          validator: (v) {
                                            if (slotType != 'timed') {
                                              return null;
                                            }
                                            final sRaw = startCtrl.text.trim();
                                            final eRaw = (v ?? '').trim();
                                            if (eRaw.isEmpty) {
                                              return english
                                                  ? 'Use HH:MM'
                                                  : 'فرمت HH:MM';
                                            }
                                            final start = sRaw.isEmpty
                                                ? null
                                                : StudyBlock.parseHHmmToMinutes(
                                                    sRaw,
                                                    allowEndOfDay: false,
                                                  );
                                            final end =
                                                StudyBlock.parseHHmmToMinutes(
                                                  eRaw,
                                                  allowEndOfDay: true,
                                                );
                                            if (end == null) {
                                              return english
                                                  ? 'Use HH:MM'
                                                  : 'فرمت HH:MM';
                                            }
                                            if (start != null && end <= start) {
                                              return english
                                                  ? 'After start'
                                                  : 'باید بعد از شروع باشد';
                                            }
                                            return null;
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 12),
                                if (existing != null)
                                  SwitchListTile.adaptive(
                                    key: const Key('weekly-completed-toggle'),
                                    contentPadding: EdgeInsets.zero,
                                    value: isCompleted,
                                    onChanged: (v) =>
                                        setSheet(() => isCompleted = v),
                                    title: Text(
                                      english ? 'Completed' : 'تکمیل شده',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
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
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                if (existing != null) ...[
                                  const Divider(),
                                  SwitchListTile.adaptive(
                                    key: const Key(
                                      'weekly-slot-exception-toggle',
                                    ),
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
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 11,
                                      ),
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
                              int finalStart = 0;
                              int finalEnd = 1440;
                              if (slotType == 'timed') {
                                final sRaw = startCtrl.text.trim();
                                final eRaw = endCtrl.text.trim();
                                finalStart = StudyBlock.parseHHmmToMinutes(
                                      sRaw,
                                      allowEndOfDay: false,
                                    )!;
                                finalEnd = StudyBlock.parseHHmmToMinutes(
                                      eRaw,
                                      allowEndOfDay: true,
                                    )!;
                              }
                              Navigator.pop(
                                sheetCtx,
                                BlockSheetResult(
                                  action: BlockSheetAction.save,
                                  dayIndex: dayIndex,
                                  columnId: columnId,
                                  slotType: slotType,
                                  title: titleCtrl.text.trim(),
                                  subtitle: subCtrl.text.trim(),
                                  startMinutes: finalStart,
                                  endMinutes: finalEnd,
                                  iconKey: iconKey,
                                  colorHex: colorHex,
                                  tags: StudyBlock.normalizeTags(
                                    _splitTags(tagsCtrl.text),
                                  ),
                                  isCompleted: isCompleted,
                                  repeatWeekly: repeatWeekly,
                                  hasSlotException: hasSlotException,
                                  exceptionReason: exReasonCtrl.text.trim(),
                                ),
                              );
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
}

List<String> _splitTags(String raw) => raw.split(RegExp(r'[,،\n]'));

Future<ColumnSheetResult?> showScheduleColumnEditor(
  BuildContext context, {
  required bool english,
  required int nextOrder,
  required String Function() generateId,
  required bool defaultApplyToWeek,
  ScheduleColumn? existing,
}) {
  final initialDisplayTitle = existing == null
      ? ''
      : displayColumnTitle(existing, english: english);
  final titleCtrl = TextEditingController(text: initialDisplayTitle);
  var type = existing?.type ?? ScheduleColumnType.custom;
  var colorHex = existing?.colorHex ?? kAppColorPresets[1];
  var isVisible = existing?.isVisible ?? true;
  var applyToAllWeekDays = defaultApplyToWeek;
  final formKey = GlobalKey<FormState>();

  return showModalBottomSheet<ColumnSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => _SheetControllers(
      controllers: [titleCtrl],
      child: StatefulBuilder(
        builder: (ctx, setSheet) {
          final muted = AppColors.mutedOf(ctx);
          final previewCol = ScheduleColumn(
            id: existing?.id ?? 'preview',
            title: titleCtrl.text.trim().isEmpty
                ? columnTypeLabel(type, english: english)
                : titleCtrl.text.trim(),
            type: type,
            order: existing?.order ?? nextOrder,
            colorHex: colorHex,
            isVisible: isVisible,
          );
          final previewScene = sceneForColumn(previewCol);
          final previewAccent = columnAccentColor(previewCol);

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
              ),
              child: Material(
                color:
                    Theme.of(ctx).bottomSheetTheme.backgroundColor ??
                    Theme.of(ctx).colorScheme.surface,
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
                                          ? 'Add table column'
                                          : 'افزودن ستون جدید')
                                    : (english ? 'Edit column' : 'ویرایش ستون'),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (existing != null)
                              IconButton(
                                key: const Key('column-delete-btn'),
                                tooltip: english ? 'Remove column' : 'حذف ستون',
                                onPressed: () => Navigator.pop(
                                  sheetCtx,
                                  ColumnSheetResult(
                                    action: ColumnSheetAction.delete,
                                    column: existing,
                                    applyToAllWeekDays: applyToAllWeekDays,
                                  ),
                                ),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppColors.redOf(ctx),
                                ),
                              ),
                            IconButton(
                              tooltip: english ? 'Close' : 'بستن',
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
                                PlannerArtBackdrop(
                                  scene: previewScene,
                                  accent: previewAccent,
                                  imageOpacity: 0.32,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: previewAccent.withValues(
                                            alpha: 0.22,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Icon(
                                          iconForColumn(previewCol),
                                          color: previewAccent,
                                          size: 19,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              previewCol.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                            Text(
                                              columnTypeLabel(
                                                type,
                                                english: english,
                                              ),
                                              style: TextStyle(
                                                color: muted,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  key: const Key('column-title-field'),
                                  controller: titleCtrl,
                                  maxLength: 32,
                                  onChanged: (_) => setSheet(() {}),
                                  decoration: InputDecoration(
                                    labelText: english
                                        ? 'Column title'
                                        : 'عنوان ستون',
                                    hintText: english
                                        ? 'e.g. Night review, Test analysis'
                                        : 'مثلاً مرور شبانه، تحلیل تست',
                                  ),
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                      ? (english
                                            ? 'Enter a column title'
                                            : 'عنوان ستون را وارد کن')
                                      : null,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  english ? 'Section type' : 'نوع بخش',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final candidate
                                        in ScheduleColumnType.values)
                                      ChoiceChip(
                                        label: Text(
                                          columnTypeLabel(
                                            candidate,
                                            english: english,
                                          ),
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                        selected: type == candidate,
                                        onSelected: (_) =>
                                            setSheet(() => type = candidate),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  english ? 'Accent color' : 'رنگ ستون',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final hex in kAppColorPresets)
                                      InkWell(
                                        onTap: () =>
                                            setSheet(() => colorHex = hex),
                                        borderRadius: BorderRadius.circular(99),
                                        child: AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 160,
                                          ),
                                          width: 30,
                                          height: 30,
                                          decoration: BoxDecoration(
                                            color: resolveColorByHex(hex),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color:
                                                  colorHex.toUpperCase() ==
                                                      hex.toUpperCase()
                                                  ? Theme.of(
                                                      ctx,
                                                    ).colorScheme.onSurface
                                                  : Colors.transparent,
                                              width: 2.4,
                                            ),
                                          ),
                                          child:
                                              colorHex.toUpperCase() ==
                                                  hex.toUpperCase()
                                              ? Icon(
                                                  Icons.check_rounded,
                                                  size: 16,
                                                  color: AppColors.onColor(
                                                    resolveColorByHex(hex),
                                                  ),
                                                )
                                              : null,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                SwitchListTile.adaptive(
                                  key: const Key('column-visible-toggle'),
                                  contentPadding: EdgeInsets.zero,
                                  value: isVisible,
                                  onChanged: (v) =>
                                      setSheet(() => isVisible = v),
                                  title: Text(
                                    english
                                        ? 'Visible in table'
                                        : 'نمایش در جدول',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                SwitchListTile.adaptive(
                                  key: const Key('column-apply-week-toggle'),
                                  contentPadding: EdgeInsets.zero,
                                  value: applyToAllWeekDays,
                                  onChanged: (v) =>
                                      setSheet(() => applyToAllWeekDays = v),
                                  title: Text(
                                    english
                                        ? 'Apply to entire week & default'
                                        : 'اعمال روی همه روزهای هفته و پیش‌فرض',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  subtitle: Text(
                                    english
                                        ? 'Turn off to change only the selected day.'
                                        : 'اگر خاموش باشد فقط همین روز تغییر می‌کند.',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                    ),
                                  ),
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
                            key: const Key('column-save-btn'),
                            onPressed: () {
                              if (!formKey.currentState!.validate()) return;
                              final rawTitle = titleCtrl.text.trim();
                              final resolvedTitle =
                                  existing != null &&
                                      rawTitle == initialDisplayTitle
                                  ? existing.title
                                  : rawTitle;
                              final column = ScheduleColumn(
                                id: existing?.id ?? generateId(),
                                title: resolvedTitle,
                                type: type,
                                order: existing?.order ?? nextOrder,
                                colorHex: colorHex,
                                isVisible: isVisible,
                              );
                              Navigator.pop(
                                sheetCtx,
                                ColumnSheetResult(
                                  action: ColumnSheetAction.save,
                                  column: column,
                                  applyToAllWeekDays: applyToAllWeekDays,
                                ),
                              );
                            },
                            child: Text(
                              existing == null
                                  ? (english ? 'Add column' : 'افزودن ستون')
                                  : (english ? 'Save column' : 'ذخیره ستون'),
                            ),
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
}

Future<RemoveColumnChoice> showRemoveColumnConfirmDialog(
  BuildContext context, {
  required bool english,
  required String columnTitle,
  required int blockCount,
}) async {
  final choice = await showDialog<RemoveColumnChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(english ? 'Remove column?' : 'حذف ستون «$columnTitle»؟'),
      content: Text(
        blockCount > 0
            ? (english
                  ? 'This column contains $blockCount study block(s). Keep them saved or delete them too?'
                  : 'این ستون شامل ${faDigits(blockCount)} برنامه است. برنامه‌های آن نگه‌داری شوند یا همراه ستون حذف شوند؟')
            : (english
                  ? 'Remove "$columnTitle" from the planning table?'
                  : 'ستون «$columnTitle» از جدول برنامه‌ریزی حذف شود؟'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, RemoveColumnChoice.cancel),
          child: Text(english ? 'Cancel' : 'لغو'),
        ),
        if (blockCount > 0)
          OutlinedButton(
            key: const Key('remove-column-keep-blocks'),
            onPressed: () => Navigator.pop(ctx, RemoveColumnChoice.keepBlocks),
            child: Text(english ? 'Keep blocks' : 'نگه‌داشتن برنامه‌ها'),
          ),
        FilledButton(
          key: const Key('remove-column-confirm'),
          onPressed: () => Navigator.pop(
            ctx,
            blockCount > 0
                ? RemoveColumnChoice.removeBlocks
                : RemoveColumnChoice.keepBlocks,
          ),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.redOf(ctx),
            foregroundColor: AppColors.onColor(AppColors.redOf(ctx)),
          ),
          child: Text(
            blockCount > 0
                ? (english ? 'Delete all' : 'حذف ستون و برنامه‌ها')
                : (english ? 'Remove' : 'حذف'),
          ),
        ),
      ],
    ),
  );
  return choice ?? RemoveColumnChoice.cancel;
}

Future<TimeSlotRange?> showAddTimeIntervalDialog(
  BuildContext context, {
  required bool english,
  required List<TimeSlotRange> existingIntervals,
}) async {
  final startCtrl = TextEditingController(text: '06:00');
  final endCtrl = TextEditingController(text: '08:00');
  String? errorText;
  const presets = <TimeSlotRange>[
    TimeSlotRange(startMinutes: 5 * 60, endMinutes: 7 * 60),
    TimeSlotRange(startMinutes: 6 * 60, endMinutes: 8 * 60),
    TimeSlotRange(startMinutes: 7 * 60, endMinutes: 9 * 60),
    TimeSlotRange(startMinutes: 22 * 60, endMinutes: 24 * 60),
  ];

  final result = await showDialog<TimeSlotRange>(
    context: context,
    builder: (dialogCtx) => _SheetControllers(
      controllers: [startCtrl, endCtrl],
      child: StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(english ? 'Add hourly interval' : 'افزودن بازه ساعتی'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in presets)
                      ActionChip(
                        label: Text(
                          formatTimeRangeLabel(
                            preset,
                            english: english,
                            compact: true,
                          ),
                          style: const TextStyle(fontSize: 11),
                        ),
                        onPressed: () => setDialog(() {
                          startCtrl.text = preset.startTime;
                          endCtrl.text = preset.endTime;
                          errorText = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('interval-start-field'),
                        controller: startCtrl,
                        keyboardType: TextInputType.datetime,
                        decoration: InputDecoration(
                          labelText: english ? 'Start' : 'شروع',
                          hintText: '06:00',
                        ),
                        onChanged: (_) => setDialog(() => errorText = null),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        key: const Key('interval-end-field'),
                        controller: endCtrl,
                        keyboardType: TextInputType.datetime,
                        decoration: InputDecoration(
                          labelText: english ? 'End' : 'پایان',
                          hintText: '08:00',
                        ),
                        onChanged: (_) => setDialog(() => errorText = null),
                      ),
                    ),
                  ],
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorText!,
                    style: TextStyle(
                      color: AppColors.redOf(ctx),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(english ? 'Cancel' : 'لغو'),
            ),
            FilledButton(
              key: const Key('interval-save-btn'),
              onPressed: () {
                final parsed = TimeSlotRange.tryParseStrings(
                  startCtrl.text,
                  endCtrl.text,
                );
                if (parsed == null) {
                  setDialog(() {
                    errorText = english
                        ? 'Enter valid HH:MM times where end is after start.'
                        : 'ساعت معتبر (مثل ۰۶:۰۰ تا ۰۸:۰۰) وارد کن.';
                  });
                  return;
                }
                if (existingIntervals.any((i) => i.id == parsed.id)) {
                  setDialog(() {
                    errorText = english
                        ? 'This time interval already exists.'
                        : 'این بازه ساعتی از قبل در جدول هست.';
                  });
                  return;
                }
                Navigator.pop(dialogCtx, parsed);
              },
              child: Text(english ? 'Add' : 'افزودن'),
            ),
          ],
        ),
      ),
    ),
  );
  return result;
}

Future<RemoveIntervalChoice> showRemoveIntervalConfirmDialog(
  BuildContext context, {
  required bool english,
  required TimeSlotRange interval,
  required int blockCount,
}) async {
  final choice = await showDialog<RemoveIntervalChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(english ? 'Remove interval?' : 'حذف بازه ساعتی؟'),
      content: Text(
        english
            ? '${formatTimeRangeLabel(interval, english: true)} has $blockCount scheduled block(s). Keep them under "Other" or delete them too?'
            : 'بازه ${formatTimeRangeLabel(interval, english: false)} شامل ${faDigits(blockCount)} برنامه است. برنامه‌ها در بخش «سایر ساعت» بمانند یا همراه بازه حذف شوند؟',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, RemoveIntervalChoice.cancel),
          child: Text(english ? 'Cancel' : 'لغو'),
        ),
        OutlinedButton(
          key: const Key('remove-interval-keep-blocks'),
          onPressed: () => Navigator.pop(ctx, RemoveIntervalChoice.keepBlocks),
          child: Text(english ? 'Keep blocks' : 'نگه‌داشتن برنامه‌ها'),
        ),
        FilledButton(
          key: const Key('remove-interval-confirm'),
          onPressed: () =>
              Navigator.pop(ctx, RemoveIntervalChoice.removeBlocks),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.redOf(ctx),
            foregroundColor: AppColors.onColor(AppColors.redOf(ctx)),
          ),
          child: Text(english ? 'Delete all' : 'حذف بازه و برنامه‌ها'),
        ),
      ],
    ),
  );
  return choice ?? RemoveIntervalChoice.cancel;
}

Future<String?> showDayExceptionDialog(
  BuildContext context, {
  required bool english,
}) async {
  final reasonCtrl = TextEditingController(
    text: english ? 'Day off / exception' : 'کلاس تعطیل است / استثنا',
  );
  return showDialog<String>(
    context: context,
    builder: (ctx) => _SheetControllers(
      controllers: [reasonCtrl],
      child: AlertDialog(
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
    ),
  );
}

class _SheetControllers extends StatefulWidget {
  const _SheetControllers({required this.controllers, required this.child});

  final List<TextEditingController> controllers;
  final Widget child;

  @override
  State<_SheetControllers> createState() => _SheetControllersState();
}

class _SheetControllersState extends State<_SheetControllers> {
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
