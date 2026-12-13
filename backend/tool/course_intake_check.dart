import '../lib/backend/agent_workspace_actions.dart';

Map<String, dynamic> message(String role, String text) => {'role': role, 'content': [{'text': text}]};
void main() {
  final initial = [message('user', 'Create a course about algebra')];
  if (hasCourseIntakeReply(initial)) throw StateError('Initial request bypassed intake');
  final unrelated = [message('user', 'What time is it?'), message('model', 'What time zone?'), message('user', 'Create a course about algebra')];
  if (hasCourseIntakeReply(unrelated)) throw StateError('Unrelated question bypassed intake');
  final asked = [...initial, message('model', 'Which parts do you want to learn? What is your prior experience and how many hours per week?')];
  if (hasCourseIntakeReply(asked)) throw StateError('Questions without an answer bypassed intake');
  if (!hasCourseIntakeReply([...asked, message('user', 'Equations, beginner, two hours weekly')])) throw StateError('Answered intake rejected');
  print('Course intake gate passed.');
}
