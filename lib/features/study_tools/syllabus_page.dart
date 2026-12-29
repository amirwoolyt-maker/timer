// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/catalog/iran_curriculum.dart';
import '../../data/catalog/iran_syllabus.dart';
import '../../data/repositories/providers.dart';
import '../feature_pages.dart';
import 'study_tools_store.dart';

IconData _subjectIcon(CurriculumSubject subject) {
  final id = subject.id;
  if (id.contains('math') || id.contains('calc') || id.contains('disc') || id.contains('stat')) {
    return Icons.calculate_outlined;
  }
  if (id.contains('geom')) return Icons.hexagon_outlined;
  if (id.contains('phys')) return Icons.bolt_rounded;
  if (id.contains('chem')) return Icons.science_outlined;
  if (id.contains('bio')) return Icons.biotech_outlined;
  if (id.contains('geo')) return Icons.public_rounded;
  if (id.contains('english')) return Icons.translate_rounded;
  if (id.contains('arabic')) return Icons.menu_book_rounded;
  if (id.contains('farsi') || id.contains('negaresh') || id.contains('fonoon')) {
    return Icons.auto_stories_rounded;
  }
  if (id.contains('dini') || id.contains('payam') || id.contains('hedieh')) {
    return Icons.mosque_outlined;
  }
  if (id.contains('hist') || id.contains('social') || id.contains('socio') || id.contains('hoviat')) {
    return Icons.history_edu_rounded;
  }
  if (id.contains('logic') || id.contains('phil') || id.contains('psych')) {
    return Icons.psychology_outlined;
  }
  if (id.contains('econ')) return Icons.trending_up_rounded;
  if (id.contains('health') || id.contains('env')) return Icons.spa_outlined;
  if (id.contains('media') || id.contains('tech')) return Icons.devices_outlined;
  if (id.contains('art')) return Icons.palette_outlined;
  return subject.group == CurriculumGroup.specialized
      ? Icons.workspace_premium_outlined
      : Icons.book_outlined;
}

class SyllabusPage extends ConsumerStatefulWidget {
  const SyllabusPage({super.key});

  @override
  ConsumerState<SyllabusPage> createState() => _SyllabusPageState();
}

class _SyllabusPageState extends ConsumerState<SyllabusPage> {
  CurriculumGroup? _groupFilter;
  String? _selectedSubjectId;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final prefs = ref.watch(preferencesProvider).asData?.value ?? const [];
    final progressMap = loadSyllabusProgress(prefs);
    final completedKeys = {
      for (final e in progressMap.entries)
        if (e.value.completed) e.key,
    };

    final rawGrade = prefs
            .where((p) => p.key == 'profile.grade')
            .firstOrNull
            ?.value
            .trim() ??
        '';
    final rawTrack = prefs
            .where((p) => p.key == 'profile.subject')
            .firstOrNull
            ?.value
            .trim() ??
        '';
    final grade = {'elementary', '7', '8', '9', '10', '11', '12'}.contains(rawGrade)
        ? rawGrade
        : '10';
    final track = rawTrack.isNotEmpty
        ? inferTrackFromText(rawTrack)
        : StudyTrack.tajrobi;

    final allGradeSubjects = curriculumSubjectsFor(
      grade: grade,
      track: track,
      group: _groupFilter,
    );
    var totalAll = 0;
    var doneAll = 0;
    for (final s in allGradeSubjects) {
      final p = syllabusSubjectProgress(s, completedKeys);
      totalAll += p.total;
      doneAll += p.done;
    }
    final overallRatio = totalAll == 0 ? 0.0 : doneAll / totalAll;
    final overallPct = (overallRatio * 100).round();

    final subjects = _query.trim().isEmpty
        ? allGradeSubjects
        : allGradeSubjects.where((s) => s.matches(_query)).toList();
    final selected = _selectedSubjectId == null
        ? null
        : subjects.where((s) => s.id == _selectedSubjectId).firstOrNull;

    final scheme = Theme.of(context).colorScheme;
    final muted = AppColors.mutedOf(context);

    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                children: [
                  if (selected != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () =>
                          setState(() => _selectedSubjectId = null),
                    ),
                  Expanded(
                    child: Text(
                      selected == null
                          ? (english
                                ? 'Books & chapters'
                                : 'مسیر کتاب‌ها و فصل‌ها')
                          : (english ? selected.titleEn : selected.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: selected == null
                  ? ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  Text(
                    english
                        ? 'Track chapter progress by your Iranian curriculum grade.'
                        : 'پیشرفت فصل‌ها و ریزمبحث‌های کتاب درسی بر اساس پایه و رشته شما',
                    style: TextStyle(color: muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 10),
                  // Overall grade progress summary card
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: scheme.primary.withValues(alpha: .28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                english
                                    ? 'Overall progress'
                                    : 'پیشرفت کل کتاب‌ها',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Text(
                              english
                                  ? '$doneAll / $totalAll ($overallPct%)'
                                  : '${faDigits(doneAll)} از ${faDigits(totalAll)} (${faDigits(overallPct)}٪)',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: overallRatio,
                            minHeight: 7,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('syllabus-search'),
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: english
                          ? 'Search books...'
                          : 'جست‌وجوی نام کتاب یا درس...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(english ? 'All' : 'همه دروس'),
                        selected: _groupFilter == null,
                        onSelected: (_) => setState(() => _groupFilter = null),
                      ),
                      ChoiceChip(
                        label: Text(english ? 'Specialized' : 'تخصصی'),
                        selected: _groupFilter == CurriculumGroup.specialized,
                        onSelected: (_) => setState(
                          () => _groupFilter = CurriculumGroup.specialized,
                        ),
                      ),
                      ChoiceChip(
                        label: Text(english ? 'General' : 'عمومی'),
                        selected: _groupFilter == CurriculumGroup.general,
                        onSelected: (_) => setState(
                          () => _groupFilter = CurriculumGroup.general,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final subject in subjects) ...[
                    Builder(
                      builder: (_) {
                        final p = syllabusSubjectProgress(
                          subject,
                          completedKeys,
                        );
                        final pct = (p.ratio * 100).round();
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => setState(
                              () => _selectedSubjectId = subject.id,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: scheme.primary.withValues(
                                        alpha: .14,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      _subjectIcon(subject),
                                      color: scheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          english
                                              ? subject.titleEn
                                              : subject.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          english
                                              ? '${p.done} / ${p.total} subtopics'
                                              : '${faDigits(p.done)} از ${faDigits(p.total)} ریزمبحث',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: muted,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                          child: LinearProgressIndicator(
                                            value: p.ratio,
                                            minHeight: 6,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    english ? '$pct%' : '${faDigits(pct)}٪',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              )
            : _SubjectChaptersView(
                subject: selected,
                completedKeys: completedKeys,
                english: english,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubjectChaptersView extends ConsumerWidget {
  const _SubjectChaptersView({
    required this.subject,
    required this.completedKeys,
    required this.english,
  });

  final CurriculumSubject subject;
  final Set<String> completedKeys;
  final bool english;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chapters = syllabusChaptersFor(subject);
    final db = ref.read(databaseProvider);
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        FilledButton.icon(
          key: const Key('syllabus-start-timer'),
          onPressed: () async {
            await ref.read(studyTimerProvider.notifier).configure(
              mode: 'pomodoro',
              subject: subject.title,
            );
            if (context.mounted) {
              openFeaturePage(context, ref, 'studyTimer');
            }
          },
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(
            english
                ? 'Start study timer for ${subject.titleEn}'
                : 'شروع تایمر برای ${subject.title}',
          ),
        ),
        const SizedBox(height: 12),
        for (final chapter in chapters)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ExpansionTile(
              initiallyExpanded: true,
              title: Text(
                chapter.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              children: [
                for (final sub in chapter.subtopics)
                  Builder(
                    builder: (_) {
                      final key = syllabusSubtopicKey(
                        subject.id,
                        chapter.id,
                        sub.id,
                      );
                      final done = completedKeys.contains(key);
                      return CheckboxListTile(
                        value: done,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: scheme.primary,
                        title: Text(
                          sub.title,
                          style: TextStyle(
                            fontSize: 13,
                            decoration: done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        onChanged: (v) async {
                          await toggleSyllabusSubtopic(
                            db,
                            subtopicKey: key,
                            completed: v == true,
                          );
                        },
                      );
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
