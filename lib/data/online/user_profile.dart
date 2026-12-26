import '../../core/utils/profanity_filter.dart';

const educationGrades = <String, String>{
  'elementary': 'ابتدایی',
  '7': 'هفتم',
  '8': 'هشتم',
  '9': 'نهم',
  '10': 'دهم',
  '11': 'یازدهم',
  '12': 'دوازدهم',
  'student': 'دانشجو',
  'graduate': 'فارغ‌التحصیل',
};

const highSchoolTracks = <String, String>{
  'علوم تجربی': 'Experimental Sciences',
  'ریاضی و فیزیک': 'Mathematics & Physics',
  'علوم انسانی': 'Humanities',
  'فنی‌وحرفه‌ای و هنر': 'Vocational & Arts',
};

const universityMajorSuggestions = <String>[
  'پزشکی',
  'دندانپزشکی',
  'داروسازی',
  'مهندسی کامپیوتر',
  'علوم کامپیوتر',
  'مهندسی برق',
  'مهندسی مکانیک',
  'مهندسی عمران',
  'معماری',
  'حقوق',
  'روان‌شناسی',
  'مدیریت',
  'حسابداری',
  'اقتصاد',
  'زبان انگلیسی',
  'هنر و گرافیک',
];

bool gradeRequiresTrackOrMajor(String grade) =>
    const {'10', '11', '12', 'student', 'graduate'}.contains(grade);

bool gradeHasNoTrack(String grade) => grade == 'elementary';

bool gradeIsUniversity(String grade) =>
    grade == 'student' || grade == 'graduate';

String educationGradeLabel(String key, {bool english = false}) {
  if (!english) return educationGrades[key] ?? key;
  return switch (key) {
    'elementary' => 'Elementary (grades 1–6)',
    '7' => 'Grade 7',
    '8' => 'Grade 8',
    '9' => 'Grade 9',
    '10' => 'Grade 10',
    '11' => 'Grade 11',
    '12' => 'Grade 12',
    'student' => 'University',
    'graduate' => 'Graduate / Konkoor',
    _ => key,
  };
}

const profileAvatars = <String, ({String emoji, String label})>{
  'fox': (emoji: '🦊', label: 'روباه'),
  'cat': (emoji: '🐱', label: 'گربه'),
  'rabbit': (emoji: '🐰', label: 'خرگوش'),
  'panda': (emoji: '🐼', label: 'پاندا'),
  'owl': (emoji: '🦉', label: 'جغد'),
  'butterfly': (emoji: '🦋', label: 'پروانه'),
  'flower': (emoji: '🌸', label: 'شکوفه'),
  'moon': (emoji: '🌙', label: 'ماه'),
  'planet': (emoji: '🪐', label: 'سیاره'),
  'robot': (emoji: '🤖', label: 'ربات'),
  'unicorn': (emoji: '🦄', label: 'تک‌شاخ'),
  'cherry': (emoji: '🍒', label: 'گیلاس'),
};

/// Minimum days required between edits to locked profile fields (age, grade, gender, track/major).
const kProfileLockDays = 30;

/// Private account preferences; only the masked display name is copied to public posts.
class UserProfile {
  const UserProfile({
    this.name = '',
    this.age,
    this.grade = '',
    this.gender = '',
    this.avatar = '',
    this.subject = '',
    this.photoPath = '',
    this.lockedFieldsUpdatedAt,
  });

  final String name, grade, gender, avatar, subject, photoPath;
  final int? age;
  final DateTime? lockedFieldsUpdatedAt;

  String get safeName => maskProfanity(name.trim());
  String get safeSubject => maskProfanity(subject.trim());
  bool get isFemale => gender == 'female';
  bool get isMale => gender == 'male';

  int remainingLockDays([DateTime? now]) {
    final updated = lockedFieldsUpdatedAt;
    if (updated == null) return 0;
    final ref = now ?? DateTime.now();
    final elapsed = ref.difference(updated).inDays;
    if (elapsed >= kProfileLockDays) return 0;
    return (kProfileLockDays - elapsed).clamp(0, kProfileLockDays);
  }

  bool canEditLockedFields([DateTime? now]) => remainingLockDays(now) == 0;

  bool get _hasValidSubject {
    if (gradeHasNoTrack(grade)) return true;
    if (gradeRequiresTrackOrMajor(grade)) {
      return subject.trim().isNotEmpty && subject.trim().length <= 60;
    }
    return subject.trim().length <= 60;
  }

  bool get complete =>
      name.trim().isNotEmpty &&
      name.trim().length <= 60 &&
      age != null &&
      age! >= 6 &&
      age! <= 100 &&
      educationGrades.containsKey(grade) &&
      const ['female', 'male', 'unspecified'].contains(gender) &&
      (profileAvatars.containsKey(avatar) || photoPath.trim().isNotEmpty) &&
      _hasValidSubject;

  factory UserProfile.fromMap(
    Map<dynamic, dynamic> values, {
    String name = '',
  }) => UserProfile(
    name: '${values['name'] ?? name}',
    age: int.tryParse('${values['age'] ?? ''}'),
    grade: '${values['grade'] ?? ''}',
    gender: '${values['gender'] ?? ''}',
    avatar: '${values['avatar'] ?? ''}',
    subject: '${values['subject'] ?? ''}',
    photoPath: '${values['photoPath'] ?? ''}',
    lockedFieldsUpdatedAt: DateTime.tryParse(
      '${values['lockedFieldsUpdatedAt'] ?? ''}',
    ),
  );

  Map<String, dynamic> toMap() => {
    'name': safeName,
    'age': age,
    'grade': grade,
    'gender': gender,
    'avatar': avatar,
    'subject': gradeHasNoTrack(grade) ? '' : safeSubject,
    if (photoPath.trim().isNotEmpty) 'photoPath': photoPath.trim(),
    if (lockedFieldsUpdatedAt != null)
      'lockedFieldsUpdatedAt': lockedFieldsUpdatedAt!.toIso8601String(),
  };
}
