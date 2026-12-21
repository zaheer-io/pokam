import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef PokamData = Map<String, dynamic>;

List<PokamData> rows(Object? value) => (value as List? ?? [])
    .map((row) => Map<String, dynamic>.from(row as Map))
    .toList();

const kakkanadLat = 10.0159;
const kakkanadLng = 76.3419;

abstract class PokamRepository {
  bool get demo;
  bool get signedIn;
  String get userId;
  String? get phone;
  Future<void> sendPhoneCode(String number, {bool link = false});
  Future<void> verifyPhoneCode(String number, String code, {bool link = false});
  Future<void> signOut();
  Future<PokamData> run(String action, [PokamData data = const {}]);
  Future<void> uploadPhoto(XFile file);
  Future<void> erase();
}

class SupabaseRepository implements PokamRepository {
  SupabaseRepository(this.client);
  final SupabaseClient client;
  @override
  bool get demo => false;
  @override
  bool get signedIn => client.auth.currentSession != null;
  @override
  String get userId => client.auth.currentUser?.id ?? '';

  @override
  String? get phone => client.auth.currentUser?.phone;

  @override
  Future<void> sendPhoneCode(String number, {bool link = false}) async {
    if (link) {
      await client.auth.updateUser(UserAttributes(phone: number));
    } else {
      await client.auth.signInWithOtp(phone: number, shouldCreateUser: true);
    }
  }

  @override
  Future<void> verifyPhoneCode(
    String number,
    String code, {
    bool link = false,
  }) async {
    await client.auth.verifyOTP(
      phone: number,
      token: code,
      type: link ? OtpType.phoneChange : OtpType.sms,
    );
  }

  @override
  Future<void> signOut() => client.auth.signOut();
  @override
  Future<PokamData> run(String action, [PokamData data = const {}]) async =>
      PokamData.from(
        await client.rpc('pokam', params: {'action': action, 'data': data})
            as Map,
      );

  @override
  Future<void> uploadPhoto(XFile file) async {
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 4 * 1024 * 1024) {
      throw StateError('Choose a photo under 4 MB.');
    }
    final response = await client.functions.invoke(
      'account',
      body: {'action': 'photo', 'photo': base64Encode(bytes)},
    );
    if (response.status != 200) throw StateError('Photo upload failed.');
  }

  Future<PokamData> moderate({
    String action = 'queue',
    String? target,
    bool enabled = true,
  }) async => PokamData.from(
    await client.rpc(
      'pokam_moderate',
      params: {'action': action, 'target': target, 'enabled': enabled},
    ) as Map,
  );

  Future<PokamData> moderateV2({
    String action = 'queue',
    String? target,
    bool enabled = true,
    String? note,
  }) async => PokamData.from(
    await client.rpc(
      'pokam_moderate_v2',
      params: {
        'action': action,
        'target': target,
        'enabled': enabled,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    ) as Map,
  );

  Future<PokamData> opsHealth() async =>
      PokamData.from(await client.rpc('pokam_ops_health') as Map);

  Future<String?> photoUrl() async {
    final response = await client.functions.invoke(
      'account',
      body: {'action': 'photo_url'},
    );
    return (response.data as Map?)?['url'] as String?;
  }

  @override
  Future<void> erase() async {
    final response = await client.functions.invoke(
      'account',
      body: {'action': 'erase'},
    );
    if (response.status != 200) throw StateError('Account deletion failed.');
    await client.auth.signOut(scope: SignOutScope.local);
  }
}

class DemoRepository implements PokamRepository {
  DemoRepository(this.prefs, {bool onboarding = false}) {
    final saved = prefs.getString(_key);
    state = saved == null
        ? _seed(onboarding)
        : PokamData.from(jsonDecode(saved) as Map);
  }

  static const _key = 'pokam.demo.v1';
  final SharedPreferences prefs;
  late PokamData state;
  var _counter = 0;

  PokamData _seed(bool onboarding) {
    final now = DateTime.now();
    PokamData plan(
      String id,
      String title,
      String category,
      String area,
      String place,
      int minutes,
      int spots,
      String host,
      int score,
      double lat,
      double lng, {
      bool approval = false,
      bool women = false,
      int joined = 1,
    }) => {
      'id': id,
      'title': title,
      'category': category,
      'area_name': area,
      'exact_place': place,
      'starts_at': now.add(Duration(minutes: minutes)).toIso8601String(),
      'max_spots': spots,
      'lat': lat,
      'lng': lng,
      'host_id': 'host-$id',
      'host_name': host,
      'score': score,
      'women_only': women,
      'join_mode': approval ? 'approval' : 'open',
      'members': [
        for (var i = 1; i < joined; i++)
          {'user_id': '$id-guest-$i', 'name': 'Asha', 'status': 'approved'},
      ],
    };
    return {
      'signed_in': !onboarding,
      'profile': onboarding
          ? null
          : {
              'name': 'Nila',
              'gender': 'female',
              'city': 'Kakkanad, Kochi',
              'birth_year': now.year - 24,
              'interests': ['chai', 'study', 'indoor'],
              'score': null,
            },
      'plans': [
        plan(
          'chai',
          'Chaya & a little catch-up',
          'chai',
          'Infopark, Kakkanad',
          'Infopark food court, main entrance',
          40,
          4,
          'Meera',
          96,
          10.013,
          76.359,
          joined: 2,
        ),
        plan(
          'turf',
          'Five-a-side after work',
          'turf',
          'Thrikkakara',
          'Thrikkakara community turf reception',
          140,
          8,
          'Adil',
          92,
          10.034,
          76.328,
          approval: true,
          joined: 5,
        ),
        plan(
          'study',
          'Quiet study hour',
          'study',
          'Vazhakkala',
          'Vazhakkala library entrance',
          300,
          5,
          'Anjali',
          100,
          10.012,
          76.326,
          women: true,
          joined: 3,
        ),
      ],
      'messages': <PokamData>[],
      'reports': <PokamData>[],
      'blocks': <String>[],
    };
  }

  @override
  bool get demo => true;
  @override
  bool get signedIn => state['signed_in'] == true;
  @override
  String get userId => 'demo-user';
  @override
  String? get phone => state['phone'] as String?;

  @override
  Future<void> sendPhoneCode(String number, {bool link = false}) async {}

  @override
  Future<void> verifyPhoneCode(
    String number,
    String code, {
    bool link = false,
  }) async {
    if (code != '123456') throw StateError('Use the demo verification code.');
    state['signed_in'] = true;
    state['phone'] = number;
    await _save();
  }

  @override
  Future<void> signOut() async {
    state['signed_in'] = false;
    await _save();
  }

  @override
  Future<void> erase() async {
    state = _seed(true);
    await _save();
  }

  @override
  Future<void> uploadPhoto(XFile file) async {
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 4 * 1024 * 1024) {
      throw StateError('Choose a photo under 4 MB.');
    }
    state['photo'] = base64Encode(bytes);
    await _save();
  }

  Future<void> _save() async {
    await prefs.setString(_key, jsonEncode(state));
  }

  String _id() => '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
  bool _upcoming(PokamData plan) =>
      DateTime.parse(plan['starts_at'] as String).isAfter(DateTime.now());
  bool _chatOpen(PokamData plan) =>
      DateTime.parse(plan['starts_at'] as String)
          .add(const Duration(hours: 24))
          .isAfter(DateTime.now());

  @override
  Future<PokamData> run(String action, [PokamData data = const {}]) async {
    final plans = rows(state['plans']);
    final profile = state['profile'] as Map?;
    final blocked = List<String>.from(state['blocks'] as List);
    final visible = plans
        .where(
          (plan) =>
              !blocked.contains(plan['host_id']) && plan['hidden'] != true,
        )
        .toList();
    if (action == 'home') {
      final now = DateTime.now();
      final notifs = rows(state['notifications']);
      return {
        'profile': profile,
        'meetup_review_enabled': true,
        'user_location': profile == null
            ? null
            : {
                'lat': profile['location_lat'] ?? kakkanadLat,
                'lng': profile['location_lng'] ?? kakkanadLng,
                'city': profile['city'],
                'locality': profile['locality'],
              },
        'lifecycle_enabled': true,
        'lifecycle_v2': true,
        'notifications_enabled': true,
        'safety_v2': true,
        'discovery_v2': true,
        'waitlist_enabled': true,
        'flexible_plans': true,
        'smart_availability_enabled': true,
        'checkin_enabled': true,
        'connections_enabled': true,
        'connection_count': rows(state['connections']).length,
        'availability': state['availability'],
        'trusted_contacts': rows(state['trusted_contacts']),
        'unread_notifications': notifs
            .where((n) => n['read_at'] == null)
            .length,
        'cancellations': plans
            .where((p) => p['cancelled'] == true && p['host_id'] == userId)
            .map((p) => {'id': p['id'], 'title': p['title']})
            .toList(),
        'contact': state['contact'],
        'free_until': state['free_until'],
        'photo': state['photo'],
        'plans': visible.map((plan) {
          final members = rows(plan['members']);
          final mine = members
              .where((member) => member['user_id'] == userId)
              .firstOrNull;
          final host = plan['host_id'] == userId;
          final approved = host || mine?['status'] == 'approved';
          final dur = (plan['duration_minutes'] as int?) ?? 90;
          final minP = (plan['min_participants'] as int?) ?? 2;
          final start = DateTime.parse(plan['starts_at'] as String);
          final end = start.add(Duration(minutes: dur));
          final status = plan['cancelled'] == true
              ? 'cancelled'
              : plan['completed_at'] != null
              ? 'completed'
              : plan['hidden'] == true
              ? 'hidden'
              : !end.isAfter(now)
              ? 'completed'
              : !start.isAfter(now)
              ? 'in_progress'
              : 'published';
          final matRaw = plan['material_change_at'] as String?;
          final recRaw = mine?['reconfirmed_at'] as String?;
          final matAt = matRaw != null ? DateTime.tryParse(matRaw) : null;
          final recAt = recRaw != null ? DateTime.tryParse(recRaw) : null;
          final needsReconfirm =
              !host &&
              mine?['status'] == 'approved' &&
              matAt != null &&
              (recAt == null || recAt.isBefore(matAt)) &&
              start.isAfter(now);
          return {
            ...plan,
            'interested': (state['plan_interests'] as List? ?? const [])
                .contains(plan['id']),
            'lifecycle_status': status,
            'duration_minutes': dur,
            'min_participants': minP,
            'material_change_at': matRaw,
            'needs_reconfirm': needsReconfirm,
            'removed_reason': mine?['status'] == 'removed'
                ? mine!['removed_reason']
                : null,
            'member_status': host ? 'host' : mine?['status'],
            'joined':
                1 +
                members
                    .where((member) => member['status'] == 'approved')
                    .length,
            'exact_place': approved ? plan['exact_place'] : null,
            'additional_instructions': approved
                ? plan['additional_instructions']
                : null,
            'members': [
              if (approved)
                for (final member in members)
                  if (!blocked.contains(member['user_id']) &&
                      (host || member['status'] == 'approved'))
                    member,
            ],
          };
        }).toList(),
      };
    }
    if (action == 'save_profile') {
      validateProfile(data);
      state['profile'] = {...?profile, ...data, 'score': profile?['score']}
        ..remove('eligibility_date');
    } else {
      if (profile == null) throw StateError('Complete your profile first.');
      final plan = visible
          .where((plan) => plan['id'] == data['plan_id'])
          .firstOrNull;
      final members = rows(plan?['members']);
      final mine = members
          .where((member) => member['user_id'] == userId)
          .firstOrNull;
      final host = plan != null && plan['host_id'] == userId;
      final approved = host || mine?['status'] == 'approved';
      PokamData result = {};
      bool hasOverlap(DateTime start, int durationMins, [String? excludeId]) {
        final end = start.add(Duration(minutes: durationMins));
        return visible.any((p) {
          if (p['cancelled'] == true || p['id'] == excludeId) return false;
          final isMine =
              p['host_id'] == userId ||
              rows(
                p['members'],
              ).any((m) => m['user_id'] == userId && m['status'] == 'approved');
          if (!isMine) return false;
          final pStart = DateTime.parse(p['starts_at'] as String);
          final pEnd = pStart.add(
            Duration(minutes: (p['duration_minutes'] as int?) ?? 90),
          );
          return pStart.isBefore(end) && pEnd.isAfter(start);
        });
      }

      switch (action) {
        case 'set_interest':
          if (plan == null || host || !_upcoming(plan)) {
            throw StateError('This plan cannot be saved.');
          }
          final saved = List<String>.from(
            state['plan_interests'] as List? ?? [],
          );
          saved.remove(plan['id']);
          if (data['enabled'] == true) saved.add(plan['id'] as String);
          state['plan_interests'] = saved;
          result = {'interested': data['enabled'] == true};
        case 'create':
          final start = DateTime.parse(data['starts_at'] as String);
          final now = DateTime.now();
          final unlimited = data['capacity_unlimited'] == true;
          final spots = unlimited ? null : ((data['max_spots'] as int?) ?? 4);
          final dur = (data['duration_minutes'] as int?) ?? 90;
          final minP = (data['min_participants'] as int?) ?? 2;
          if (!start.isAfter(now)) {
            throw StateError('Choose a start time in the future.');
          }
          if (!unlimited && (spots! < 2 || spots > 500)) {
            throw StateError('Participant capacity must be between 2 and 500.');
          }
          if (dur < 15 || dur > 720) {
            throw StateError(
              'Choose a duration between 15 minutes and 12 hours.',
            );
          }
          final pType =
              (data['plan_type'] as String?) ??
              (data['join_mode'] == 'approval' ? 'closed' : 'open');
          final pElig =
              (data['eligibility'] as String?) ??
              (data['women_only'] == true ? 'women_only' : 'everyone');
          result = {'overlap_warning': hasOverlap(start, dur)};
          plans.add({
            ...data,
            'plan_type': pType,
            'join_mode': pType == 'closed' ? 'approval' : 'open',
            'visibility': (data['visibility'] as String?) ?? 'public',
            'eligibility': pElig,
            'women_only': pElig == 'women_only',
            'capacity_unlimited': unlimited,
            'max_spots': spots,
            'duration_minutes': dur,
            'min_participants': minP,
            'id': _id(),
            'host_id': userId,
            'host_name': profile['name'],
            'score': profile['score'],
            'created_at': now.toIso8601String(),
            'members': <PokamData>[],
          });
          // Simulate a new request in the preview so the host can exercise approvals.
          final created = plans.last;
          if (pType == 'closed') {
            created['members'] = [
              {'user_id': 'demo-guest', 'name': 'Asha', 'status': 'requested'},
            ];
          }
        case 'complete_plan':
          if (plan == null || !host) {
            throw StateError('Only the host can complete this plan.');
          }
          plan['completed_at'] = DateTime.now().toUtc().toIso8601String();
        case 'save_location':
          final p = state['profile'] as Map?;
          if (p != null) {
            p['city'] = (data['city'] as String?)?.isNotEmpty == true
                ? data['city']
                : p['city'];
            p['location_lat'] = data['lat'];
            p['location_lng'] = data['lng'];
            p['locality'] = data['locality'];
            p['state'] = data['state'];
            p['country'] = data['country'];
          }
        case 'edit_plan':
          if (plan == null || !host || !_upcoming(plan)) {
            throw StateError('This plan can no longer be edited.');
          }
          final now = DateTime.now();
          final oldStart = DateTime.parse(plan['starts_at'] as String);
          final oldDur = (plan['duration_minutes'] as int?) ?? 90;
          final oldArea = plan['area_name'] as String;
          final oldPlace = plan['exact_place'] as String;
          final start = data['starts_at'] != null
              ? DateTime.parse(data['starts_at'] as String)
              : oldStart;
          final dur = (data['duration_minutes'] as int?) ?? oldDur;
          final spots = (data['max_spots'] as int?) ?? plan['max_spots'] as int;
          final joinedCount =
              1 + members.where((m) => m['status'] == 'approved').length;
          if (!start.isAfter(now) ||
              start.isAfter(now.add(const Duration(hours: 48)))) {
            throw StateError('Choose a start in the next 48 hours.');
          }
          if (dur < 15 || dur > 720) {
            throw StateError(
              'Choose a duration between 15 minutes and 12 hours.',
            );
          }
          if (spots < 2 || spots > 8 || spots < joinedCount) {
            throw StateError(
              'Group size cannot be smaller than current approved members.',
            );
          }
          final minP =
              (data['min_participants'] as int?) ??
              ((plan['min_participants'] as int?) ?? 2).clamp(2, spots);
          if (minP < 2 || minP > spots) {
            throw StateError(
              'Minimum participants must be between 2 and the group size.',
            );
          }
          final newArea =
              (data['area_name'] as String?)?.trim().isNotEmpty == true
              ? (data['area_name'] as String).trim()
              : oldArea;
          final newPlace =
              (data['exact_place'] as String?)?.trim().isNotEmpty == true
              ? (data['exact_place'] as String).trim()
              : oldPlace;
          final material =
              !start.isAtSameMomentAs(oldStart) ||
              dur != oldDur ||
              newArea != oldArea ||
              newPlace != oldPlace;
          final overlap = hasOverlap(start, dur, plan['id'] as String);
          plan['title'] = (data['title'] as String?)?.trim().isNotEmpty == true
              ? (data['title'] as String).trim()
              : plan['title'];
          plan['category'] = data['category'] ?? plan['category'];
          plan['area_name'] = newArea;
          plan['exact_place'] = newPlace;
          plan['starts_at'] = start.toUtc().toIso8601String();
          plan['duration_minutes'] = dur;
          plan['max_spots'] = spots;
          plan['min_participants'] = minP;
          plan['join_mode'] = data['join_mode'] ?? plan['join_mode'];
          plan['women_only'] = data['women_only'] ?? plan['women_only'];
          plan['updated_at'] = now.toUtc().toIso8601String();
          if (material && members.any((m) => m['status'] == 'approved')) {
            plan['material_change_at'] = now.toUtc().toIso8601String();
            for (final m in members) {
              if (m['status'] == 'approved') {
                m.remove('reconfirmed_at');
              }
            }
            plan['members'] = members;
          }
          result = {'material_change': material, 'overlap_warning': overlap};
        case 'remove_member':
          if (plan == null || !host || !_upcoming(plan)) {
            throw StateError('This action is unavailable.');
          }
          final targetId = data['user_id'] as String?;
          final member = members
              .where(
                (m) =>
                    m['user_id'] == targetId &&
                    ['approved', 'requested'].contains(m['status']),
              )
              .firstOrNull;
          if (member == null) {
            throw StateError('This member is unavailable.');
          }
          final reason = (data['reason'] as String?)?.trim() ?? '';
          member['status'] = 'removed';
          member['removed_reason'] = reason.isEmpty ? null : reason;
          member.remove('reconfirmed_at');
          plan['members'] = members;
        case 'reconfirm':
          if (plan == null ||
              !_upcoming(plan) ||
              mine == null ||
              mine['status'] != 'approved') {
            throw StateError('This action is unavailable.');
          }
          mine['reconfirmed_at'] = DateTime.now().toUtc().toIso8601String();
          plan['members'] = members;
        case 'cancel':
          final owned = plans
              .where(
                (p) => p['id'] == data['plan_id'] && p['host_id'] == userId,
              )
              .firstOrNull;
          if (owned == null ||
              (!_upcoming(owned) && owned['cancelled'] != true)) {
            throw StateError('This action is unavailable.');
          }
          owned['cancelled'] = true;
          owned['hidden'] = true;
        case 'withdraw':
          if (plan == null ||
              !_upcoming(plan) ||
              mine == null ||
              ![
                'requested',
                'approved',
                'withdrawn',
              ].contains(mine['status'])) {
            throw StateError('This action is unavailable.');
          }
          mine['status'] = 'withdrawn';
          plan['members'] = members;
        case 'join':
          final isUnl = plan?['capacity_unlimited'] == true;
          final isFull =
              !isUnl &&
              plan != null &&
              plan['max_spots'] != null &&
              members.where((m) => m['status'] == 'approved').length + 1 >=
                  plan['max_spots'];
          if (plan == null ||
              !_upcoming(plan) ||
              host ||
              mine != null ||
              isFull) {
            throw StateError('This plan can no longer be joined.');
          }
          if (plan['women_only'] == true && profile['gender'] != 'female') {
            throw StateError('This plan is women only.');
          }
          if (visible
                  .where(
                    (p) =>
                        _upcoming(p) &&
                        rows(p['members']).any(
                          (m) =>
                              m['user_id'] == userId &&
                              ['requested', 'approved'].contains(m['status']),
                        ),
                  )
                  .length >=
              5) {
            throw StateError('You can have up to five active joins.');
          }
          final joinStart = DateTime.parse(plan['starts_at'] as String);
          final joinDur = (plan['duration_minutes'] as int?) ?? 90;
          result = {
            'overlap_warning': hasOverlap(
              joinStart,
              joinDur,
              plan['id'] as String,
            ),
          };
          members.add({
            'user_id': userId,
            'name': profile['name'],
            'status': plan['join_mode'] == 'approval'
                ? 'requested'
                : 'approved',
          });
          plan['members'] = members;
        case 'decide':
          if (!host || !_upcoming(plan)) {
            throw StateError('This request is unavailable.');
          }
          final member = members.firstWhere(
            (m) =>
                m['user_id'] == data['user_id'] && m['status'] == 'requested',
          );
          if (data['approve'] == true &&
              members.where((m) => m['status'] == 'approved').length + 1 >=
                  plan['max_spots']) {
            throw StateError('This plan is full.');
          }
          member['status'] = data['approve'] == true ? 'approved' : 'rejected';
          plan['members'] = members;
        case 'chat':
        case 'send':
        case 'send_chat_pin':
        case 'remove_chat_pin':
          if (!approved || !_chatOpen(plan!)) {
            throw StateError('This chat is unavailable.');
          }
          final messages = rows(state['messages']);
          if (action == 'chat') {
            return {
              'chat_pins_enabled': true,
              'messages': messages
                  .where(
                    (m) =>
                        m['plan_id'] == plan['id'] &&
                        !blocked.contains(m['user_id']),
                  )
                  .toList(),
            };
          }
          if (action == 'remove_chat_pin') {
            final target = messages
                .where(
                  (m) =>
                      m['id'] == data['message_id'] &&
                      m['plan_id'] == plan['id'] &&
                      m['user_id'] == userId,
                )
                .firstOrNull;
            if (target != null && target.remove('pin') != null) {
              target['text'] = 'Removed an approximate location';
            }
            state['messages'] = messages;
            break;
          }
          final sharingPin = action == 'send_chat_pin';
          Map<String, double>? pin;
          if (sharingPin) {
            final lat = data['lat'];
            final lng = data['lng'];
            if (lat is! num ||
                lng is! num ||
                !lat.isFinite ||
                !lng.isFinite ||
                lat.abs() > 90 ||
                lng.abs() > 180) {
              throw StateError('Choose a valid location.');
            }
            pin = {
              'lat': (lat * 100).round() / 100,
              'lng': (lng * 100).round() / 100,
            };
          }
          final message = sharingPin
              ? 'Shared an approximate location'
              : (data['text'] as String).trim();
          if (message.isEmpty ||
              message.length > 500 ||
              RegExp(
                r'(?:\d[ .()-]*){10}|https?://|www\.',
                caseSensitive: false,
              ).hasMatch(message)) {
            throw StateError(
              'Use up to 500 characters and keep links and phone numbers out of chat.',
            );
          }
          messages.add({
            'id': _id(),
            'plan_id': plan['id'],
            'user_id': userId,
            'name': profile['name'],
            'text': message,
            'pin': ?pin,
            'created_at': DateTime.now().toIso8601String(),
          });
          state['messages'] = messages;
        case 'attendance':
          if (!approved || _upcoming(plan!)) {
            throw StateError('Attendance opens after the start.');
          }
          final checks = PokamData.from(plan['checks'] as Map? ?? {});
          checks[userId] = data['checks'];
          plan['checks'] = checks;
        case 'availability':
          state['free_until'] = data['enabled'] == true
              ? DateTime.now().add(const Duration(hours: 2)).toIso8601String()
              : null;
        case 'set_availability':
          final enabled = data['enabled'] == true;
          final hours = (data['duration_hours'] as int?) ?? 2;
          if (![1, 2, 4].contains(hours)) {
            throw StateError('Choose 1, 2, or 4 hours.');
          }
          final exp = enabled
              ? DateTime.now()
                    .toUtc()
                    .add(Duration(hours: hours))
                    .toIso8601String()
              : null;
          state['availability'] = {
            ...data,
            'duration_hours': hours,
            'expires_at': exp,
          };
          state['free_until'] = (enabled && data['invite_opt_in'] != false)
              ? exp
              : null;
          result = {'expires_at': exp, 'enabled': enabled};
        case 'availability_matches':
          final ap = state['availability'] as Map? ?? {};
          final acts = List<String>.from(
            (ap['activities'] as List?) ?? const ['chai', 'study', 'beach'],
          );
          final now = DateTime.now();
          final expRaw = ap['expires_at'] as String?;
          final exp = expRaw != null
              ? DateTime.tryParse(expRaw)
              : now.add(const Duration(hours: 4));
          final matched = visible.where((p) {
            final start = DateTime.parse(p['starts_at'] as String);
            return start.isAfter(now) &&
                (exp == null || !start.isAfter(exp)) &&
                p['host_id'] != userId &&
                acts.contains(p['category']);
          }).toList();
          return {'matches': matched};
        case 'contact':
          state['contact'] = data;
        case 'block':
          if (data['user_id'] == userId) {
            throw StateError('You cannot block yourself.');
          }
          state['blocks'] = {...blocked, data['user_id'] as String}.toList();
        case 'report':
          final reports = rows(state['reports']);
          if (reports.any(
            (r) =>
                r['plan_id'] == data['plan_id'] &&
                r['user_id'] == data['user_id'],
          )) {
            throw StateError('You already submitted this report.');
          }
          reports.add(data);
          state['reports'] = reports;
        case 'notifications':
          final notifs = rows(state['notifications']);
          final prefs =
              state['notification_prefs'] as Map? ??
              {
                'join_updates': true,
                'invites': true,
                'reminders': true,
                'messages': true,
                'plan_changes': true,
                'nearby_opt_in': false,
                'quiet_start_hour': 22,
                'quiet_end_hour': 7,
              };
          return {
            'notifications': notifs.reversed.toList(),
            'unread_count': notifs.where((n) => n['read_at'] == null).length,
            'prefs': PokamData.from(prefs),
          };
        case 'read_notification':
          final notifs = rows(state['notifications']);
          final stamp = DateTime.now().toUtc().toIso8601String();
          for (final n in notifs) {
            if (data['all'] == true || n['id'] == data['id']) {
              n['read_at'] ??= stamp;
            }
          }
          state['notifications'] = notifs;
        case 'save_notification_prefs':
          final qStart = (data['quiet_start_hour'] as int?) ?? 22;
          final qEnd = (data['quiet_end_hour'] as int?) ?? 7;
          if (qStart < 0 || qStart > 23 || qEnd < 0 || qEnd > 23) {
            throw StateError('Quiet hours must be between 0 and 23.');
          }
          state['notification_prefs'] = PokamData.from(data);
        case 'register_device_token':
          final token = (data['token'] as String?)?.trim() ?? '';
          if (token.length < 10) {
            throw StateError('Invalid device token.');
          }
          final tokens = List<String>.from(
            state['device_tokens'] as List? ?? [],
          );
          if (!tokens.contains(token)) tokens.add(token);
          state['device_tokens'] = tokens;
        case 'revoke_device_token':
          final token = (data['token'] as String?)?.trim() ?? '';
          if (token.isEmpty) {
            state['device_tokens'] = <String>[];
          } else {
            final tokens = List<String>.from(
              state['device_tokens'] as List? ?? [],
            )..remove(token);
            state['device_tokens'] = tokens;
          }
        case 'report_safety':
          final reports = rows(state['reports']);
          final cat = (data['category'] as String?) ?? 'other';
          final sev = cat == 'safety'
              ? 'high'
              : (cat == 'harassment' || cat == 'impersonation')
              ? 'medium'
              : 'low';
          if (reports.any(
            (r) =>
                r['target_plan_id'] == data['target_plan_id'] &&
                r['user_id'] == data['user_id'] &&
                r['message_id'] == data['message_id'],
          )) {
            throw StateError('You already submitted this report.');
          }
          reports.add({
            'id': _id(),
            'category': cat,
            'severity': sev,
            'status': 'pending',
            'reason': (data['reason'] as String?)?.trim() ?? cat,
            'target_plan_id': data['target_plan_id'],
            'user_id': data['user_id'],
            'message_id': data['message_id'],
            'created_at': DateTime.now().toUtc().toIso8601String(),
          });
          state['reports'] = reports;
          result = {'severity': sev};
        case 'my_reports':
          return {'reports': rows(state['reports']).reversed.toList()};
        case 'appeal_report':
          final note = (data['note'] as String?)?.trim() ?? '';
          if (note.isEmpty) {
            throw StateError('Add a short note for your appeal.');
          }
          final reports = rows(state['reports']);
          final found = reports
              .where((r) => r['id'] == data['report_id'])
              .firstOrNull;
          if (found == null) {
            throw StateError('This report cannot be appealed.');
          }
          found['appeal_note'] = note;
          found['status'] = 'appealed';
          state['reports'] = reports;
        case 'trusted_contacts':
          return {'contacts': rows(state['trusted_contacts'])};
        case 'add_trusted_contact':
          final contacts = rows(state['trusted_contacts']);
          final name = (data['name'] as String?)?.trim() ?? '';
          final phone = (data['phone'] as String?)?.trim() ?? '';
          if (name.isEmpty ||
              !RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone)) {
            throw StateError(
              'Enter a name and phone number with country code (e.g. +91...).',
            );
          }
          if (contacts.length >= 5) {
            throw StateError('You can save up to five trusted contacts.');
          }
          contacts.removeWhere((c) => c['phone'] == phone);
          contacts.add({'id': _id(), 'name': name, 'phone': phone});
          state['trusted_contacts'] = contacts;
        case 'delete_trusted_contact':
          final contacts = rows(state['trusted_contacts'])
            ..removeWhere((c) => c['id'] == data['contact_id']);
          state['trusted_contacts'] = contacts;
        case 'join_waitlist':
          if (plan == null || !_upcoming(plan) || host || mine != null) {
            throw StateError('This plan is unavailable.');
          }
          if (members.where((m) => m['status'] == 'approved').length + 1 <
              plan['max_spots']) {
            throw StateError(
              'This plan still has open spots — join it directly.',
            );
          }
          if (plan['women_only'] == true && profile['gender'] != 'female') {
            throw StateError('This plan is women only.');
          }
          plan['waitlist_status'] = 'waiting';
          plan['waitlist_position'] = 1;
        case 'leave_waitlist':
          if (plan != null) {
            plan['waitlist_status'] = null;
            plan['waitlist_position'] = null;
          }
        case 'accept_waitlist_offer':
          if (plan == null || plan['waitlist_status'] != 'offered') {
            throw StateError('This waitlist offer has expired.');
          }
          final nextStatus = plan['join_mode'] == 'open'
              ? 'approved'
              : 'requested';
          members.add({
            'user_id': userId,
            'name': profile['name'],
            'status': nextStatus,
          });
          plan['members'] = members;
          plan['waitlist_status'] = null;
          result = {'member_status': nextStatus};
        case 'running_late':
          if (!approved || !_upcoming(plan!)) {
            throw StateError('Only confirmed members can share a late update.');
          }
          final messages = rows(state['messages']);
          messages.add({
            'id': _id(),
            'plan_id': plan['id'],
            'user_id': userId,
            'name': profile['name'],
            'text': 'Heads up — I am running a little late.',
            'created_at': DateTime.now().toIso8601String(),
          });
          state['messages'] = messages;
        case 'public_plan_preview':
          if (plan == null) throw StateError('This plan is unavailable.');
          return {
            'id': plan['id'],
            'title': plan['title'],
            'category': plan['category'],
            'area_name': plan['area_name'],
            'starts_at': plan['starts_at'],
            'duration_minutes': plan['duration_minutes'] ?? 90,
            'plan_type': plan['plan_type'] ?? 'open',
            'eligibility': plan['eligibility'] ?? 'everyone',
            'estimated_cost': plan['estimated_cost'] ?? 'free',
            'capacity_unlimited': plan['capacity_unlimited'] == true,
            'max_spots': plan['max_spots'],
            'joined':
                1 + members.where((m) => m['status'] == 'approved').length,
          };
        case 'generate_checkin_code':
          if (plan == null || !host) {
            throw StateError('Only the host can generate a check-in code.');
          }
          const demoCode = '482913';
          plan['checkin_code'] = demoCode;
          result = {
            'code': demoCode,
            'expires_at': DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 30))
                .toIso8601String(),
          };
        case 'verify_checkin_code':
          if (plan == null || host || mine?['status'] != 'approved') {
            throw StateError('Only confirmed participants can check in.');
          }
          if (data['code'] != plan['checkin_code']) {
            throw StateError('Invalid or expired check-in code.');
          }
          if (plan['checked_in'] == true) {
            throw StateError('You have already checked in for this plan.');
          }
          plan['checked_in'] = true;
          result = {'verified': true};
        case 'dispute_attendance':
          final note = (data['note'] as String?)?.trim() ?? '';
          if (note.isEmpty) {
            throw StateError('Add a short note explaining the issue.');
          }
          final disputes = rows(state['disputes']);
          disputes.add({
            'plan_id': data['plan_id'],
            'note': note,
            'status': 'pending',
          });
          state['disputes'] = disputes;
        case 'submit_feedback':
          final feedbacks = rows(state['feedbacks']);
          feedbacks.add({...data, 'user_id': userId});
          state['feedbacks'] = feedbacks;
          result = {'new_matches': 0};
        case 'connections':
          return {'connections': rows(state['connections'])};
        case 'remove_connection':
          final conns = rows(state['connections'])
            ..removeWhere((c) => c['user_id'] == data['user_id']);
          state['connections'] = conns;
        default:
          throw StateError('Unknown action: $action');
      }
      state['plans'] = plans;
      await _save();
      return result;
    }
    state['plans'] = plans;
    await _save();
    return {};
  }
}

DateTime indiaToday([DateTime? now]) =>
    (now ?? DateTime.now()).toUtc().add(const Duration(hours: 5, minutes: 30));

void validateProfile(PokamData data, {DateTime? now}) {
  if ((data['name'] as String? ?? '').trim().isEmpty ||
      (data['city'] as String? ?? '').trim().isEmpty ||
      ((data['interests'] as List?) ?? const []).toSet().length != 3) {
    throw StateError(
      'Add your name and city, and choose exactly three interests.',
    );
  }
}
