import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/animated_capsule.dart';

/// Minimum allowed Jalali year for cycle start dates (strictly >= 1405).
const kMinCycleJalaliYear = 1405;

enum CyclePhase { menstrual, follicular, ovulation, luteal }

class CyclePhaseInfo {
  const CyclePhaseInfo({
    required this.phase,
    required this.title,
    required this.titleEn,
    required this.rangeText,
    required this.studyTip,
    required this.nutritionTip,
    required this.color,
  });

  final CyclePhase phase;
  final String title;
  final String titleEn;
  final String rangeText;
  final String studyTip;
  final String nutritionTip;
  final Color color;
}

CyclePhaseInfo cyclePhaseForDay(int day, int cycleLength, int periodLength) {
  final ovDay = (cycleLength - 14).clamp(periodLength + 2, cycleLength - 7);
  if (day <= periodLength) {
    return CyclePhaseInfo(
      phase: CyclePhase.menstrual,
      title: 'فاز قاعدگی',
      titleEn: 'Menstrual phase',
      rangeText: 'روز ۱ تا ${faDigits(periodLength)}',
      studyTip:
          'مطابق پایش‌های انرژی، در روزهای اول مطالعهٔ مروری و سبک‌تر (پارت‌های ۲۵ دقیقه‌ای) و خواب کافی بهتر جواب می‌دهد.',
      nutritionTip:
          'آب کافی، غذاهای سرشار از آهن (عدس، اسفناج، گوشت یا خرما همراه ویتامین C) و گرمای ملایم برای کاهش گرفتگی.',
      color: const Color(0xFFE11D48),
    );
  }
  if (day < ovDay - 1) {
    return CyclePhaseInfo(
      phase: CyclePhase.follicular,
      title: 'فاز فولیکولار',
      titleEn: 'Follicular phase',
      rangeText: 'روز ${faDigits(periodLength + 1)} تا ${faDigits(ovDay - 2)}',
      studyTip:
          'با افزایش تدریجی استروژن معمولاً تمرکز و انگیزه بالاتر است؛ بهترین زمان برای یادگیری مباحث سنگین و جدید.',
      nutritionTip:
          'پروتئین متعادل، سبزیجات تازه و کربوهیدرات پیچیده (جو دوسر، برنج قهوه‌ای) برای حفظ انرژی پایدار.',
      color: const Color(0xFF0D9488),
    );
  }
  if (day <= ovDay + 1) {
    return CyclePhaseInfo(
      phase: CyclePhase.ovulation,
      title: 'فاز تخمک‌گذاری',
      titleEn: 'Ovulation window',
      rangeText: 'حدود روز ${faDigits(ovDay)}',
      studyTip:
          'اوج هوشیاری و ارتباط کلامی در بسیاری از افراد؛ مناسب برای آزمون‌های شبیه‌ساز، رفع اشکال و تست زمان‌دار.',
      nutritionTip:
          'آبرسانی مناسب، فیبر، میوه‌ها و مغزها و ادامهٔ تحرک بدنی منظم.',
      color: const Color(0xFFD97706),
    );
  }
  return CyclePhaseInfo(
    phase: CyclePhase.luteal,
    title: 'فاز لوتئال',
    titleEn: 'Luteal phase',
    rangeText: 'روز ${faDigits(ovDay + 2)} تا ${faDigits(cycleLength)}',
    studyTip:
        'در هفتهٔ قبل از قاعدگی احتمال خستگی یا PMS بیشتر است؛ کارها را کوچک‌تر کنید، مرور و جمع‌بندی انجام دهید و کافئین را کم کنید.',
    nutritionTip:
        'منیزیم (موز، بادام، شکلات تلخ)، کاهش نمک/شکر ساده و پیاده‌روی ملایم به کاهش نفخ و نوسان خلق کمک می‌کند.',
    color: const Color(0xFF7C3AED),
  );
}

const _symptomChips = <String>[
  'گرفتگی شکم',
  'سردرد',
  'خستگی',
  'نفخ',
  'حساسیت سینه',
  'نوسان خلق',
  'بی‌خوابی',
  'کاهش تمرکز',
  'پر انرژی',
];

bool isCycleTrackerAllowed(String gender) => gender == 'female';

/// Returns a Jalali validation error message if [date] is invalid (before 1405 or in the future).
String? validateCycleStartDate(DateTime date, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final d = DateTime(date.year, date.month, date.day);
  final j = Jalali.fromDateTime(d);
  if (j.year < kMinCycleJalaliYear) {
    return 'تاریخ شروع چرخه نمی‌تواند قبل از سال ۱۴۰۵ باشد.';
  }
  if (d.isAfter(today)) {
    return 'تاریخ شروع نمی‌تواند در آینده باشد.';
  }
  return null;
}

class EvidenceBasedCycleTracker extends ConsumerStatefulWidget {
  const EvidenceBasedCycleTracker({
    required this.gender,
    required this.english,
    required this.rows,
    required this.onSave,
    super.key,
  });

  final String gender;
  final bool english;
  final List<Map<String, dynamic>> rows;
  final Future<void> Function(List<Map<String, dynamic>> rows) onSave;

  @override
  ConsumerState<EvidenceBasedCycleTracker> createState() =>
      _EvidenceBasedCycleTrackerState();
}

class _EvidenceBasedCycleTrackerState
    extends ConsumerState<EvidenceBasedCycleTracker> {
  Future<DateTime?> _pickCycleDate() async {
    final now = DateTime.now();
    final currentJ = Jalali.fromDateTime(now);
    var year = math.max(kMinCycleJalaliYear, currentJ.year);
    var month = currentJ.year < kMinCycleJalaliYear ? 1 : currentJ.month;
    var day = currentJ.year < kMinCycleJalaliYear ? 1 : currentJ.day;
    final maxYear = math.max(kMinCycleJalaliYear, currentJ.year);
    final years = List.generate(maxYear - kMinCycleJalaliYear + 1, (i) => kMinCycleJalaliYear + i);

    return showDialog<DateTime>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final daysInMonth = Jalali(year, month, 1).monthLength;
          if (day > daysInMonth) day = daysInMonth;
          return AlertDialog(
            title: Text(widget.english ? 'Cycle start date' : 'تاریخ شروع چرخه (۱۴۰۵ به بعد)'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: year,
                    menuMaxHeight: 240,
                    decoration: InputDecoration(labelText: widget.english ? 'Year' : 'سال'),
                    items: years
                        .map((y) => DropdownMenuItem(value: y, child: Text(faDigits(y))))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setLocal(() => year = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: month,
                    menuMaxHeight: 260,
                    decoration: InputDecoration(labelText: widget.english ? 'Month' : 'ماه'),
                    items: List.generate(12, (i) => i + 1)
                        .map(
                          (m) => DropdownMenuItem(
                            value: m,
                            child: Text(Jalali(year, m, 1).formatter.mN),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setLocal(() => month = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: day,
                    menuMaxHeight: 260,
                    decoration: InputDecoration(labelText: widget.english ? 'Day' : 'روز'),
                    items: List.generate(daysInMonth, (i) => i + 1)
                        .map((d) => DropdownMenuItem(value: d, child: Text(faDigits(d))))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setLocal(() => day = v);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(widget.english ? 'Cancel' : 'انصراف'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.of(ctx).pop(Jalali(year, month, day).toDateTime()),
                child: Text(widget.english ? 'Select' : 'انتخاب'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _addCycle() async {
    final date = await _pickCycleDate();
    if (date == null || !mounted) return;
    final dateError = validateCycleStartDate(date);
    if (dateError != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(dateError)));
      return;
    }

    var cycleLen = 28;
    var periodLen = 5;
    var painLevel = 1;
    var flow = 'متوسط';
    final selectedSymptoms = <String>{};
    final notesCtrl = TextEditingController();
    var notesText = '';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => _DialogControllers(
        controllers: [notesCtrl],
        child: StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
          title: Text(widget.english ? 'Log cycle start' : 'ثبت چرخه جدید'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.english
                      ? 'Start: ${formatJalali(date)}'
                      : 'شروع: ${formatJalali(date)}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.english
                      ? 'Typical cycle length: $cycleLen days (normal: 21–35)'
                      : 'طول معمول چرخه: ${faDigits(cycleLen)} روز (نرمال: ۲۱ تا ۳۵)',
                ),
                Slider(
                  value: cycleLen.toDouble(),
                  min: 18,
                  max: 45,
                  divisions: 27,
                  onChanged: (v) => setLocal(() => cycleLen = v.round()),
                ),
                Text(
                  widget.english
                      ? 'Bleeding duration: $periodLen days (normal: 2–7)'
                      : 'مدت خون‌ریزی: ${faDigits(periodLen)} روز (نرمال: ۲ تا ۷)',
                ),
                Slider(
                  value: periodLen.toDouble(),
                  min: 1,
                  max: 10,
                  divisions: 9,
                  onChanged: (v) => setLocal(() => periodLen = v.round()),
                ),
                Text(
                  widget.english
                      ? 'Pain / cramp intensity: $painLevel of 3'
                      : 'شدت درد / گرفتگی: ${faDigits(painLevel)} از ۳',
                ),
                Slider(
                  value: painLevel.toDouble(),
                  min: 0,
                  max: 3,
                  divisions: 3,
                  onChanged: (v) => setLocal(() => painLevel = v.round()),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ('کم', 'Light'),
                    ('متوسط', 'Medium'),
                    ('زیاد', 'Heavy'),
                  ]
                      .map(
                        (f) => ChoiceChip(
                          label: Text(
                            widget.english
                                ? 'Flow: ${f.$2}'
                                : 'شدت: ${f.$1}',
                          ),
                          selected: flow == f.$1,
                          onSelected: (_) => setLocal(() => flow = f.$1),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.english ? 'Symptoms:' : 'علائم:',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _symptomChips
                      .map(
                        (s) => FilterChip(
                          label: Text(s, style: const TextStyle(fontSize: 11.5)),
                          selected: selectedSymptoms.contains(s),
                          onSelected: (on) => setLocal(() {
                            if (on) {
                              selectedSymptoms.add(s);
                            } else {
                              selectedSymptoms.remove(s);
                            }
                          }),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: widget.english
                        ? 'Personal notes (optional)'
                        : 'یادداشت شخصی (اختیاری)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(widget.english ? 'Cancel' : 'انصراف'),
            ),
            FilledButton(
              onPressed: () {
                notesText = notesCtrl.text.trim();
                Navigator.of(ctx).pop(true);
              },
              child: Text(widget.english ? 'Save' : 'ذخیره'),
            ),
          ],
        ),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final duplicateDay = widget.rows.any((r) {
      final existing = DateTime.tryParse('${r['start']}')?.toLocal();
      return existing != null &&
          existing.year == date.year &&
          existing.month == date.month &&
          existing.day == date.day;
    });
    if (duplicateDay) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.english
                ? 'A cycle is already logged for this day.'
                : 'برای این روز قبلاً چرخه ثبت شده.',
          ),
        ),
      );
      return;
    }

    await widget.onSave([
      ...widget.rows,
      {
        'id': const Uuid().v4(),
        'start': date.toIso8601String(),
        'cycleLength': cycleLen,
        'periodLength': periodLen,
        'painLevel': painLevel,
        'flow': flow,
        'symptoms': selectedSymptoms.join('، '),
        'notes': notesText,
      },
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final en = widget.english;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = AppColors.mutedOf(context);
    final rose = AppColors.redOf(context);

    // STRICT GENDER GATE: Active ONLY for female users!
    if (!isCycleTrackerAllowed(widget.gender)) {
      return Container(
        key: const Key('cycle-locked-notice'),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: theme.dividerColor),
        ),
        child: Column(
          children: [
            Icon(Icons.lock_outline_rounded, size: 44, color: muted),
            const SizedBox(height: 12),
            Text(
              en
                  ? 'This section is enabled for female profiles only.'
                  : 'بخش چرخهٔ سلامت فقط برای کاربران خانم فعال است.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              en
                  ? 'Update your gender in Profile if this was set incorrectly.'
                  : 'اگر جنسیت در پروفایل اشتباه ثبت شده، از صفحهٔ پروفایل آن را بررسی کن (هر ماه ۱ بار قابل تغییر است).',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12, height: 1.75),
            ),
          ],
        ),
      );
    }

    // Filter out any legacy entries older than 1405 from active countdown calculations.
    final validRows = widget.rows.where((r) {
      final dt = DateTime.tryParse('${r['start']}');
      if (dt == null) return false;
      return Jalali.fromDateTime(dt).year >= kMinCycleJalaliYear;
    }).toList()
      ..sort((a, b) => '${b['start']}'.compareTo('${a['start']}'));

    final latest = validRows.firstOrNull;
    final start = latest == null ? null : DateTime.tryParse('${latest['start']}');
    final cycleLen = (latest?['cycleLength'] as num?)?.toInt() ?? 28;
    final periodLen = (latest?['periodLength'] as num?)?.toInt() ?? 5;
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final cycleDay = start == null
        ? 0
        : (todayDate.difference(DateTime(start.year, start.month, start.day)).inDays + 1)
              .clamp(1, cycleLen * 2);
    final clampedDay = start == null ? 1 : cycleDay.clamp(1, cycleLen);
    final daysRemaining = start?.add(Duration(days: cycleLen)).difference(todayDate).inDays;
    final phase = cyclePhaseForDay(clampedDay, cycleLen, periodLen);
    final irregularWarning = cycleLen < 21 || cycleLen > 35;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          en ? 'Cycle health & study guide' : 'چرخهٔ سلامت و پایش علمی',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          en
              ? 'Grounded in ACOG, NHS & WHO guidelines. Records stay strictly private on this device.'
              : 'مبتنی بر راهنماهای علمی ACOG، NHS و WHO؛ تمام اطلاعات کاملاً خصوصی روی گوشی تو می‌ماند.',
          style: TextStyle(color: muted, fontSize: 12, height: 1.7),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const Key('cycle-add'),
          onPressed: _addCycle,
          icon: const Icon(Icons.add_rounded),
          label: Text(en ? 'Log new cycle (1405+)' : 'ثبت شروع چرخه جدید (۱۴۰۵ به بعد)'),
        ),
        const SizedBox(height: 14),
        if (start != null) ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: phase.color.withValues(alpha: .42)),
            ),
            child: Column(
              children: [
                SizedBox(
                  width: 170,
                  height: 170,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size.square(170),
                        painter: _CycleRingPainter(
                          cycleLength: cycleLen,
                          periodLength: periodLen,
                          currentDay: clampedDay,
                          phaseColor: phase.color,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'روز ${faDigits(cycleDay)}',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'از ${faDigits(cycleLen)} روز',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          MiniCapsuleBadge(
                            label: phase.title,
                            color: phase.color,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  daysRemaining == null
                      ? ''
                      : daysRemaining <= 0
                      ? 'موعد تقریبی رسیده است؛ با شروع دوره جدید ثبت کن.'
                      : 'حدود ${faDigits(daysRemaining)} روز تا دورهٔ بعدی (${formatJalali(start.add(Duration(days: cycleLen)))})',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (irregularWarning)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.amberOf(context).withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'یادآور علمی: طول چرخهٔ معمول در بزرگسالان ۲۱ تا ۳۵ روز است. اگر این الگو مکرراً تکرار می‌شود، با پزشک مشورت کن.',
                        style: TextStyle(fontSize: 11.5, height: 1.7),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: phase.color.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: phase.color.withValues(alpha: .32)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'توصیهٔ هوشمند ${phase.title} (${phase.rangeText})',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: phase.color,
                  ),
                ),
                const SizedBox(height: 8),
                Text('📚 مطالعه و تمرکز: ${phase.studyTip}', style: const TextStyle(fontSize: 12, height: 1.75)),
                const SizedBox(height: 6),
                Text('🥗 تغذیه و مراقبت: ${phase.nutritionTip}', style: const TextStyle(fontSize: 12, height: 1.75)),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ] else
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: theme.dividerColor),
            ),
            child: Column(
              children: [
                Icon(Icons.spa_outlined, color: rose, size: 32),
                const SizedBox(height: 8),
                const Text(
                  'اولین چرخهٔ ۱۴۰۵ به بعد را ثبت کن تا تایمر ۴ فازی و توصیه‌های علمی فعال شوند.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, height: 1.7),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        // Medical red flags card (ACOG / NHS / WHO)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.health_and_safety_outlined, color: rose, size: 19),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'چه زمانی به پزشک مراجعه کنیم؟ (منبع: ACOG / NHS)',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                '• چرخه‌های مکرراً کوتاه‌تر از ۲۱ روز یا طولانی‌تر از ۳۵ روز\n'
                '• قطع قاعدگی به مدت ۳ ماه متوالی یا بیشتر\n'
                '• خونریزی بسیار شدید (نیاز به تعویض پد در کمتر از ۲ ساعت)\n'
                '• درد شدیدی که مانع درس‌خواندن یا فعالیت روزانه شود\n'
                '• خونریزی یا لکه‌بینی غیرعادی بین دو دوره\n'
                '• علائم روحی شدید پیش از دوره (احتمال PMDD)',
                style: TextStyle(fontSize: 11.8, height: 1.85),
              ),
              const SizedBox(height: 6),
              Text(
                'سلب مسئولیت: این ابزار آموزشی و برای پایش شخصی است؛ جایگزین تشخیص پزشک یا روش پیشگیری نیست.',
                style: TextStyle(color: muted, fontSize: 10.5, height: 1.6),
              ),
            ],
          ),
        ),
        if (validRows.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('تاریخچه چرخه‌های ثبت‌شده', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          ...validRows.map(
            (r) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            formatJalali(DateTime.parse('${r['start']}')),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          tooltip: 'حذف رکورد',
                          onPressed: () async {
                            await widget.onSave(
                              widget.rows.where((v) => v['id'] != r['id']).toList(),
                            );
                          },
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ],
                    ),
                    Text(
                      'چرخه ${faDigits(r['cycleLength'] ?? 28)} روز · خون‌ریزی ${faDigits(r['periodLength'] ?? 5)} روز'
                      '${r['flow'] != null ? ' · شدت ${r['flow']}' : ''}'
                      '${r['painLevel'] != null ? ' · درد ${faDigits(r['painLevel'])}/۳' : ''}',
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                    if ('${r['symptoms'] ?? ''}'.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('علائم: ${r['symptoms']}', style: const TextStyle(fontSize: 11.5)),
                      ),
                    if ('${r['notes'] ?? ''}'.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('${r['notes']}', style: const TextStyle(fontSize: 11.5)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CycleRingPainter extends CustomPainter {
  const _CycleRingPainter({
    required this.cycleLength,
    required this.periodLength,
    required this.currentDay,
    required this.phaseColor,
  });

  final int cycleLength;
  final int periodLength;
  final int currentDay;
  final Color phaseColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 12;
    final rect = Rect.fromCircle(center: center, radius: radius);
    const stroke = 12.0;

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = Colors.grey.withValues(alpha: .18);
    canvas.drawCircle(center, radius, trackPaint);

    // Draw 4 subtle phase arcs.
    final ovDay = (cycleLength - 14).clamp(periodLength + 2, cycleLength - 7);
    double toRad(double day) => -math.pi / 2 + (day / cycleLength) * 2 * math.pi;

    void arc(double startDay, double endDay, Color color) {
      final sweep = math.max(0.05, ((endDay - startDay) / cycleLength) * 2 * math.pi);
      canvas.drawArc(
        rect,
        toRad(startDay),
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt
          ..color = color.withValues(alpha: .35),
      );
    }

    arc(0, periodLength.toDouble(), const Color(0xFFE11D48));
    arc(periodLength.toDouble(), (ovDay - 1).toDouble(), const Color(0xFF0D9488));
    arc((ovDay - 1).toDouble(), (ovDay + 1).toDouble(), const Color(0xFFD97706));
    arc((ovDay + 1).toDouble(), cycleLength.toDouble(), const Color(0xFF7C3AED));

    // Active progress dot.
    final angle = toRad(currentDay - 0.5);
    final dot = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
    canvas.drawCircle(dot, 8.5, Paint()..color = phaseColor);
    canvas.drawCircle(dot, 4.0, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _CycleRingPainter oldDelegate) => true;
}

/// Keeps dialog controllers alive until the dialog route finishes its exit animation.
class _DialogControllers extends StatefulWidget {
  const _DialogControllers({required this.controllers, required this.child});
  final List<TextEditingController> controllers;
  final Widget child;
  @override
  State<_DialogControllers> createState() => _DialogControllersState();
}

class _DialogControllersState extends State<_DialogControllers> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
