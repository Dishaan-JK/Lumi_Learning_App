import 'dart:io';
import '../lib/backend/courses.dart';

Future<void> main() async {
  final directory = await Directory.systemTemp.createTemp('lumi-course-check-');
  try {
    final store = Courses(File('${directory.path}/courses.json'));
    final outline = await store.create({'title': 'Fractions', 'description': 'A foundation', 'pages': [
      {'title': 'Parts', 'summary': 'Equal parts', 'estimatedMinutes': 15, 'widgets': []},
      {'title': 'Adding', 'summary': 'Same denominators', 'estimatedMinutes': 20, 'widgets': []},
    ]});
    final id = outline['id'] as String;
    final widget = [{'type': 'text', 'title': 'Pizza slices', 'content': 'One slice of four equal slices is one quarter.'}];
    try { await store.buildLesson(id, 1, widget); throw StateError('Out of order lesson accepted'); } on FormatException { /* expected */ }
    await store.buildLesson(id, 0, widget);
    try { await store.buildLesson(id, 0, widget); throw StateError('Duplicate lesson accepted'); } on FormatException { /* expected */ }
    final reloaded = Courses(File('${directory.path}/courses.json'));
    await reloaded.reload();
    final pages = reloaded.list().single['pages'] as List;
    if ((pages[0]['widgets'] as List).length != 1 || (pages[1]['widgets'] as List).isNotEmpty || pages[1]['estimatedMinutes'] != 20) throw StateError('Outline or lesson did not persist');
    final legacy = Courses.validate({'id': 'legacy', 'createdAt': '2026-01-01', 'title': 'Old', 'description': 'Old course', 'pages': [{'title': 'Lesson', 'widgets': widget}]}, stored: true);
    if ((legacy['pages'] as List).length != 1) throw StateError('Legacy course failed to load');
    stdout.writeln('Course outline, lesson ordering, persistence and legacy loading passed.');
  } finally { await directory.delete(recursive: true); }
}
