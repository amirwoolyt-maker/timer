// ignore_for_file: deprecated_member_use
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/gamification/xp_pet_service.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import 'study_tools_store.dart';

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

String _asciiDigits(String input) {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var out = input;
  for (var i = 0; i < 10; i++) {
    out = out.replaceAll(fa[i], '$i').replaceAll(ar[i], '$i');
  }
  return out;
}

/// Pops up right after stopping/finishing a real study session (`>= 1 min`)
/// so the student can log solved Konkoor test counts and an optional note.
Future<void> showPostSessionDetailsSheet(
  BuildContext context, {
  required AppDatabase db,
  required String sessionId,
  required String initialSubject,
  required int durationMinutes,
  required bool english,
}) async {
  final countCtrl = TextEditingController();
  final noteCtrl = TextEditingController();

  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      final scheme = Theme.of(sheetCtx).colorScheme;
      final solidSurface =
          Theme.of(sheetCtx).bottomSheetTheme.backgroundColor ?? scheme.surface;
      final muted = AppColors.mutedOf(sheetCtx);
      return _SheetControllers(
        controllers: [countCtrl, noteCtrl],
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom),
          child: Container(
            key: const Key('post-session-sheet'),
            decoration: BoxDecoration(
              color: solidSurface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Theme.of(sheetCtx).dividerColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      english ? 'Session details' : 'جزئیات جلسه مطالعه',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      english
                          ? '$initialSubject · $durationMinutes min saved'
                          : '$initialSubject · ${faDigits(durationMinutes)} دقیقه ثبت شد',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: const Key('post-session-test-count'),
                      controller: countCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: english
                            ? 'Solved questions / tests (optional)'
                            : 'تعداد تست حل‌شده (اختیاری)',
                        hintText: english ? 'e.g. 25' : 'مثلاً ۲۵',
                        prefixIcon: const Icon(Icons.quiz_outlined),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      maxLength: 100,
                      decoration: InputDecoration(
                        labelText: english
                            ? 'Chapter / short note (optional)'
                            : 'مبحث یا یادداشت کوتاه (اختیاری)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(sheetCtx, false),
                          child: Text(english ? 'Skip' : 'رد کردن'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            key: const Key('post-session-save'),
                            onPressed: () => Navigator.pop(sheetCtx, true),
                            child: Text(english ? 'Save details' : 'ثبت جزئیات'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  if (saved != true) return;
  final count = int.tryParse(_asciiDigits(countCtrl.text.trim())) ?? 0;
  if (count <= 0) return;
  await appendTestLog(
    db,
    TestLogEntry(
      id: const Uuid().v4(),
      sessionId: sessionId,
      subject: initialSubject.trim().isEmpty
          ? (english ? 'Free study' : 'مطالعه آزاد')
          : initialSubject.trim(),
      count: count.clamp(1, 5000),
      date: isoDateKey(DateTime.now()),
      note: noteCtrl.text.trim(),
    ),
  );
}

/// Bulk daily manual entry sheet for logging study minutes AND solved tests
/// together for any day & subject.
Future<void> showBulkDailyLogSheet(
  BuildContext context,
  WidgetRef ref, {
  List<String> suggestedSubjects = const <String>[],
}) async {
  final english = ref.read(languageProvider);
  final now = DateTime.now();
  var selectedDate = DateTime(now.year, now.month, now.day);
  final subjectCtrl = TextEditingController(
    text: suggestedSubjects.isNotEmpty
        ? suggestedSubjects.first
        : (english ? 'Free study' : 'مطالعه آزاد'),
  );
  final minutesCtrl = TextEditingController();
  final testsCtrl = TextEditingController();
  final noteCtrl = TextEditingController();

  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => _SheetControllers(
      controllers: [subjectCtrl, minutesCtrl, testsCtrl, noteCtrl],
      child: StatefulBuilder(
        builder: (ctx, setSheet) {
          final scheme = Theme.of(ctx).colorScheme;
          final solidSurface =
              Theme.of(ctx).bottomSheetTheme.backgroundColor ?? scheme.surface;
          final muted = AppColors.mutedOf(ctx);

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: Container(
              key: const Key('bulk-log-sheet'),
              decoration: BoxDecoration(
                color: solidSurface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Theme.of(ctx).dividerColor,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              english
                                  ? 'Bulk daily log / manual report'
                                  : 'ثبت یکجای روز / گزارش دستی',
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx, false),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: DateTime(now.year - 2),
                            lastDate: DateTime(now.year, now.month, now.day),
                          );
                          if (picked != null) {
                            setSheet(() {
                              selectedDate = DateTime(
                                picked.year,
                                picked.month,
                                picked.day,
                              );
                            });
                          }
                        },
                        icon: const Icon(Icons.calendar_today_rounded, size: 16),
                        label: Text(
                          english
                              ? 'Date: ${formatJalali(selectedDate, english: true)}'
                              : 'تاریخ: ${formatJalali(selectedDate)}',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('bulk-log-subject'),
                        controller: subjectCtrl,
                        decoration: InputDecoration(
                          labelText: english ? 'Subject' : 'درس',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('bulk-log-minutes'),
                              controller: minutesCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: english
                                    ? 'Study minutes'
                                    : 'دقیقه مطالعه',
                                hintText: english ? 'e.g. 90' : 'مثلاً ۹۰',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              key: const Key('bulk-log-tests'),
                              controller: testsCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: english
                                    ? 'Solved tests'
                                    : 'تعداد تست',
                                hintText: english ? 'e.g. 40' : 'مثلاً ۴۰',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: noteCtrl,
                        maxLength: 100,
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Chapter / note (optional)'
                              : 'مبحث / توضیح کوتاه (اختیاری)',
                        ),
                      ),
                      Text(
                        english
                            ? 'Enter study minutes, solved tests, or both.'
                            : 'می‌توانی فقط زمان، فقط تعداد تست، یا هر دو را یکجا ثبت کنی.',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('bulk-log-save'),
                        onPressed: () => Navigator.pop(sheetCtx, true),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(english ? 'Save report' : 'ثبت گزارش'),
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

  if (saved != true) return;
  final minutes = (int.tryParse(_asciiDigits(minutesCtrl.text.trim())) ?? 0)
      .clamp(0, kMaxStudySessionMinutes * 4);
  final tests = (int.tryParse(_asciiDigits(testsCtrl.text.trim())) ?? 0)
      .clamp(0, 5000);
  if (minutes <= 0 && tests <= 0) return;

  final db = ref.read(databaseProvider);
  final cleanSubject = subjectCtrl.text.trim().isEmpty
      ? (english ? 'Free study' : 'مطالعه آزاد')
      : subjectCtrl.text.trim();
  final id = const Uuid().v4();

  if (minutes > 0) {
    final stamp = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      now.hour,
      now.minute,
    );
    await db.into(db.studySessions).insertOnConflictUpdate(
      StudySessionsCompanion.insert(
        id: id,
        subject: Value(cleanSubject),
        durationMinutes: minutes,
        startedAt: stamp,
      ),
    );
  }
  if (tests > 0) {
    await appendTestLog(
      db,
      TestLogEntry(
        id: const Uuid().v4(),
        sessionId: minutes > 0 ? id : null,
        subject: cleanSubject,
        count: tests,
        date: isoDateKey(selectedDate),
        note: noteCtrl.text.trim(),
      ),
    );
  }
}
