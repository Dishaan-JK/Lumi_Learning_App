import 'dart:convert';
import 'dart:io';

/// A preference with an explicit lifetime and context.
final class UserPreference {
  const UserPreference({
    required this.text,
    required this.scope,
    this.topic,
    this.sessionId,
    this.createdAt,
    this.expiresAt,
  });

  final String text;
  final String scope;
  final String? topic;
  final String? sessionId;
  final String? createdAt;
  final String? expiresAt;

  factory UserPreference.fromJson(Map<String, dynamic> json) {
    final text = json['text'];
    final scope = json['scope'];
    final expiresAt = json['expiresAt'];
    if (text is! String ||
        scope is! String ||
        !const {'conversation', 'topic'}.contains(scope) ||
        expiresAt != null &&
            (expiresAt is! String || DateTime.tryParse(expiresAt) == null) ||
        scope == 'topic' && expiresAt == null) {
      throw const FormatException('Stored preference is invalid.');
    }
    final topic = json['topic'];
    final sessionId = json['sessionId'];
    if (scope == 'topic' &&
            (topic is! String || topic.trim().isEmpty || topic.length > 120) ||
        scope == 'conversation' &&
            (sessionId is! String ||
                !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(sessionId))) {
      throw const FormatException('Stored preference scope is invalid.');
    }
    return UserPreference(
      text: text,
      scope: scope,
      topic: topic as String?,
      sessionId: sessionId as String?,
      createdAt: json['createdAt'] as String?,
      expiresAt: expiresAt as String?,
    );
  }

  Map<String, Object?> toJson() => {
    'text': text,
    'scope': scope,
    if (topic != null) 'topic': topic,
    if (sessionId != null) 'sessionId': sessionId,
    if (createdAt != null) 'createdAt': createdAt,
    if (expiresAt != null) 'expiresAt': expiresAt,
  };

  bool isActiveAt(DateTime now) =>
      expiresAt == null || DateTime.parse(expiresAt!).isAfter(now);
}

/// A local profile of explicit learning and communication preferences.
final class UserProfile {
  UserProfile(this.file);

  static const maxPreferences = 20;
  static const maxPreferenceLength = 180;
  static const maxPreferenceDurationDays = 365;

  final File file;
  final List<UserPreference> _records = [];
  Future<void> _writeQueue = Future<void>.value();

  /// Legacy-compatible list of ongoing profile preferences.
  List<String> get preferences => List.unmodifiable(
    _records
        .where((preference) => preference.scope == 'profile')
        .map((preference) => preference.text),
  );

  /// Active preference records for display in privacy controls.
  List<Map<String, Object?>> get preferenceRecords => _records
      .where((preference) => preference.isActiveAt(DateTime.now().toUtc()))
      .map(
        (preference) => Map<String, Object?>.unmodifiable(preference.toJson()),
      )
      .toList();

  Future<void> load() async {
    if (!await file.exists()) return;
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final records = <UserPreference>[];
    for (final value in json['preferences'] as List<dynamic>? ?? const []) {
      if (value is String) {
        records.add(UserPreference(text: value, scope: 'profile'));
      }
    }
    for (final value
        in json['scopedPreferences'] as List<dynamic>? ?? const []) {
      if (value is Map) {
        try {
          records.add(UserPreference.fromJson(value.cast<String, dynamic>()));
        } on Object {
          // A malformed optional record must not hide valid saved preferences.
        }
      }
    }
    final now = DateTime.now().toUtc();
    _records
      ..clear()
      ..addAll(records.where((preference) => preference.isActiveAt(now)));
  }

  Future<void> reload() async {
    _records.clear();
    await load();
  }

  Future<bool> remember(String preference) =>
      rememberScoped(preference: preference, scope: 'profile');

  Future<bool> rememberScoped({
    required String preference,
    required String scope,
    String? topic,
    String? sessionId,
    int? durationDays,
  }) async {
    final clean = preference.trim();
    if (clean.isEmpty || clean.length > maxPreferenceLength) {
      throw const FormatException('Preference must be 1 to 180 characters.');
    }
    if (!RegExp(
      r'''^(?:I prefer|I learn best|I like|Please|Avoid|Never|Use|Keep|Start|Ask|Show|Give|Explain|Address|Call me|Do not|Don't|Don’t)\b''',
      caseSensitive: false,
    ).hasMatch(clean)) {
      throw const FormatException(
        'Save only a clear learning or communication preference.',
      );
    }
    if (RegExp(
      r'\b(password|api key|access token|secret|credential)\b',
      caseSensitive: false,
    ).hasMatch(clean)) {
      throw const FormatException('Sensitive credentials cannot be saved.');
    }
    if (!const {'profile', 'conversation', 'topic'}.contains(scope)) {
      throw const FormatException('Choose a valid preference scope.');
    }

    final cleanTopic = topic?.trim();
    final cleanSessionId = sessionId?.trim();
    if (scope == 'conversation' &&
        (cleanSessionId == null ||
            !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(cleanSessionId))) {
      throw const FormatException(
        'A conversation preference needs an active conversation.',
      );
    }
    if (scope == 'topic' &&
        (cleanTopic == null || cleanTopic.isEmpty || cleanTopic.length > 120)) {
      throw const FormatException(
        'A topic preference needs a topic up to 120 characters.',
      );
    }
    if (durationDays != null &&
        (durationDays < 1 || durationDays > maxPreferenceDurationDays)) {
      throw const FormatException(
        'Preference duration must be between 1 and 365 days.',
      );
    }
    if (scope == 'profile' && durationDays != null) {
      throw const FormatException(
        'Ongoing profile preferences do not need an expiry.',
      );
    }

    final now = DateTime.now().toUtc();
    final beforeExpiryCleanup = _records.length;
    _records.removeWhere((saved) => !saved.isActiveAt(now));
    if (_records.length != beforeExpiryCleanup) await _persist();
    final expiresInDays = scope == 'topic'
        ? (durationDays ?? 30)
        : durationDays;
    final record = UserPreference(
      text: clean,
      scope: scope,
      topic: scope == 'topic' ? cleanTopic : null,
      sessionId: scope == 'conversation' ? cleanSessionId : null,
      createdAt: now.toIso8601String(),
      expiresAt: expiresInDays == null
          ? null
          : now.add(Duration(days: expiresInDays)).toIso8601String(),
    );
    final existingIndex = _records.indexWhere(
      (saved) =>
          saved.text.toLowerCase() == clean.toLowerCase() &&
          saved.scope == scope &&
          saved.topic?.toLowerCase() == record.topic?.toLowerCase() &&
          saved.sessionId == record.sessionId,
    );
    if (existingIndex >= 0) {
      final existing = _records[existingIndex];
      if (existing.expiresAt == record.expiresAt) return false;
      _records[existingIndex] = record;
      await _persist();
      return true;
    }
    if (_records.length >= maxPreferences) {
      throw const FormatException(
        'The preference list is full; remove one first.',
      );
    }
    _records.add(record);
    await _persist();
    return true;
  }

  /// Returns ongoing, conversation-scoped, and unexpired topic preferences.
  Future<List<UserPreference>> activeFor({
    String? sessionId,
    DateTime? now,
  }) async {
    final current = (now ?? DateTime.now()).toUtc();
    final previousLength = _records.length;
    _records.removeWhere((preference) => !preference.isActiveAt(current));
    if (_records.length != previousLength) await _persist();

    return _records.where((preference) {
      if (preference.scope == 'profile') return true;
      if (preference.scope == 'conversation') {
        return sessionId != null && preference.sessionId == sessionId;
      }
      // Topic relevance is semantic and is decided by the model from the
      // topic label and current goal, not brittle keyword overlap here.
      return preference.scope == 'topic';
    }).toList();
  }

  Future<bool> forget(String preference) async {
    final clean = preference.trim().toLowerCase();
    final before = _records.length;
    _records.removeWhere((saved) => saved.text.toLowerCase() == clean);
    if (_records.length == before) return false;
    await _persist();
    return true;
  }

  Future<void> forgetConversation(String sessionId) async {
    final before = _records.length;
    _records.removeWhere(
      (saved) => saved.scope == 'conversation' && saved.sessionId == sessionId,
    );
    if (_records.length != before) await _persist();
  }

  Future<void> clear() async {
    _records.clear();
    await _persist();
  }

  Future<void> _persist() {
    final write = _writeQueue.catchError((_) {}).then((_) async {
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.tmp');
      final profilePreferences = _records
          .where((preference) => preference.scope == 'profile')
          .map((preference) => preference.text)
          .toList();
      final scopedPreferences = _records
          .where((preference) => preference.scope != 'profile')
          .map((preference) => preference.toJson())
          .toList();
      await temporary.writeAsString(
        jsonEncode({
          'preferences': profilePreferences,
          'scopedPreferences': scopedPreferences,
        }),
      );
      await temporary.rename(file.path);
    });
    _writeQueue = write;
    return write;
  }
}
