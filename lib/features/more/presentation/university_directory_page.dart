part of '../../feature_pages.dart';

class UniversityDirectoryPage extends ConsumerStatefulWidget {
  const UniversityDirectoryPage({super.key});
  @override
  ConsumerState<UniversityDirectoryPage> createState() =>
      _UniversityDirectoryPageState();
}

class _UniversityDirectoryPageState
    extends ConsumerState<UniversityDirectoryPage> {
  String _query = '';
  bool _favoritesOnly = false;

  Set<String> _favoriteIds(List<Map<String, dynamic>> favorites) => {
    for (final favorite in favorites)
      if (favorite['id'] is String)
        favorite['id'] as String
      else if (legacyUniversityFavorites[favorite['rank']] != null)
        legacyUniversityFavorites[favorite['rank']]!,
  };

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final favoriteIds = _favoriteIds(_toolRecords(ref, 'tools.universities'));
    final rows = iranUniversities
        .where(
          (university) =>
              university.matches(_query) &&
              (!_favoritesOnly || favoriteIds.contains(university.id)),
        )
        .toList();
    final primary = Theme.of(context).colorScheme.primary;
    final red = AppColors.redOf(context);
    final muted = AppColors.mutedOf(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return _ToolLoading(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ToolHeading(
                    english ? '100 universities in Iran' : '۱۰۰ دانشگاه ایران',
                    english
                        ? 'EduRank 2026 overall ranking • updated March 15, 2026. Based on research, non-academic prominence and alumni influence. This is not an official admissions or subject ranking.'
                        : 'رتبه‌بندی کلی EduRank سال ۲۰۲۶؛ به‌روزرسانی ۱۵ مارس ۲۰۲۶. بر پایهٔ پژوهش، شناخته‌شدن خارج از دانشگاه و اثرگذاری دانش‌آموختگان؛ این ترتیب، رتبه‌بندی رسمی پذیرش یا رشتهٔ خاص نیست.',
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            _toolOpenUrl(context, universityRankingSource),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: Text(
                          english ? 'Ranking source' : 'منبع رتبه‌بندی',
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            _toolOpenUrl(context, universityRankingMethodology),
                        icon: const Icon(Icons.info_outline, size: 16),
                        label: Text(english ? 'Methodology' : 'معیار رتبه‌بندی'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('university-search'),
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      hintText: english
                          ? 'University, city or field'
                          : 'نام فارسی یا انگلیسی، شهر یا حوزه',
                      prefixIcon: const Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AnimatedCapsule(
                        key: const Key('university-favorites'),
                        label: english ? 'Favorites' : 'علاقه‌مندی‌ها',
                        icon: _favoritesOnly
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        badgeText: english
                            ? '${favoriteIds.length}'
                            : faDigits(favoriteIds.length),
                        selected: _favoritesOnly,
                        accentColor: red,
                        compact: true,
                        onTap: () =>
                            setState(() => _favoritesOnly = !_favoritesOnly),
                      ),
                      Text(
                        english
                            ? '${rows.length} of 100 universities'
                            : '${faDigits(rows.length)} دانشگاه از ۱۰۰',
                        key: const Key('university-count'),
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
          if (rows.isEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 28 + bottomInset),
              sliver: SliverToBoxAdapter(
                child: Text(
                  english
                      ? (_favoritesOnly
                            ? 'No favorites match this search.'
                            : 'No university found.')
                      : (_favoritesOnly
                            ? 'علاقه‌مندی مطابق جست‌وجو پیدا نشد.'
                            : 'دانشگاهی پیدا نشد.'),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 28 + bottomInset),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final university = rows[index];
                  final selected = favoriteIds.contains(university.id);
                  return _ToolPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: .13),
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color: primary.withValues(alpha: .28),
                                ),
                              ),
                              child: Text(
                                english
                                    ? '${university.rank}'
                                    : faDigits(university.rank),
                                style: TextStyle(
                                  color: primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                english
                                    ? university.englishName
                                    : university.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              key: ValueKey(
                                'university-favorite-${university.id}',
                              ),
                              tooltip: english ? 'Favorite' : 'علاقه‌مندی',
                              onPressed: () async {
                                final next = {...favoriteIds};
                                selected
                                    ? next.remove(university.id)
                                    : next.add(university.id);
                                await _saveToolRecords(
                                  ref,
                                  'tools.universities',
                                  [
                                    for (final id in next) {'id': id},
                                  ],
                                );
                              },
                              icon: AnimatedScale(
                                scale: selected && !reduceMotion ? 1.18 : 1.0,
                                duration: reduceMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                curve: Curves.easeOutBack,
                                child: Icon(
                                  selected
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  color: red,
                                  size: 22,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          children: [
                            MiniCapsuleBadge(
                              label: university.city,
                              color: primary,
                              icon: Icons.location_on_outlined,
                            ),
                            MiniCapsuleBadge(
                              label: university.category,
                              color: muted,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                english
                                    ? 'Iran rank #${university.rank} · EduRank 2026'
                                    : 'رتبهٔ ${faDigits(university.rank)} ایران در EduRank ۲۰۲۶',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.6,
                                  color: muted,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () =>
                                  _toolOpenUrl(context, university.sourceUrl),
                              icon: const Icon(Icons.open_in_new, size: 15),
                              label: Text(
                                english
                                    ? 'Details in source'
                                    : 'جزئیات در منبع',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
