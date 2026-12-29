import 'iran_curriculum.dart';

class SyllabusSubtopic {
  const SyllabusSubtopic({
    required this.id,
    required this.title,
  });

  final String id;
  final String title;
}

class SyllabusChapter {
  const SyllabusChapter({
    required this.id,
    required this.title,
    required this.subtopics,
  });

  final String id;
  final String title;
  final List<SyllabusSubtopic> subtopics;
}

/// Pre-loaded textbook chapter trees for Iranian curriculum subjects.
/// Keys match `CurriculumSubject.id` in `iran_curriculum.dart`.
const Map<String, List<SyllabusChapter>> _explicitSyllabus = {
  // ===== دهم تجربی =====
  'taj-10-bio': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: دنیای زنده',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'زیست‌شناسی چیست؟'),
        SyllabusSubtopic(id: 's2', title: 'گستره حیات و مولکول‌های زیستی'),
        SyllabusSubtopic(id: 's3', title: 'یاخته و بافت در بدن انسان'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: گوارش و جذب مواد',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'ساختار و عملکرد لوله گوارش'),
        SyllabusSubtopic(id: 's2', title: 'جذب مواد و تنظیم فعالیت دستگاه گوارش'),
      ],
    ),
    SyllabusChapter(
      id: 'c3',
      title: 'فصل ۳: تبادلات گازی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'سازوکار دستگاه تنفس در انسان'),
        SyllabusSubtopic(id: 's2', title: 'تهویه ششی و تنوع تبادلات گازی'),
      ],
    ),
    SyllabusChapter(
      id: 'c4',
      title: 'فصل ۴: گردش مواد در بدن',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'قلب و رگ‌ها'),
        SyllabusSubtopic(id: 's2', title: 'خون و تنوع گردش مواد'),
      ],
    ),
  ],
  'taj-10-chem': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: کیهان زادگاه الفبای هستی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'عناصر و جرم اتمی میانگین'),
        SyllabusSubtopic(id: 's2', title: 'طیف نشری خطی و آرایش الکترونی'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: ردپای گازها در زندگی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'هواکره و ساختار لوویس'),
        SyllabusSubtopic(id: 's2', title: 'استوکیومتری و رفتار گازها'),
      ],
    ),
    SyllabusChapter(
      id: 'c3',
      title: 'فصل ۳: آب، آهنگ زندگی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'محلول‌ها و غلظت مولی'),
        SyllabusSubtopic(id: 's2', title: 'نیروهای بین مولکولی'),
      ],
    ),
  ],
  'taj-10-phys': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: فیزیک و اندازه‌گیری',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'کمیت‌ها و یکاهای SI'),
        SyllabusSubtopic(id: 's2', title: 'چگالی و دقت اندازه‌گیری'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: ویژگی‌های فیزیکی مواد',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'فشار در شاره‌ها و قانون پاسکال'),
        SyllabusSubtopic(id: 's2', title: 'کشش سطحی و اصل برنولی'),
      ],
    ),
    SyllabusChapter(
      id: 'c3',
      title: 'فصل ۳: کار، انرژی و توان',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'انرژی جنبشی و پتانسیل'),
        SyllabusSubtopic(id: 's2', title: 'پایستگی انرژی و توان'),
      ],
    ),
  ],
  'taj-10-math': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: مجموعه، الگو و دنباله',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'مجموعه‌های متناهی و نامتناهی'),
        SyllabusSubtopic(id: 's2', title: 'دنباله حسابی و هندسی'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: مثلثات',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'نسبت‌های مثلثاتی زوایا'),
        SyllabusSubtopic(id: 's2', title: 'دایره مثلثاتی و روابط'),
      ],
    ),
    SyllabusChapter(
      id: 'c3',
      title: 'فصل ۳: توان‌های گویا و عبارت‌های جبری',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'ریشه nام و توان گویا'),
        SyllabusSubtopic(id: 's2', title: 'اتحادها و تجزیه'),
      ],
    ),
  ],

  // ===== دوازدهم تجربی =====
  'taj-12-bio': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: مولکول‌های اطلاعاتی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'نوکلئیک اسیدها و همانندسازی دنا'),
        SyllabusSubtopic(id: 's2', title: 'پروتئین‌ها و آنزیم‌ها'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: جریان اطلاعات در یاخته',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'رونویسی و ترجمه'),
        SyllabusSubtopic(id: 's2', title: 'تنظیم بیان ژن'),
      ],
    ),
    SyllabusChapter(
      id: 'c3',
      title: 'فصل ۳: انتقال اطلاعات در نسل‌ها',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'مفاهیم پایه و قوانین مندل'),
        SyllabusSubtopic(id: 's2', title: 'بیماری‌های ژنتیکی'),
      ],
    ),
  ],
  'taj-12-phys': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: حرکت بر خط راست',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'سرعت و شتاب متوسط و لحظه‌ای'),
        SyllabusSubtopic(id: 's2', title: 'نمودارهای مکان-زمان و سرعت-زمان'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: دینامیک و حرکت دایره‌ای',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'قوانین نیوتون و اصطکاک'),
        SyllabusSubtopic(id: 's2', title: 'گرانش و نیروی مرکزگرا'),
      ],
    ),
    SyllabusChapter(
      id: 'c3',
      title: 'فصل ۳: نوسان و امواج',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'حرکت هماهنگ ساده'),
        SyllabusSubtopic(id: 's2', title: 'موج‌های مکانیکی و الکترومغناطیسی'),
      ],
    ),
  ],

  // ===== دهم و دوازدهم ریاضی =====
  'riy-10-geom': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: ترسیم‌های هندسی و استدلال',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'ترسیم‌های پایه هندسی'),
        SyllabusSubtopic(id: 's2', title: 'اصول استدلال و اثبات'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: قضیه تالس و تشابه',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'قضیه تالس و تعمیم آن'),
        SyllabusSubtopic(id: 's2', title: 'تشابه مثلث‌ها و کاربردها'),
      ],
    ),
  ],
  'riy-12-calc': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: تابع و مثلثات',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'اعمال روی توابع و تابع وارون'),
        SyllabusSubtopic(id: 's2', title: 'معادلات مثلثاتی'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: حد و پیوستگی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'حد در بی‌نهایت و مجانب‌ها'),
        SyllabusSubtopic(id: 's2', title: 'پیوستگی روی بازه'),
      ],
    ),
    SyllabusChapter(
      id: 'c3',
      title: 'فصل ۳: مشتق و کاربردها',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'قواعد مشتق‌گیری'),
        SyllabusSubtopic(id: 's2', title: 'بهینه‌سازی و رسم نمودار'),
      ],
    ),
  ],

  // ===== علوم انسانی =====
  'ens-10-logic': [
    SyllabusChapter(
      id: 'c1',
      title: 'درس ۱ تا ۳: مبانی منطق و مفهوم',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'منطق چیست؟'),
        SyllabusSubtopic(id: 's2', title: 'لفظ و معنا و اقسام دلالت'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'درس ۴ تا ۷: تعریف و قضایا',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'اقسام تعریف و شرایط آن'),
        SyllabusSubtopic(id: 's2', title: 'قضیه حملی و شرطی'),
      ],
    ),
  ],
  'ens-12-fonoon': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: تاریخ ادبیات و سبک‌شناسی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'دوره بازگشت ادبی و بیداری'),
        SyllabusSubtopic(id: 's2', title: 'ادبیات معاصر و نیمایی'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: عروض و آرایه‌های ادبی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'پایه‌های آوایی همسان و دوری'),
        SyllabusSubtopic(id: 's2', title: 'استعاره، کنایه و ایهام'),
      ],
    ),
  ],

  // ===== دروس عمومی مشترک =====
  'g10-farsi': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: ستایش و ادبیات تعلیمی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'معنی و مفهوم ابیات'),
        SyllabusSubtopic(id: 's2', title: 'قلمرو زبانی و ادبی'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: ادبیات حماسی و غنایی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'تحلیل متون حماسی'),
        SyllabusSubtopic(id: 's2', title: 'آرایه‌ها و واژگان مهم'),
      ],
    ),
  ],
  'g10-english': [
    SyllabusChapter(
      id: 'c1',
      title: 'Lesson 1: Saving Nature',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'Vocabulary & Reading'),
        SyllabusSubtopic(id: 's2', title: 'Grammar: Future tense'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'Lesson 2: Wonders of Creation',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'Vocabulary & Reading'),
        SyllabusSubtopic(id: 's2', title: 'Grammar: Adjectives'),
      ],
    ),
  ],
  'g9-math': [
    SyllabusChapter(
      id: 'c1',
      title: 'فصل ۱: مجموعه‌ها',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'معرفی مجموعه و زیرمجموعه'),
        SyllabusSubtopic(id: 's2', title: 'اجتماع، اشتراک و تفاضل'),
      ],
    ),
    SyllabusChapter(
      id: 'c2',
      title: 'فصل ۲: عددهای حقیقی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'عددهای گویا و گنگ'),
        SyllabusSubtopic(id: 's2', title: 'قدر مطلق و محاسبات تقریبی'),
      ],
    ),
  ],
};

/// Returns the syllabus chapters for a [CurriculumSubject].
/// Subjects without an explicit textbook map get a clean 3-stage study tree
/// so every book in the catalog supports tracking immediately.
List<SyllabusChapter> syllabusChaptersFor(CurriculumSubject subject) {
  final explicit = _explicitSyllabus[subject.id];
  if (explicit != null) return explicit;
  return const [
    SyllabusChapter(
      id: 'part1',
      title: 'بخش اول: مبانی و درس‌نامه',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'مطالعه درس‌نامه و نکات کلیدی'),
        SyllabusSubtopic(id: 's2', title: 'حل تمرین‌های کتاب درسی'),
      ],
    ),
    SyllabusChapter(
      id: 'part2',
      title: 'بخش دوم: تثبیت و تست‌زنی',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'تست آموزشی و تحلیل پاسخ'),
        SyllabusSubtopic(id: 's2', title: 'تست زمان‌دار و جمع‌بندی'),
      ],
    ),
    SyllabusChapter(
      id: 'part3',
      title: 'بخش سوم: مرور و امتحان',
      subtopics: [
        SyllabusSubtopic(id: 's1', title: 'مرور خلاصه‌نویسی و فرمول‌ها'),
        SyllabusSubtopic(id: 's2', title: 'آزمون شبیه‌ساز'),
      ],
    ),
  ];
}

String syllabusSubtopicKey(
  String subjectId,
  String chapterId,
  String subtopicId,
) => '$subjectId:$chapterId:$subtopicId';

({int done, int total, double ratio}) syllabusSubjectProgress(
  CurriculumSubject subject,
  Set<String> completedKeys,
) {
  var total = 0;
  var done = 0;
  for (final ch in syllabusChaptersFor(subject)) {
    for (final st in ch.subtopics) {
      total++;
      if (completedKeys.contains(syllabusSubtopicKey(subject.id, ch.id, st.id))) {
        done++;
      }
    }
  }
  return (done: done, total: total, ratio: total == 0 ? 0 : done / total);
}

({CurriculumSubject subject, SyllabusChapter chapter, SyllabusSubtopic subtopic})?
nextUncompletedSubtopic({
  required String grade,
  required StudyTrack track,
  required Set<String> completedKeys,
}) {
  final subjects = curriculumSubjectsFor(grade: grade, track: track);
  for (final subject in subjects) {
    for (final chapter in syllabusChaptersFor(subject)) {
      for (final subtopic in chapter.subtopics) {
        final key = syllabusSubtopicKey(subject.id, chapter.id, subtopic.id);
        if (!completedKeys.contains(key)) {
          return (subject: subject, chapter: chapter, subtopic: subtopic);
        }
      }
    }
  }
  return null;
}
