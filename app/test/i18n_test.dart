import 'package:flutter_test/flutter_test.dart';
import 'package:multiagents_app/core/i18n.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await I18n.load();
    I18n.lang = 'zh';
  });

  test('static strings and placeholders', () {
    expect(tr('Session: {id}', {'id': 'x'}), '会话：x');
    expect(tr('project sandbox on'), '项目沙盒：开');
  });

  test('server text with nested known phrases', () {
    expect(tr('Outside the project · Write /etc/x'), startsWith('越界 · '));
    expect(tr('Waiting for approval · Outside the project · Read /etc/hosts'), startsWith('等待批准 · 越界 · '));
  });

  test('Antigravity quota labels', () {
    expect(tr('Gemini models · Weekly'), startsWith('Gemini 模型 · '));
    expect(tr('Claude and GPT models · 5-hour window'), startsWith('Claude 与 GPT 模型 · '));
  });

  test('unknown text stays as it is', () {
    expect(tr('something brand new'), 'something brand new');
  });

  test('send-back role presets are translated, and stay English in English', () {
    expect(tr('Reviewer (peer review)'), 'Reviewer（审稿专家）');
    I18n.lang = 'en';
    expect(tr('Reviewer (peer review)'), 'Reviewer (peer review)');
    I18n.lang = 'zh';
  });
}
