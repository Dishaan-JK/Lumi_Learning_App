import 'dart:convert';
import 'dart:io';

/// Persistent course documents use the same widget schema as the course player.
final class Courses {
  Courses(this.file);
  final File file;
  final List<Map<String, dynamic>> _items = [];
  Future<void> _queue = Future.value();

  List<Map<String, dynamic>> list() => List.unmodifiable(_items);
  Future<void> reload() async {
    _items.clear();
    if (await file.exists()) {
      final rows = jsonDecode(await file.readAsString()) as List;
      _items.addAll(rows.map((row) => validate(Map<String, dynamic>.from(row as Map), stored: true)));
    }
  }

  static Map<String, dynamic> validate(Map<String, dynamic> course, {bool stored = false}) {
    String field(Map item, String name, int max) {
      final value = item[name];
      if (value is! String || value.trim().isEmpty || value.length > max) {
        throw FormatException('Course $name must be between 1 and $max characters.');
      }
      return value.trim();
    }
    final title = field(course, 'title', 120);
    final description = field(course, 'description', 1000);
    final pages = course['pages'];
    if (pages is! List || pages.isEmpty || pages.length > 30) throw const FormatException('A course needs 1 to 30 pages.');
    final cleanPages = <Map<String, dynamic>>[];
    for (final rawPage in pages) {
      if (rawPage is! Map) throw const FormatException('Invalid course page.');
      final widgets = rawPage['widgets'];
      if (widgets is! List || widgets.length > 20) throw const FormatException('Each lesson can have up to 20 widgets.');
      final cleanWidgets = <Map<String, dynamic>>[];
      for (final raw in widgets) {
        if (raw is! Map) throw const FormatException('Invalid course widget.');
        final type = field(raw, 'type', 30);
        if (!const {'text', 'callout', 'reflection', 'quiz'}.contains(type)) throw const FormatException('Unsupported course widget.');
        final normalized = Map<dynamic, dynamic>.from(raw);
        normalized['content'] ??= raw['markdown'] ?? raw['question'];
        final widget = <String, dynamic>{'type': type, 'title': field(raw, 'title', 120), 'content': field(normalized, 'content', 6000)};
        if (type == 'quiz') {
          final options = raw['options'];
          final answer = raw['answerIndex'];
          if (options is! List || options.length < 2 || options.length > 6 || options.any((v) => v is! String || v.trim().isEmpty || v.length > 300) || answer is! int || answer < 0 || answer >= options.length) throw const FormatException('Quiz needs 2 to 6 options and a valid answerIndex.');
          widget['options'] = options;
          widget['answerIndex'] = answer;
          widget['explanation'] = field(raw, 'explanation', 2000);
        }
        cleanWidgets.add(widget);
      }
      final minutes = rawPage['estimatedMinutes'];
      if (minutes != null && (minutes is! int || minutes < 1 || minutes > 600)) throw const FormatException('Estimated duration must be between 1 and 600 minutes.');
      cleanPages.add({'title': field(rawPage, 'title', 120), 'widgets': cleanWidgets, if (minutes != null) 'estimatedMinutes': minutes, if (rawPage['summary'] is String) 'summary': (rawPage['summary'] as String).trim()});
    }
    return {'id': stored ? field(course, 'id', 128) : DateTime.now().microsecondsSinceEpoch.toRadixString(36), 'title': title, 'description': description, 'pages': cleanPages, 'createdAt': stored ? field(course, 'createdAt', 60) : DateTime.now().toUtc().toIso8601String()};
  }
  Future<Map<String, dynamic>> create(Map<String, dynamic> input) async {
    final course = validate(input);
    final pages = course['pages'] as List;
    if (pages.any((page) => page['estimatedMinutes'] == null)) {
      throw const FormatException('Add an estimated duration in minutes to every lesson.');
    }
    if (pages.any((page) => (page['widgets'] as List).isNotEmpty)) {
      throw const FormatException('Create the complete outline first with empty widgets. Build one lesson separately.');
    }
    _items.insert(0, course);
    await _persist();
    return course;
  }

  Future<Map<String, dynamic>> buildLesson(String id, int pageIndex, List<dynamic> widgets) async {
    final index = _items.indexWhere((item) => item['id'] == id);
    if (index < 0) throw const FormatException('Course not found.');
    final current = _items[index];
    final pages = (current['pages'] as List).map((page) => Map<String, dynamic>.from(page as Map)).toList();
    if (pageIndex < 0 || pageIndex >= pages.length) throw const FormatException('Lesson does not exist.');
    if (pages[pageIndex]['widgets'] is! List || (pages[pageIndex]['widgets'] as List).isNotEmpty) throw const FormatException('Lesson already exists.');
    if (pages.take(pageIndex).any((page) => (page['widgets'] as List).isEmpty)) throw const FormatException('Build earlier lessons first.');
    if (widgets.isEmpty) throw const FormatException('A lesson needs at least one widget.');
    pages[pageIndex]['widgets'] = widgets;
    final updated = validate({...current, 'pages': pages}, stored: true);
    _items[index] = updated;
    await _persist();
    return updated;
  }

  Future<void> _persist() async {
    final write = _queue.catchError((_) {}).then((_) async {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(_items));
      await tmp.rename(file.path);
    });
    _queue = write;
    await write;
  }
}
