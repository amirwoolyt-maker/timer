import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class NoteChecklistItem {
  const NoteChecklistItem({
    required this.id,
    required this.text,
    this.done = false,
  });

  final String id;
  final String text;
  final bool done;

  NoteChecklistItem copyWith({String? text, bool? done}) => NoteChecklistItem(
    id: id,
    text: text ?? this.text,
    done: done ?? this.done,
  );

  Map<String, dynamic> toMap() => {'id': id, 'text': text, 'done': done};

  factory NoteChecklistItem.fromMap(Map<String, dynamic> map) =>
      NoteChecklistItem(
        id: '${map['id'] ?? ''}',
        text: '${map['text'] ?? ''}',
        done: map['done'] == true,
      );
}

class NoteColorPreset {
  const NoteColorPreset({
    required this.id,
    required this.label,
    required this.labelEn,
    required this.darkTint,
    required this.lightTint,
    required this.accent,
  });

  final String id;
  final String label;
  final String labelEn;
  final Color darkTint;
  final Color lightTint;
  final Color accent;
}

const noteColorPresets = <NoteColorPreset>[
  NoteColorPreset(
    id: 'default',
    label: 'پیش‌فرض',
    labelEn: 'Default',
    darkTint: Colors.transparent,
    lightTint: Colors.transparent,
    accent: Color(0xFF10B981),
  ),
  NoteColorPreset(
    id: 'mint',
    label: 'نعنایی',
    labelEn: 'Mint',
    darkTint: Color(0x2810B981),
    lightTint: Color(0x2410B981),
    accent: Color(0xFF0F766E),
  ),
  NoteColorPreset(
    id: 'lavender',
    label: 'بنفش',
    labelEn: 'Lavender',
    darkTint: Color(0x2DA78BFA),
    lightTint: Color(0x267C3AED),
    accent: Color(0xFF7C3AED),
  ),
  NoteColorPreset(
    id: 'amber',
    label: 'طلایی',
    labelEn: 'Gold',
    darkTint: Color(0x2DF5B942),
    lightTint: Color(0x28D97706),
    accent: Color(0xFFD97706),
  ),
  NoteColorPreset(
    id: 'rose',
    label: 'صورتی',
    labelEn: 'Rose',
    darkTint: Color(0x2DFB7185),
    lightTint: Color(0x24E11D48),
    accent: Color(0xFFE11D48),
  ),
  NoteColorPreset(
    id: 'sky',
    label: 'آبی',
    labelEn: 'Sky',
    darkTint: Color(0x2D38BDF8),
    lightTint: Color(0x240284C7),
    accent: Color(0xFF0284C7),
  ),
];

NoteColorPreset noteColorById(String id) => noteColorPresets.firstWhere(
  (p) => p.id == id,
  orElse: () => noteColorPresets.first,
);

const noteTags = <({String id, String fa, String en, IconData icon})>[
  (id: 'general', fa: 'عمومی', en: 'General', icon: Icons.menu_book_rounded),
  (id: 'specialized', fa: 'تخصصی', en: 'Specialized', icon: Icons.science_rounded),
  (id: 'formula', fa: 'فرمول', en: 'Formula', icon: Icons.functions_rounded),
  (id: 'important', fa: 'مهم', en: 'Important', icon: Icons.star_rounded),
  (id: 'personal', fa: 'شخصی', en: 'Personal', icon: Icons.person_outline_rounded),
];

const noteTemplates = <
  ({String id, String fa, String en, String title, String body, String tag, List<String> checklist})
>[
  (
    id: 'summary',
    fa: 'خلاصه درس',
    en: 'Lesson summary',
    title: 'خلاصه فصل ',
    body: '• ایده اصلی:\n• مفاهیم کلیدی:\n• جمع‌بندی سریع:',
    tag: 'specialized',
    checklist: ['خواندن کتاب درسی', 'مرور نکات کلیدی', 'حل ۱۰ تست آموزشی'],
  ),
  (
    id: 'formula',
    fa: 'فرمول و نکته',
    en: 'Formulas',
    title: 'فرمول‌های مهم ',
    body: '★ فرمول ۱:\n★ فرمول ۲:\n❓ شرط استفاده / تله تستی:',
    tag: 'formula',
    checklist: ['حفظ کردن روابط', 'حل ۲ مثال عددی'],
  ),
  (
    id: 'exam',
    fa: 'چک‌لیست امتحان',
    en: 'Exam checklist',
    title: 'آمادگی امتحان ',
    body: 'تاریخ و مباحث مهم امتحان را اینجا بنویس:',
    tag: 'important',
    checklist: ['مرور جزوه', 'حل نمونه سؤال نهایی', 'رفع اشکال‌ها', 'خواب کافی شب قبل'],
  ),
  (
    id: 'mistakes',
    fa: 'تست‌های غلط',
    en: 'Wrong tests',
    title: 'تحلیل غلط‌ها ',
    body: '• دلیل غلط زدن (بی‌دقتی / نبلدی / زمان):\n• نکته اصلاحی:',
    tag: 'important',
    checklist: ['بررسی پاسخ‌نامه تشریحی', 'مرور دوباره فردا'],
  ),
];

class NoteMeta {
  const NoteMeta({
    this.colorId = 'default',
    this.tag = '',
    this.fontScale = 1.0,
    this.checklist = const [],
    this.imagePaths = const [],
  });

  final String colorId;
  final String tag;
  final double fontScale;
  final List<NoteChecklistItem> checklist;
  final List<String> imagePaths;

  NoteMeta copyWith({
    String? colorId,
    String? tag,
    double? fontScale,
    List<NoteChecklistItem>? checklist,
    List<String>? imagePaths,
  }) => NoteMeta(
    colorId: colorId ?? this.colorId,
    tag: tag ?? this.tag,
    fontScale: fontScale ?? this.fontScale,
    checklist: checklist ?? this.checklist,
    imagePaths: imagePaths ?? this.imagePaths,
  );

  String toJson() => jsonEncode({
    'colorId': colorId,
    'tag': tag,
    'fontScale': fontScale,
    'checklist': checklist.map((e) => e.toMap()).toList(),
    'imagePaths': imagePaths,
  });

  factory NoteMeta.fromJson(String? raw) {
    if (raw == null || raw.isEmpty) return const NoteMeta();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final list = (map['checklist'] as List?) ?? const [];
      final imgs = (map['imagePaths'] as List?) ?? const [];
      return NoteMeta(
        colorId: '${map['colorId'] ?? 'default'}',
        tag: '${map['tag'] ?? ''}',
        fontScale: ((map['fontScale'] as num?)?.toDouble() ?? 1.0).clamp(0.85, 1.35),
        checklist: list
            .whereType<Map>()
            .map((m) => NoteChecklistItem.fromMap(Map<String, dynamic>.from(m)))
            .toList(),
        imagePaths: imgs.map((e) => '$e').where((p) => p.isNotEmpty).toList(),
      );
    } catch (_) {
      return const NoteMeta();
    }
  }
}
