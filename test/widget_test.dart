import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pokam/data/repository.dart';
import 'package:pokam/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets('Discover opens a plan and joining unlocks the venue', (
    tester,
  ) async {
    final repo = DemoRepository(prefs);
    await tester.pumpWidget(PokamApp(repo: repo, prefs: prefs));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chaya & a little catch-up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chaya & a little catch-up'));
    await tester.pumpAndSettle();
    expect(find.text('Infopark food court, main entrance'), findsNothing);
    await tester.tap(find.text('Join plan'));
    await tester.pumpAndSettle();
    expect(find.text('Infopark food court, main entrance'), findsOneWidget);
  });

  testWidgets('Email sign-up opens the consent step', (tester) async {
    final repo = DemoRepository(prefs, onboarding: true);
    await tester.pumpWidget(PokamApp(repo: repo, prefs: prefs));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Pokam'), findsOneWidget);
    await tester.ensureVisible(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email address'),
      'someone@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'ExamplePass123!',
    );
    await tester.ensureVisible(find.text('Create account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy and consent'), findsOneWidget);
    expect(repo.signedIn, isTrue);
  });

  test('approval plan keeps venue and chat locked while pending', () async {
    final repo = DemoRepository(prefs);
    await repo.run('join', {'plan_id': 'turf'});
    final plan = rows((await repo.run('home'))['plans'])
        .firstWhere((p) => p['id'] == 'turf');
    expect(plan['member_status'], 'requested');
    expect(plan['exact_place'], isNull);
    await expectLater(repo.run('chat', {'plan_id': 'turf'}), throwsStateError);
  });

  test('birthday eligibility uses the India date and never rounds up', () {
    final data = <String, dynamic>{
      'birth_year': 2008,
      'adult': true,
      'name': 'Test',
      'city': 'Kochi',
      'interests': ['chai', 'turf', 'study'],
      'eligibility_date': '2008-12-20',
    };
    expect(
      () => validateProfile(data, now: DateTime.utc(2026, 12, 19, 18, 29)),
      throwsStateError,
    );
    validateProfile(data, now: DateTime.utc(2026, 12, 19, 18, 30));
    data['eligibility_date'] = '2007-12-20';
    expect(
      () => validateProfile(data, now: DateTime.utc(2026, 12, 20)),
      throwsStateError,
    );
  });

  test(
    'withdrawal releases a seat and revokes chat on repeated requests',
    () async {
      final repo = DemoRepository(prefs);
      final args = {'plan_id': 'chai'};
      await repo.run('join', args);
      await repo.run('withdraw', args);
      await repo.run('withdraw', args);
      final plan = rows((await repo.run('home'))['plans'])
          .firstWhere((p) => p['id'] == 'chai');
      expect(plan['joined'], 2);
      expect(plan['exact_place'], isNull);
      await expectLater(repo.run('chat', args), throwsStateError);
    },
  );

  test('profile age gate rejects an underage birth year', () {
    expect(
      () => validateProfile({
        'birth_year': DateTime.now().year - 17,
        'adult': true,
        'name': 'Dev',
        'city': 'Kochi',
        'interests': ['chai', 'turf', 'study'],
      }),
      throwsStateError,
    );
  });
}
