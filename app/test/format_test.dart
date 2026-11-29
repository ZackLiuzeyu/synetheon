import 'package:flutter_test/flutter_test.dart';
import 'package:multiagents_app/core/format.dart';
import 'package:multiagents_app/core/i18n.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await I18n.load();
  });
  setUp(() => I18n.lang = 'en');

  test('token counts', () {
    expect(fmtTokens(999), '999');
    expect(fmtTokens(1000), '1.0k');
    expect(fmtTokens(12345), '12.3k');
    expect(fmtTokens(2500000), '2.5M');
  });

  test('dollars: three decimals under \$1, two above', () {
    expect(fmtUsd(0.4204), r'$0.420');
    expect(fmtUsd(12.345), r'$12.35');
  });

  test('bytes', () {
    expect(fmtBytes(512), '512 B');
    expect(fmtBytes(2048), '2.0 KB');
    expect(fmtBytes(5 * 1024 * 1024), '5.0 MB');
    expect(fmtBytes(3 * 1024 * 1024 * 1024), '3.0 GB');
  });

  test('durations pick the two largest units', () {
    expect(fmtDuration(45 * 1000), '45s');
    expect(fmtDuration(125 * 1000), '2m 5s');
    expect(fmtDuration((3 * 3600 + 4 * 60) * 1000), '3h 4m');
    expect(fmtDuration((26 * 3600) * 1000), '26h 0m');
    expect(fmtDuration((3 * 86400 + 5 * 3600) * 1000), '3d 5h');
    expect(fmtDuration(-5000), '0s');
  });

  test('durations in Chinese', () {
    I18n.lang = 'zh';
    expect(fmtDuration(125 * 1000), isNot('2m 5s'));
  });

  test('time since', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(timeSince(0), '');
    expect(timeSince(now - 30 * 1000), '30s ago');
    expect(timeSince(now - 5 * 60 * 1000), '5m ago');
    expect(timeSince(now - 3 * 3600 * 1000), '3h ago');
    expect(timeSince(now - 5 * 86400 * 1000), '5d ago');
  });

  test('reset text', () {
    expect(resetText(null), '');
    expect(resetText(0), '');
    expect(resetText(DateTime.now().millisecondsSinceEpoch - 1000), 'resets now');
    expect(resetText(DateTime.now().millisecondsSinceEpoch + 3600 * 1000), startsWith('resets in '));
  });

  test('paths and names', () {
    expect(truncate('abcdef', 3), 'abc…');
    expect(truncate('abc', 3), 'abc');
    expect(baseName('/a/b/c.txt'), 'c.txt');
    expect(baseName('/a/b/dir/'), 'dir');
    expect(extOf('Paper.DOCX'), 'docx');
    expect(extOf('.zshrc'), '');
    expect(extOf('Makefile'), '');
  });

  test('approval modes and agent types have labels', () {
    for (final m in approvalModes) {
      expect(modeLabel(m.$1), m.$2);
    }
    expect(modeLabel('unknown'), 'unknown');
    expect(agentTypeName('gemini'), contains('antigravity'));
    expect(agentTypeName('claude'), 'claude');
    for (final t in agentTypes) {
      expect(effortOptions.containsKey(t), isTrue, reason: t);
    }
    // Antigravity has no reasoning-effort switch; the settings dialog must not offer one
    expect(effortOptions['gemini'], isEmpty);
    expect(effortOptions['custom'], isEmpty);
    expect(unattendedType('custom'), isTrue);
    expect(unattendedType('claude'), isFalse);
  });

  test('task states have labels', () {
    expect(taskLabel('done_pending_review'), 'in review');
    expect(taskLabel('something_new'), 'something_new');
  });
}
