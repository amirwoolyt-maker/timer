// ignore_for_file: deprecated_member_use
import 'package:drift/drift.dart' hide Column;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_scenes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/scene_scaffold.dart';
import '../../data/online/online_backend.dart';
import '../../data/repositories/providers.dart';
import 'account_page.dart';
import 'profile_avatar.dart';

/// Shared, authenticated spaces. Personal SQLite data is never uploaded silently.
class CloudHubPage extends ConsumerStatefulWidget {
  const CloudHubPage({this.mode = 'posts', this.parentId, super.key});
  final String mode;
  final String? parentId;
  @override
  ConsumerState<CloudHubPage> createState() => _CloudHubPageState();
}

class _SignedOutCommunityCard extends StatelessWidget {
  const _SignedOutCommunityCard({
    required this.english,
    required this.onSignIn,
  });

  final bool english;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = AppColors.mutedOf(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
        child: Container(
          key: const Key('community-signed-out-card'),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: (theme.bottomSheetTheme.backgroundColor ?? scheme.surface)
                .withValues(alpha: .9),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: scheme.primary.withValues(alpha: .28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: .16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.groups_rounded,
                    size: 30,
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                english ? 'Rahyar Community' : 'جمع همراهان راهیار',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                english
                    ? 'Sign in to join study rooms, leaderboards, and discussion groups.'
                    : 'برای پیوستن به اتاق‌های مطالعه، جدول برترین‌ها و گفت‌وگو با هم‌مسیرها وارد حساب شو.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: muted, height: 1.55),
              ),
              const SizedBox(height: 16),
              _benefit(
                scheme.primary,
                Icons.emoji_events_outlined,
                english ? 'Weekly Top-10 subject leaderboards' : 'رقابت هفتگی ۱۰ نفر برتر هر درس',
              ),
              const SizedBox(height: 8),
              _benefit(
                scheme.primary,
                Icons.meeting_room_outlined,
                english ? 'Focus rooms & peer accountability' : 'اتاق‌های مطالعه و همراهی روزانه',
              ),
              const SizedBox(height: 8),
              _benefit(
                scheme.primary,
                Icons.cloud_done_outlined,
                english ? 'Automatic cloud backup across devices' : 'پشتیبان‌گیری خودکار اطلاعات در فضای ابری',
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const Key('community-sign-in-cta'),
                onPressed: onSignIn,
                icon: const Icon(Icons.login_rounded, size: 18),
                label: Text(
                  english ? 'Sign in or create account' : 'ورود یا ساخت حساب',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _benefit(Color color, IconData icon, String text) => Row(
    children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 8),
      Expanded(
        child: Text(text, style: const TextStyle(fontSize: 12.5)),
      ),
    ],
  );
}

class _CloudHubPageState extends ConsumerState<CloudHubPage> {
  final _body = TextEditingController();
  bool _busy = false;
  String? _error;
  String _group = 'general';
  String? get _parent =>
      widget.parentId ?? (widget.mode == 'messages' ? _group : '');
  CloudFeed get _feed => (collection: widget.mode, parentId: _parent);
  String get _title {
    final english = ref.read(languageProvider);
    return switch (widget.mode) {
      'messages' => english ? 'Discussion forum' : 'تالار گفت‌وگو',
      'rooms' => english ? 'Shared rooms' : 'اتاق‌های مشترک',
      'scores' => english ? 'Study league' : 'مطالعهٔ همراهان',
      'comments' => english ? 'Replies & likes' : 'پاسخ‌ها و پسندها',
      _ => english ? 'Community' : 'همراهان آنلاین',
    };
  }
  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _act(
    Future<void> Function(OnlineBackend, CloudUser) action,
  ) async {
    if (_busy) return;
    final backend = ref.read(onlineBackendProvider),
        user = ref.read(cloudUserProvider).asData?.value;
    if (backend == null || user == null || user.isOffline) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(backend, user);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = onlineError(error, english: ref.read(languageProvider)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final text = _body.text.trim();
    if (text.isEmpty) return;
    await _act((backend, user) async {
      await backend.write(widget.mode, user, text, parentId: _parent ?? '');
      if (mounted) _body.clear();
    });
  }

  Future<void> _shareScore() => _act((backend, user) async {
    final db = ref.read(databaseProvider);
    final start = DateTime.now().subtract(const Duration(days: 7));
    final sessions = await (db.select(
      db.studySessions,
    )..where((s) => s.startedAt.isBiggerOrEqualValue(start))).get();
    final minutes = sessions
        .fold<int>(0, (sum, session) => sum + session.durationMinutes)
        .clamp(0, 10080);
    if (minutes == 0) {
      if (mounted) {
        final english = ref.read(languageProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              english
                  ? 'Record a study session first to share your score.'
                  : 'ابتدا یک جلسهٔ مطالعه ثبت کن تا زمانت به اشتراک گذاشته شود.',
            ),
          ),
        );
      }
      return;
    }
    await backend.write('scores', user, '$minutes', id: user.id);
  });
  void _open(String mode, {String? parentId, String? title}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SceneScaffold(
            title: title ?? _title,
            body: CloudHubPage(mode: mode, parentId: parentId),
          ),
        ),
      );
  Widget _accountButton(bool english) => OutlinedButton.icon(
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SceneScaffold(
          title: english ? 'Account' : 'حساب کاربری',
          body: const AccountPage(),
        ),
      ),
    ),
    icon: const Icon(Icons.person_outline),
    label: Text(
      english ? 'Account & email sign-in' : 'حساب و ورود ایمیلی',
    ),
  );
  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    if (ref.watch(onlineBackendProvider) == null) {
      return const OnlineSetupNotice();
    }
    return ref
        .watch(cloudUserProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(onlineError(error, english: english)),
                  TextButton(
                    onPressed: () => ref.invalidate(cloudUserProvider),
                    child: Text(english ? 'Try again' : 'تلاش دوباره'),
                  ),
                  _accountButton(english),
                ],
              ),
            ),
          ),
          data: (user) {
            if (user == null) {
              return _SignedOutCommunityCard(
                english: english,
                onSignIn: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SceneScaffold(
                      title: english ? 'Account' : 'حساب کاربری',
                      body: const AccountPage(),
                    ),
                  ),
                ),
              );
            }
            final isOffline = user.isOffline;
            final rows = ref.watch(cloudFeedProvider(_feed));
            return RefreshIndicator(
              onRefresh: () async {
                if (isOffline) {
                  ref.invalidate(cloudUserProvider);
                  return;
                }
                ref.invalidate(cloudFeedProvider(_feed));
                try {
                  await ref.read(cloudFeedProvider(_feed).future);
                } catch (error) {
                  if (mounted) {
                    setState(
                      () => _error = onlineError(error, english: english),
                    );
                  }
                }
              },
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  40 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(
                        colors: ref
                            .watch(appSceneProvider)
                            .heroGradient(
                              Theme.of(context).brightness == Brightness.dark,
                            ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.hub_outlined,
                          size: 30,
                          color: Colors.white,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 23,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.mode == 'scores'
                              ? (english
                                    ? 'Shared 7-day self-reported study minutes'
                                    : 'مقایسهٔ خوداظهاری زمان مطالعه در ۷ روز اخیر')
                              : (english
                                    ? 'Shared authenticated community space'
                                    : 'فضای مشترک کاربران واردشده'),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .90),
                            height: 1.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isOffline) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Icon(
                              Icons.wifi_off_rounded,
                              color: AppColors.amberOf(context),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                english
                                    ? 'You are offline. Reconnect to read or post in the shared space.'
                                    : 'در حال حاضر آفلاین هستی. برای خواندن یا ارسال در فضای مشترک، به اینترنت وصل شو.',
                                style: const TextStyle(fontSize: 12, height: 1.6),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  ref.invalidate(cloudUserProvider),
                              child: Text(
                                english ? 'Retry connection' : 'تلاش مجدد اتصال',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (widget.mode == 'posts')
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          label: Text(
                            english ? 'Discussion forum' : 'تالار گفت‌وگو',
                          ),
                          avatar: const Icon(Icons.forum_outlined, size: 18),
                          onPressed: () => _open(
                            'messages',
                            title: english
                                ? 'Discussion forum'
                                : 'تالار گفت‌وگو',
                          ),
                        ),
                        ActionChip(
                          label: Text(english ? 'Rooms' : 'اتاق‌ها'),
                          avatar: const Icon(Icons.groups_outlined, size: 18),
                          onPressed: () => _open(
                            'rooms',
                            title: english ? 'Study rooms' : 'اتاق‌های مطالعه',
                          ),
                        ),
                        ActionChip(
                          label: Text(
                            english ? 'Study league' : 'مطالعهٔ همراهان',
                          ),
                          avatar: const Icon(
                            Icons.emoji_events_outlined,
                            size: 18,
                          ),
                          onPressed: () => _open(
                            'scores',
                            title: english ? 'Study league' : 'مطالعهٔ همراهان',
                          ),
                        ),
                      ],
                    ),
                  if (widget.mode == 'messages' && widget.parentId == null)
                    DropdownButtonFormField<String>(
                      menuMaxHeight: 300,
                      initialValue: _group,
                      decoration: InputDecoration(
                        labelText: english ? 'Group' : 'گروه مشترک',
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'general',
                          child: Text(english ? 'General' : 'عمومی'),
                        ),
                        DropdownMenuItem(
                          value: 'math',
                          child: Text(english ? 'Mathematics' : 'ریاضی'),
                        ),
                        DropdownMenuItem(
                          value: 'science',
                          child: Text(english ? 'Experimental Sciences' : 'تجربی'),
                        ),
                        DropdownMenuItem(
                          value: 'humanities',
                          child: Text(english ? 'Humanities' : 'انسانی'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _group = value;
                            _error = null;
                          });
                        }
                      },
                    ),
                  if (widget.mode == 'comments' && widget.parentId != null)
                    _likes(user),
                  if (widget.mode == 'messages' && widget.parentId != null)
                    _members(user),
                  const SizedBox(height: 12),
                  if (widget.mode == 'scores') ...[
                    Text(
                      english
                          ? 'Optionally share your 7-day study minutes. Numbers are self-reported.'
                          : 'اشتراک‌گذاری اختیاری مجموع دقیقه‌های هفت روز اخیر. این اعداد خوداظهاری‌اند و رتبه‌بندی رسمی یا ضدتقلب نیستند.',
                      style: const TextStyle(height: 1.9),
                    ),
                    FilledButton.icon(
                      onPressed: _busy || isOffline ? null : _shareScore,
                      icon: const Icon(Icons.publish),
                      label: Text(
                        english
                            ? 'Publish / update my study time'
                            : 'انتشار / به‌روزرسانی زمان مطالعهٔ من',
                      ),
                    ),
                  ] else ...[
                    TextField(
                      key: const Key('cloud-compose'),
                      controller: _body,
                      enabled: !_busy && !isOffline,
                      minLines: 2,
                      maxLines: 5,
                      maxLength: widget.mode == 'rooms' ? 200 : 2000,
                      scrollPadding: const EdgeInsets.only(bottom: 110),
                      decoration: InputDecoration(
                        labelText: widget.mode == 'rooms'
                            ? (english ? 'Room name & topic' : 'نام و موضوع اتاق')
                            : widget.mode == 'posts'
                            ? (english
                                  ? 'Share your study experience'
                                  : 'تجربهٔ مطالعه‌ات را به اشتراک بگذار')
                            : (english ? 'Your message' : 'پیام تو'),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      key: const Key('cloud-send'),
                      onPressed: _busy || isOffline ? null : _send,
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: Text(
                        widget.mode == 'rooms'
                            ? (english ? 'Create shared room' : 'ساخت اتاق مشترک')
                            : (english ? 'Send online' : 'ارسال آنلاین'),
                      ),
                    ),
                  ],
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        _error!,
                        style: TextStyle(color: AppColors.redOf(context)),
                      ),
                    ),
                  const SizedBox(height: 18),
                  if (!isOffline)
                    rows.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, _) => Column(
                        children: [
                          Text(onlineError(error, english: english)),
                          TextButton(
                            onPressed: () =>
                                ref.invalidate(cloudFeedProvider(_feed)),
                            child: Text(
                              english ? 'Reload' : 'بارگذاری دوباره',
                            ),
                          ),
                        ],
                      ),
                      data: (entries) {
                        if (entries.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.all(26),
                            child: Text(
                              english
                                  ? 'Nothing posted yet. Be the first!'
                                  : 'هنوز چیزی منتشر نشده؛ اولین نفر باش.',
                              textAlign: TextAlign.center,
                            ),
                          );
                        }
                        final sorted = [...entries];
                        if (widget.mode == 'scores') {
                          sorted.sort(
                            (a, b) => (int.tryParse(b.body) ?? 0).compareTo(
                              int.tryParse(a.body) ?? 0,
                            ),
                          );
                        }
                        return Column(
                          children: sorted
                              .map((entry) => _entry(entry, user))
                              .toList(),
                        );
                      },
                    ),
                  const SizedBox(height: 16),
                  _accountButton(english),
                ],
              ),
            );
          },
        );
  }

  String _avatarForEntry(CloudEntry entry, CloudUser currentUser) {
    if (entry.ownerId == currentUser.id &&
        profileAvatars.containsKey(currentUser.profile.avatar)) {
      return currentUser.profile.avatar;
    }
    if (entry.ownerId.isEmpty) return '';
    final keys = profileAvatars.keys.toList();
    return keys[entry.ownerId.hashCode.abs() % keys.length];
  }

  Widget _entry(CloudEntry entry, CloudUser user) {
    final english = ref.watch(languageProvider);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ProfileAvatar(
                  avatar: _avatarForEntry(entry, user),
                  radius: 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    entry.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (entry.ownerId == user.id)
                  IconButton(
                    tooltip: english ? 'Delete my post' : 'حذف مورد من',
                    onPressed: _busy || user.isOffline
                        ? null
                        : () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(
                                  english
                                      ? 'Delete this item?'
                                      : 'این مورد حذف شود؟',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: Text(english ? 'Cancel' : 'انصراف'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: Text(english ? 'Delete' : 'حذف'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true && mounted) {
                              await _act(
                                (backend, _) =>
                                    backend.remove(widget.mode, entry.id),
                              );
                            }
                          },
                    icon: const Icon(Icons.delete_outline, size: 19),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SelectableText(
              widget.mode == 'scores'
                  ? (english
                        ? '${entry.body} study minutes in the last 7 days'
                        : '${faDigits(entry.body)} دقیقه مطالعه در هفت روز اخیر')
                  : entry.body,
              scrollPhysics: const NeverScrollableScrollPhysics(),
              style: const TextStyle(height: 1.9),
            ),
            const SizedBox(height: 6),
            Text(
              english
                  ? '${entry.createdAt.toLocal().year}/${entry.createdAt.toLocal().month}/${entry.createdAt.toLocal().day}'
                  : formatJalali(entry.createdAt.toLocal()),
              style: TextStyle(fontSize: 11, color: AppColors.mutedOf(context)),
            ),
            if (widget.mode == 'posts')
              TextButton.icon(
                onPressed: () => _open(
                  'comments',
                  parentId: entry.id,
                  title: english ? 'Post replies' : 'گفت‌وگوی پست',
                ),
                icon: const Icon(Icons.chat_bubble_outline, size: 17),
                label: Text(english ? 'Replies & likes' : 'پاسخ و پسندها'),
              ),
            if (widget.mode == 'rooms')
              FilledButton.icon(
                onPressed: _busy || user.isOffline
                    ? null
                    : () async {
                        await _act(
                          (backend, user) => backend.write(
                            'members',
                            user,
                            '',
                            parentId: entry.id,
                            id: const Uuid().v5(
                              Namespace.oid.value,
                              '${user.id}:${entry.id}',
                            ),
                          ),
                        );
                        if (mounted && _error == null) {
                          _open(
                            'messages',
                            parentId: entry.id,
                            title: entry.body,
                          );
                        }
                      },
                icon: const Icon(Icons.login),
                label: Text(
                  english
                      ? 'Join & open room chat'
                      : 'عضویت و ورود به گفت‌وگوی اتاق',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _likes(CloudUser user) {
    final english = ref.watch(languageProvider);
    final feed = (collection: 'likes', parentId: widget.parentId);
    final likes = ref.watch(cloudFeedProvider(feed)).asData?.value ?? [];
    final mine = likes.where((entry) => entry.ownerId == user.id).firstOrNull;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _busy || user.isOffline
              ? null
              : () => _act(
                  (backend, user) => mine != null
                      ? backend.remove('likes', mine.id)
                      : backend.write(
                          'likes',
                          user,
                          '',
                          parentId: widget.parentId!,
                          id: const Uuid().v5(
                            Namespace.oid.value,
                            '${user.id}:${widget.parentId}',
                          ),
                        ),
                ),
          icon: Icon(
            mine == null ? Icons.favorite_border : Icons.favorite,
            color: AppColors.redOf(context),
          ),
          label: Text(
            mine == null
                ? (english ? 'Like' : 'پسندیدن')
                : (english ? 'Unlike' : 'لغو پسند'),
          ),
        ),
        Text(
          english ? '${likes.length} likes' : '${faDigits(likes.length)} پسند',
        ),
      ],
    );
  }

  Widget _members(CloudUser user) {
    final english = ref.watch(languageProvider);
    final feed = (collection: 'members', parentId: widget.parentId);
    return ref
        .watch(cloudFeedProvider(feed))
        .when(
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => Text(onlineError(error, english: english)),
          data: (members) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                english
                    ? 'Members: ${members.map((m) => m.name).join(', ')}'
                    : 'اعضای ثبت‌شده: ${members.map((m) => m.name).join('، ')}',
                style: const TextStyle(fontSize: 12, height: 1.8),
              ),
              Text(
                english
                    ? 'Membership does not indicate live online presence.'
                    : 'عضویت به معنی حضور آنلاین در همین لحظه نیست.',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.mutedOf(context),
                ),
              ),
              TextButton(
                onPressed: _busy || user.isOffline
                    ? null
                    : () async {
                        await _act(
                          (backend, user) => backend.remove(
                            'members',
                            const Uuid().v5(
                              Namespace.oid.value,
                              '${user.id}:${widget.parentId}',
                            ),
                          ),
                        );
                        if (mounted && _error == null) Navigator.pop(context);
                      },
                child: Text(
                  english ? 'Leave room' : 'لغو عضویت و خروج از اتاق',
                ),
              ),
            ],
          ),
        );
  }
}
