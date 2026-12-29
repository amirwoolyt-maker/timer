// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import 'study_tools_store.dart';

/// Compact interactive D-Day countdown pill shown on Home / Dashboard hero cards.
class DDayBadge extends ConsumerWidget {
  const DDayBadge({this.onDarkHero = false, super.key});

  final bool onDarkHero;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final prefs =
        ref.watch(preferencesProvider).asData?.value ?? const <AppPreference>[];
    final goal = loadDDay(prefs);
    final primary = Theme.of(context).colorScheme.primary;
    final days = goal?.daysRemaining();

    final String label;
    if (goal == null || days == null) {
      label = english ? 'Set D-Day' : 'تنظیم روزشمار';
    } else if (days == 0) {
      label = english ? '${goal.title}: Today!' : '${goal.title}: امروز!';
    } else if (days > 0) {
      label = english
          ? '${goal.title} · $days d'
          : '${goal.title} · ${faDigits(days)} روز';
    } else {
      final passed = days.abs();
      label = english
          ? '${goal.title} · +$passed d'
          : '${goal.title} · ${faDigits(passed)} روز گذشته';
    }

    final fg = onDarkHero ? Colors.white : primary;
    final bg = onDarkHero
        ? Colors.white.withValues(alpha: .16)
        : primary.withValues(alpha: .12);
    final border = onDarkHero
        ? Colors.white.withValues(alpha: .28)
        : primary.withValues(alpha: .32);

    return InkWell(
      key: const Key('dday-badge'),
      borderRadius: BorderRadius.circular(999),
      onTap: () => showDDaySheet(context, ref),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.event_available_rounded, size: 13, color: fg),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DDayControllers extends StatefulWidget {
  const _DDayControllers({required this.controllers, required this.child});
  final List<TextEditingController> controllers;
  final Widget child;

  @override
  State<_DDayControllers> createState() => _DDayControllersState();
}

class _DDayControllersState extends State<_DDayControllers> {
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

String _toAsciiDigits(String input) {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var out = input;
  for (var i = 0; i < 10; i++) {
    out = out.replaceAll(fa[i], '$i').replaceAll(ar[i], '$i');
  }
  return out;
}

/// Opens a solid-surface modal bottom sheet to configure the exam / Konkoor D-Day.
Future<void> showDDaySheet(BuildContext context, WidgetRef ref) async {
  final english = ref.read(languageProvider);
  final prefs =
      ref.read(preferencesProvider).asData?.value ?? const <AppPreference>[];
  final existing = loadDDay(prefs);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  var selectedDate =
      existing?.targetDate ?? today.add(const Duration(days: 150));
  final titleCtrl = TextEditingController(
    text: existing?.title ?? (english ? 'Konkoor' : 'کنکور'),
  );
  final daysCtrl = TextEditingController(
    text: '${selectedDate.difference(today).inDays}',
  );

  final action = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => _DDayControllers(
      controllers: [titleCtrl, daysCtrl],
      child: StatefulBuilder(
        builder: (ctx, setSheet) {
          final scheme = Theme.of(ctx).colorScheme;
          final solidSurface =
              Theme.of(ctx).bottomSheetTheme.backgroundColor ?? scheme.surface;
          final muted = AppColors.mutedOf(ctx);

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: Container(
              key: const Key('dday-sheet'),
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
                                  ? 'Exam D-Day countdown'
                                  : 'روزشمار کنکور / امتحان (D-Day)',
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('dday-title-field'),
                        controller: titleCtrl,
                        maxLength: 30,
                        decoration: InputDecoration(
                          labelText: english ? 'Event title' : 'عنوان رویداد',
                          hintText: english ? 'Konkoor / Finals' : 'مثلاً: کنکور یا امتحان نهایی',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('dday-days-field'),
                        controller: daysCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Days remaining'
                              : 'چند روز باقی مانده؟',
                          hintText: english ? 'e.g. 150' : 'مثلاً ۱۵۰',
                        ),
                        onChanged: (raw) {
                          final parsed = int.tryParse(
                            _toAsciiDigits(raw.trim()),
                          );
                          if (parsed != null && parsed >= 0 && parsed <= 3650) {
                            setSheet(() {
                              selectedDate = today.add(Duration(days: parsed));
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate.isBefore(today)
                                ? today
                                : selectedDate,
                            firstDate: today,
                            lastDate: today.add(const Duration(days: 3650)),
                          );
                          if (picked != null) {
                            final norm = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                            );
                            setSheet(() {
                              selectedDate = norm;
                              daysCtrl.text = '${norm.difference(today).inDays}';
                            });
                          }
                        },
                        icon: const Icon(Icons.calendar_month_rounded, size: 18),
                        label: Text(
                          english
                              ? 'Target date: ${formatJalali(selectedDate, english: true)}'
                              : 'تاریخ هدف: ${formatJalali(selectedDate)}',
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        english
                            ? 'Shown on your Tasks and Dashboard cards.'
                            : 'این شمارشگر در صفحه کارها و داشبورد آمار نمایش داده می‌شود.',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          if (existing != null) ...[
                            TextButton(
                              key: const Key('dday-clear'),
                              onPressed: () => Navigator.pop(sheetCtx, 'clear'),
                              child: Text(english ? 'Remove' : 'حذف'),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: FilledButton(
                              key: const Key('dday-save'),
                              onPressed: () => Navigator.pop(sheetCtx, 'save'),
                              child: Text(english ? 'Save D-Day' : 'ذخیره روزشمار'),
                            ),
                          ),
                        ],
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

  final db = ref.read(databaseProvider);
  if (action == 'clear') {
    await saveDDay(db, null);
    return;
  }
  if (action == 'save') {
    final cleanTitle = titleCtrl.text.trim();
    final typedDays = int.tryParse(_toAsciiDigits(daysCtrl.text.trim()));
    final target = (typedDays != null && typedDays >= 0 && typedDays <= 3650)
        ? today.add(Duration(days: typedDays))
        : selectedDate;
    await saveDDay(
      db,
      DDayGoal(
        title: cleanTitle.isEmpty ? (english ? 'Konkoor' : 'کنکور') : cleanTitle,
        targetDate: target,
      ),
    );
  }
}
