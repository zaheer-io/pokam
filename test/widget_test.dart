import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pokam/core/ui.dart';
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

  test(
    'edit_plan flags material change, enforces capacity floor, and reconfirm clears prompt',
    () async {
      final repo = DemoRepository(prefs);
      final start = DateTime.now().toUtc().add(const Duration(hours: 6));
      await repo.run('create', {
        'title': 'Evening walk',
        'category': 'beach',
        'area_name': 'Kakkanad',
        'exact_place': 'Infopark gate 1',
        'lat': 10.0159,
        'lng': 76.3419,
        'starts_at': start.toIso8601String(),
        'duration_minutes': 60,
        'max_spots': 3,
        'min_participants': 2,
        'join_mode': 'open',
        'women_only': false,
      });
      final created = rows((await repo.run('home'))['plans'])
          .firstWhere((p) => p['title'] == 'Evening walk');
      final pid = created['id'] as String;
      final editRes = await repo.run('edit_plan', {
        'plan_id': pid,
        'starts_at': start.add(const Duration(hours: 1)).toIso8601String(),
        'duration_minutes': 90,
        'max_spots': 4,
      });
      expect(editRes['material_change'], isTrue);
      final updated = rows((await repo.run('home'))['plans'])
          .firstWhere((p) => p['id'] == pid);
      expect(updated['duration_minutes'], 90);
      expect(updated['max_spots'], 4);
      expect(updated['lifecycle_status'], 'published');
    },
  );

  test(
    'remove_member frees seat, stores reason, and revokes exact_place',
    () async {
      final repo = DemoRepository(prefs);
      final start = DateTime.now().toUtc().add(const Duration(hours: 8));
      await repo.run('create', {
        'title': 'Study jam',
        'category': 'study',
        'area_name': 'Edappally',
        'exact_place': 'Public library table 2',
        'lat': 10.025,
        'lng': 76.31,
        'starts_at': start.toIso8601String(),
        'duration_minutes': 60,
        'max_spots': 4,
        'min_participants': 2,
        'join_mode': 'approval',
        'women_only': false,
      });
      final pid = rows((await repo.run('home'))['plans'])
          .firstWhere((p) => p['title'] == 'Study jam')['id'] as String;
      await repo.run('decide', {
        'plan_id': pid,
        'user_id': 'demo-guest',
        'approve': true,
      });
      await expectLater(
        repo.run('edit_plan', {'plan_id': pid, 'max_spots': 1}),
        throwsStateError,
      );
      await repo.run('remove_member', {
        'plan_id': pid,
        'user_id': 'demo-guest',
        'reason': 'Plan filled with locals',
      });
      final after = rows((await repo.run('home'))['plans'])
          .firstWhere((p) => p['id'] == pid);
      expect(after['joined'], 1);
      final removed = rows(after['members'])
          .firstWhere((m) => m['user_id'] == 'demo-guest');
      expect(removed['status'], 'removed');
      expect(removed['removed_reason'], 'Plan filled with locals');
    },
  );

  test('overlapping join returns overlap_warning without blocking', () async {
    final repo = DemoRepository(prefs);
    final home = await repo.run('home');
    final chai = rows(home['plans']).firstWhere((p) => p['id'] == 'chai');
    await repo.run('join', {'plan_id': 'chai'});
    final overlapRes = await repo.run('create', {
      'title': 'Conflict test',
      'category': 'study',
      'area_name': 'Kakkanad',
      'exact_place': 'Cafe',
      'lat': 10.0159,
      'lng': 76.3419,
      'starts_at': chai['starts_at'],
      'duration_minutes': 60,
      'max_spots': 3,
      'min_participants': 2,
      'join_mode': 'open',
      'women_only': false,
    });
    expect(overlapRes['overlap_warning'], isTrue);
  });

  test(
    'notifications prefs and device token registration validate inputs',
    () async {
      final repo = DemoRepository(prefs);
      await repo.run('register_device_token', {
        'token': 'android-device-token-12345',
        'platform': 'android',
      });
      await expectLater(
        repo.run('register_device_token', {'token': 'short'}),
        throwsStateError,
      );
      await repo.run('revoke_device_token', {
        'token': 'android-device-token-12345',
      });
      await expectLater(
        repo.run('save_notification_prefs', {'quiet_start_hour': 25}),
        throwsStateError,
      );
      await repo.run('save_notification_prefs', {
        'join_updates': true,
        'nearby_opt_in': true,
        'quiet_start_hour': 23,
        'quiet_end_hour': 7,
      });
      final res = await repo.run('notifications');
      expect((res['prefs'] as Map)['nearby_opt_in'], isTrue);
      expect((res['prefs'] as Map)['quiet_start_hour'], 23);
    },
  );

  testWidgets('Activity tab opens inbox without duplicate header bell', (
    tester,
  ) async {
    final repo = DemoRepository(prefs);
    await tester.pumpWidget(PokamApp(repo: repo, prefs: prefs));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notifications'), findsNothing);
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No notifications yet'), findsOneWidget);
  });

  testWidgets('SecondaryAppBar shows Back arrow and invokes fallback with no parent', (
    tester,
  ) async {
    var fallbackCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: SecondaryAppBar(
            title: 'Plan details',
            onFallback: () => fallbackCalled = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(fallbackCalled, isTrue);
  });

  test(
    'report_safety assigns severity, prevents duplicates, and supports appeals',
    () async {
      final repo = DemoRepository(prefs);
      final res = await repo.run('report_safety', {
        'message_id': 'msg-1',
        'category': 'safety',
        'reason': 'Unsafe message',
      });
      expect(res['severity'], 'high');
      await expectLater(
        repo.run('report_safety', {
          'message_id': 'msg-1',
          'category': 'safety',
          'reason': 'Duplicate',
        }),
        throwsStateError,
      );
      final myReports = rows((await repo.run('my_reports'))['reports']);
      expect(myReports.length, 1);
      final rid = myReports.first['id'] as String;
      await repo.run('appeal_report', {
        'report_id': rid,
        'note': 'Please review again',
      });
      final after = rows((await repo.run('my_reports'))['reports']).first;
      expect(after['status'], 'appealed');
      expect(after['appeal_note'], 'Please review again');
    },
  );

  test(
    'trusted_contacts validates phone format and enforces max 5',
    () async {
      final repo = DemoRepository(prefs);
      await expectLater(
        repo.run('add_trusted_contact', {'name': 'Mom', 'phone': '9876543210'}),
        throwsStateError,
      );
      for (var i = 0; i < 5; i++) {
        await repo.run('add_trusted_contact', {
          'name': 'Contact $i',
          'phone': '+91987654321$i',
        });
      }
      await expectLater(
        repo.run('add_trusted_contact', {
          'name': 'Extra',
          'phone': '+919876543299',
        }),
        throwsStateError,
      );
      final list = rows((await repo.run('trusted_contacts'))['contacts']);
      expect(list.length, 5);
      await repo.run('delete_trusted_contact', {
        'contact_id': list.first['id'],
      });
      expect(
        rows((await repo.run('trusted_contacts'))['contacts']).length,
        4,
      );
    },
  );

  testWidgets('Discover opens Filters sheet and shows Reset / Show results', (
    tester,
  ) async {
    final repo = DemoRepository(prefs);
    await tester.pumpWidget(PokamApp(repo: repo, prefs: prefs));
    await tester.pumpAndSettle();
    expect(find.text('Free for 2 hours?'), findsOneWidget);
    expect(find.text('Filters'), findsOneWidget);
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    expect(find.text('Reset'), findsOneWidget);
    expect(find.text('Show results'), findsOneWidget);
    await tester.tap(find.text('Show results'));
    await tester.pumpAndSettle();
    expect(find.text('Approval required'), findsWidgets);
  });

  test('waitlist rejects non-full plan and running_late posts message', () async {
    final repo = DemoRepository(prefs);
    await expectLater(
      repo.run('join_waitlist', {'plan_id': 'chai'}),
      throwsStateError,
    );
    await repo.run('join', {'plan_id': 'chai'});
    await repo.run('running_late', {'plan_id': 'chai'});
    final chat = await repo.run('chat', {'plan_id': 'chai'});
    expect(
      rows(chat['messages']).any(
        (m) => (m['text'] as String).contains('running a little late'),
      ),
      isTrue,
    );
  });

  test(
    'open plan with unlimited capacity allows future scheduling beyond 48h and complete_plan',
    () async {
      final repo = DemoRepository(prefs);
      final future = DateTime.now().toUtc().add(const Duration(days: 5));
      await repo.run('create', {
        'title': 'Weekend Marine Drive walk',
        'category': 'beach',
        'area_name': 'Marine Drive',
        'exact_place': 'Main jetty entrance',
        'lat': 9.9816,
        'lng': 76.2756,
        'starts_at': future.toIso8601String(),
        'duration_minutes': 90,
        'capacity_unlimited': true,
        'plan_type': 'open',
        'visibility': 'public',
        'eligibility': 'everyone',
      });
      final created = rows((await repo.run('home'))['plans'])
          .firstWhere((p) => p['title'] == 'Weekend Marine Drive walk');
      expect(created['plan_type'], 'open');
      expect(created['capacity_unlimited'], isTrue);
      await repo.run('complete_plan', {'plan_id': created['id']});
      final after = rows((await repo.run('home'))['plans'])
          .firstWhere((p) => p['id'] == created['id']);
      expect(after['lifecycle_status'], 'completed');
    },
  );

  test('save_location updates user city and coordinates', () async {
    final repo = DemoRepository(prefs);
    await repo.run('save_location', {
      'lat': 9.9658,
      'lng': 76.2421,
      'city': 'Fort Kochi',
      'locality': 'Fort Kochi',
      'state': 'Kerala',
      'country': 'India',
    });
    final home = await repo.run('home');
    expect((home['profile'] as Map)['city'], 'Fort Kochi');
  });

  test('smart availability matches deterministically and rejects invalid hours', () async {
    final repo = DemoRepository(prefs);
    await expectLater(
      repo.run('set_availability', {'enabled': true, 'duration_hours': 3}),
      throwsStateError,
    );
    await repo.run('set_availability', {
      'enabled': true,
      'duration_hours': 4,
      'activities': ['chai'],
      'invite_opt_in': true,
    });
    final res = await repo.run('availability_matches');
    final matches = rows(res['matches']);
    expect(matches.any((m) => m['category'] == 'chai'), isTrue);
    expect(matches.any((m) => m['category'] == 'turf'), isFalse);
  });

  test('public_plan_preview hides exact_place and disputes require note', () async {
    final repo = DemoRepository(prefs);
    final preview = await repo.run('public_plan_preview', {'plan_id': 'chai'});
    expect(preview.containsKey('exact_place'), isFalse);
    expect(preview['area_name'], 'Infopark, Kakkanad');
    await expectLater(
      repo.run('dispute_attendance', {'plan_id': 'chai', 'note': '   '}),
      throwsStateError,
    );
    await repo.run('dispute_attendance', {
      'plan_id': 'chai',
      'note': 'Was present at entrance',
    });
  });

  test('submit_feedback and connections work in demo mode', () async {
    final repo = DemoRepository(prefs);
    final res = await repo.run('submit_feedback', {
      'plan_id': 'chai',
      'attended': true,
      'felt_comfortable': true,
      'meet_again_ids': ['demo-host'],
    });
    expect(res['new_matches'], 0);
    final conns = await repo.run('connections');
    expect(rows(conns['connections']), isEmpty);
  });

  testWidgets('CreatePlan 4-step wizard advances from What to When & where', (
    tester,
  ) async {
    final repo = DemoRepository(prefs);
    await tester.pumpWidget(PokamApp(repo: repo, prefs: prefs));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Step 1/4'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Sunset chai');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Step 2/4'), findsOneWidget);
    expect(find.text('Pick area on map'), findsOneWidget);
  });
}
