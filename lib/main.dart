import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/push_service.dart';
import 'core/ui.dart';
import 'data/repository.dart';
import 'features/account.dart';
import 'features/availability.dart';
import 'features/connections.dart';
import 'features/discover.dart';
import 'features/location_picker.dart';
import 'features/moderation.dart';
import 'features/notifications.dart';
import 'features/plans.dart';
import 'features/safety.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Launch());
}

class _Launch extends StatefulWidget {
  const _Launch();
  @override
  State<_Launch> createState() => _LaunchState();
}

class _LaunchState extends State<_Launch> {
  late Future<PokamApp> startup = initialize();

  Future<PokamApp> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    if (const bool.fromEnvironment('POKAM_DEMO')) {
      return PokamApp(
        prefs: prefs,
        repo: DemoRepository(
          prefs,
          onboarding: const bool.fromEnvironment('DEMO_ONBOARDING'),
        ),
      );
    }
    final config = jsonDecode(
      await rootBundle.loadString('config/supabase-dev.json'),
    ) as Map;
    const customUrl = String.fromEnvironment('SUPABASE_URL');
    const customKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    await Supabase.initialize(
      url: customUrl.isEmpty ? config['SUPABASE_URL'] as String : customUrl,
      publishableKey: customKey.isEmpty
          ? config['SUPABASE_PUBLISHABLE_KEY'] as String
          : customKey,
    );
    await PushService.instance.initialize();
    return PokamApp(
      prefs: prefs,
      repo: SupabaseRepository(Supabase.instance.client),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PokamApp>(
    future: startup,
    builder: (context, snapshot) =>
        snapshot.data ??
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: pokamTheme(),
          home: Scaffold(
            backgroundColor: green,
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.arrow_outward_rounded,
                    size: 62,
                    color: lime,
                  ),
                  const Text(
                    'pokam',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 52,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -3,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (snapshot.hasError)
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: lime),
                      onPressed: () => setState(() => startup = initialize()),
                      child: const Text('Retry connection'),
                    )
                  else
                    const SizedBox(
                      width: 64,
                      child: LinearProgressIndicator(
                        color: lime,
                        backgroundColor: green,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
  );
}

class PokamApp extends StatefulWidget {
  const PokamApp({super.key, required this.repo, required this.prefs});
  final PokamRepository repo;
  final SharedPreferences prefs;
  @override
  State<PokamApp> createState() => _PokamAppState();
}

class _PokamAppState extends State<PokamApp> {
  late String language = widget.prefs.getString('locale') ?? 'en';

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Pokam',
    debugShowCheckedModeBanner: false,
    theme: pokamTheme(),
    locale: Locale(language),
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('en'), Locale('ml')],
    home: Shell(
      repo: widget.repo,
      toggleLanguage: () {
        setState(() => language = language == 'en' ? 'ml' : 'en');
        widget.prefs.setString('locale', language);
      },
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.repo, required this.toggleLanguage});
  final PokamRepository repo;
  final VoidCallback toggleLanguage;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  PokamData home = {};
  bool loading = true;
  Object? error;
  int selected = 0;
  String myPlansTab = 'all';
  ImageProvider? avatar;
  PokamData? moderation;
  StreamSubscription<AuthState>? authSubscription;
  bool recoveringPassword = false;
  int refreshGeneration = 0;
  bool get signedIn => widget.repo.signedIn;

  @override
  void initState() {
    super.initState();
    final repo = widget.repo;
    if (repo is SupabaseRepository) {
      authSubscription = repo.client.auth.onAuthStateChange.listen(
        (state) {
          if (!mounted) return;
          switch (state.event) {
            case AuthChangeEvent.passwordRecovery:
              setState(() => recoveringPassword = true);
            case AuthChangeEvent.signedIn:
            case AuthChangeEvent.signedOut:
              refresh();
            default:
              break;
          }
        },
        onError: (Object _) {
          if (!mounted) return;
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(
                tr(
                  context,
                  'Your session or email link could not be restored. Sign in again or request a new link.',
                  'സെഷനോ ഇമെയിൽ ലിങ്കോ തുറക്കാനായില്ല. വീണ്ടും പ്രവേശിക്കുക അല്ലെങ്കിൽ പുതിയ ലിങ്ക് ആവശ്യപ്പെടുക.',
                ),
              ),
            ),
          );
        },
      );
    }
    refresh();
  }

  @override
  void dispose() {
    authSubscription?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    final generation = ++refreshGeneration;
    try {
      final data = signedIn
          ? await widget.repo.run('home')
          : <String, dynamic>{};
      if (!mounted || generation != refreshGeneration) return;
      setState(() {
        home = data;
        loading = false;
        error = null;
        if (data['photo'] case final String image) {
          avatar = MemoryImage(base64Decode(image));
        } else if (!signedIn || data['profile'] == null) {
          avatar = null;
          moderation = null;
        }
      });
      if (signedIn && data['profile'] != null) {
        unawaited(
          PushService.instance.bind(
            repo: widget.repo,
            onForeground: (title, body, planId) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(body.isEmpty ? title : '$title: $body'),
                  action: planId == null
                      ? null
                      : SnackBarAction(
                          label: tr(context, 'Open', 'തുറക്കുക'),
                          onPressed: () {
                            final target = rows(home['plans'])
                                .where((p) => p['id'] == planId)
                                .firstOrNull;
                            if (target != null) {
                              open(target);
                            } else {
                              setState(() => selected = 3);
                            }
                          },
                        ),
                ),
              );
            },
            onOpenPlan: (planId) {
              if (!mounted) return;
              final target = planId == null
                  ? null
                  : rows(home['plans'])
                        .where((p) => p['id'] == planId)
                        .firstOrNull;
              if (target != null) {
                open(target);
              } else {
                setState(() => selected = 3);
              }
            },
          ),
        );
      }
    } catch (failure) {
      if (mounted && generation == refreshGeneration) {
        setState(() {
          error = failure;
          loading = false;
        });
      }
    }
  }

  Future<void> fetchModeration() async {
    final repo = widget.repo;
    if (repo is! SupabaseRepository) return;
    try {
      final queue = await repo.moderate();
      if (mounted && signedIn) setState(() => moderation = queue);
    } catch (_) {
      // The moderation entry is available only when the role check succeeds.
    }
  }

  Future<void> fetchAvatar() async {
    final repo = widget.repo;
    if (repo is! SupabaseRepository) return;
    try {
      final url = await repo.photoUrl();
      if (mounted && signedIn && url != null) {
        setState(() => avatar = NetworkImage(url));
      }
    } catch (_) {
      // Profile remains available when the optional photo service is offline.
    }
  }

  Future<void> open(PokamData plan) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlanDetail(
          repo: widget.repo,
          initial: plan,
          lifecycleEnabled: home['lifecycle_enabled'] == true,
          lifecycleV2: home['lifecycle_v2'] == true,
          safetyV2: home['safety_v2'] == true,
          waitlistEnabled: home['waitlist_enabled'] == true,
          contact: home['contact'] as PokamData?,
          trustedContacts: rows(home['trusted_contacts']),
          available: rows(home['available']),
        ),
      ),
    );
    await refresh();
  }

  Future<void> create([String template = '']) async {
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreatePlan(repo: widget.repo, template: template),
      ),
    );
    if (posted == true && mounted) {
      setState(() => selected = 1);
      await refresh();
    }
  }

  Future<void> edit() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (routeContext) => Scaffold(
          appBar: AppBar(
            title: Text(tr(routeContext, 'Edit profile', 'പ്രൊഫൈൽ തിരുത്തുക')),
          ),
          body: Content(
            width: 440,
            children: [
              ProfileEditor(
                profile: home['profile'] as PokamData,
                repo: widget.repo,
                done: () async {
                  if (routeContext.mounted) Navigator.pop(routeContext);
                },
              ),
            ],
          ),
        ),
      ),
    );
    await refresh();
    await fetchAvatar();
  }

  Future<void> contact() async {
    final saved = await showDialog<PokamData>(
      context: context,
      builder: (_) => _ContactDialog(initial: home['contact'] as PokamData?),
    );
    if (saved == null || !mounted) return;
    await guard(context, () async {
      await widget.repo.run('contact', saved);
      await refresh();
    });
  }

  Future<void> erase() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          tr(
            context,
            'Delete account and data?',
            'അക്കൗണ്ടും വിവരങ്ങളും ഇല്ലാതാക്കണോ?',
          ),
        ),
        content: Text(
          tr(
            context,
            'Your profile, plans, messages and trusted contact will be deleted.',
            'നിങ്ങളുടെ പ്രൊഫൈൽ, പ്ലാനുകൾ, സന്ദേശങ്ങൾ, വിശ്വസ്ത കോൺടാക്റ്റ് എന്നിവ ഇല്ലാതാക്കും.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, 'Cancel', 'റദ്ദാക്കുക')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              tr(context, 'Delete account', 'അക്കൗണ്ട് ഇല്ലാതാക്കുക'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await guard(context, () async {
      await widget.repo.erase();
      selected = 0;
      await refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (recoveringPassword) {
      return PasswordRecovery(
        repo: widget.repo,
        done: () async {
          setState(() => recoveringPassword = false);
          await refresh();
        },
      );
    }
    final profile = home['profile'] as PokamData?;
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (error != null) {
      return Scaffold(
        appBar: AppBar(title: const Brand()),
        body: Content(
          children: [
            Text(
              tr(context, 'Could not load Pokam.', 'പോകാം ലോഡ് ചെയ്യാനായില്ല.'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: refresh,
              child: Text(tr(context, 'Try again', 'വീണ്ടും ശ്രമിക്കുക')),
            ),
            if (signedIn)
              TextButton(
                onPressed: () => guard(context, () async {
                  await widget.repo.signOut();
                  await refresh();
                }),
                child: Text(tr(context, 'Sign out', 'പുറത്തുകടക്കുക')),
              ),
          ],
        ),
      );
    }
    if (!signedIn || profile == null) {
      return Onboarding(
        repo: widget.repo,
        done: refresh,
        toggleLanguage: widget.toggleLanguage,
      );
    }
    final now = DateTime.now();
    final mineAll =
        rows(home['plans'])
            .where(
              (plan) =>
                  plan['member_status'] != null ||
                  plan['invited'] == true ||
                  plan['waitlist_status'] != null,
            )
            .toList()
          ..sort((a, b) => starts(a).compareTo(starts(b)));
    final mine = mineAll.where((plan) {
      final upcoming = starts(plan).isAfter(now);
      return switch (myPlansTab) {
        'upcoming' => upcoming && plan['member_status'] == 'approved',
        'hosted' => plan['member_status'] == 'host',
        'pending' =>
          plan['member_status'] == 'requested' ||
              plan['waitlist_status'] != null,
        'invites' => plan['invited'] == true,
        'past' => !upcoming,
        _ => true,
      };
    }).toList();
    return PopScope(
      canPop: selected == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selected != 0) {
          setState(() => selected = 0);
        }
      },
      child: Scaffold(
        appBar: selected == 3
            ? null
            : AppBar(
                toolbarHeight: 60,
                titleSpacing: 16,
                title: selected == 0
                    ? const Brand()
                    : Text(
                        selected == 1
                            ? tr(context, 'My plans', 'എന്റെ പ്ലാനുകൾ')
                            : tr(context, 'Profile', 'പ്രൊഫൈൽ'),
                      ),
                actions: [
                  if (selected == 0)
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            color: green,
                            size: 17,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            ((profile['city'] as String?) ?? '')
                                    .trim()
                                    .isNotEmpty
                                ? (profile['city'] as String).split(',').first
                                : tr(context, 'Kakkanad', 'കാക്കനാട്'),
                            style: const TextStyle(
                              fontSize: 13,
                              color: muted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      body: IndexedStack(
        index: selected,
        children: [
          Discover(
            home: home,
            open: open,
            create: create,
            refresh: refresh,
            availability: (enabled) => guard(context, () async {
              await widget.repo.run('availability', {'enabled': enabled});
              await refresh();
            }),
            openSmartAvailability:
                home['smart_availability_enabled'] == true
                ? () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SmartAvailabilityScreen(
                          repo: widget.repo,
                          initial: home['availability'] as PokamData?,
                          openPlan: (pid) {
                            final target = rows(home['plans'])
                                .where((p) => p['id'] == pid)
                                .firstOrNull;
                            if (target != null) open(target);
                          },
                        ),
                      ),
                    );
                    await refresh();
                  }
                : null,
          ),
          RefreshIndicator(
            onRefresh: refresh,
            child: Content(
              children: [
                Text(
                  tr(context, 'My plans', 'എന്റെ പ്ലാനുകൾ'),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final tab in [
                        ('all', 'All', 'എല്ലാം', mineAll.length),
                        (
                          'upcoming',
                          'Upcoming',
                          'വരാനിരിക്കുന്നവ',
                          mineAll
                              .where(
                                (p) =>
                                    starts(p).isAfter(now) &&
                                    p['member_status'] == 'approved',
                              )
                              .length,
                        ),
                        (
                          'hosted',
                          'Hosted',
                          'ഹോസ്റ്റ്',
                          mineAll
                              .where((p) => p['member_status'] == 'host')
                              .length,
                        ),
                        (
                          'pending',
                          'Pending',
                          'കാത്തിരിക്കുന്നു',
                          mineAll
                              .where(
                                (p) =>
                                    p['member_status'] == 'requested' ||
                                    p['waitlist_status'] != null,
                              )
                              .length,
                        ),
                        (
                          'invites',
                          'Invites',
                          'ക്ഷണങ്ങൾ',
                          mineAll.where((p) => p['invited'] == true).length,
                        ),
                        (
                          'past',
                          'Past',
                          'കഴിഞ്ഞവ',
                          mineAll
                              .where((p) => !starts(p).isAfter(now))
                              .length,
                        ),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            showCheckmark: false,
                            selected: myPlansTab == tab.$1,
                            label: Text(
                              tab.$4 > 0
                                  ? '${tr(context, tab.$2, tab.$3)} (${tab.$4})'
                                  : tr(context, tab.$2, tab.$3),
                            ),
                            onSelected: (_) =>
                                setState(() => myPlansTab = tab.$1),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                for (final p in rows(home['cancellations']))
                  ListTile(
                    leading: const Icon(Icons.event_busy),
                    title: Text(p['title'] as String),
                    subtitle: Text(
                      tr(context, 'Cancelled by host', 'ഹോസ്റ്റ് റദ്ദാക്കി'),
                    ),
                  ),
                if (mine.isEmpty && rows(home['cancellations']).isEmpty)
                  Panel(
                    child: Text(
                      tr(
                        context,
                        'Plans you host or join will appear here.',
                        'നിങ്ങൾ ഉണ്ടാക്കുന്നതോ ചേരുന്നതോ ആയ പ്ലാനുകൾ ഇവിടെ കാണാം.',
                      ),
                    ),
                  ),
                for (final plan in mine)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: PlanCard(plan: plan, tap: () => open(plan)),
                  ),
              ],
            ),
          ),
          const SizedBox.shrink(),
          NotificationsInbox(
            repo: widget.repo,
            isRootTab: true,
            openPlan: (pid) {
              final target = rows(home['plans'])
                  .where((p) => p['id'] == pid)
                  .firstOrNull;
              if (target != null) open(target);
            },
          ),
          Content(
            children: [
              Panel(
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: lime,
                      backgroundImage: avatar,
                      child: avatar == null
                          ? const Icon(
                              Icons.person_outline_rounded,
                              size: 27,
                              color: green,
                            )
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile['name'] as String,
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(profile['city'] as String),
                          Text(
                            profile['score'] == null
                                ? tr(
                                    context,
                                    'Show-up score pending',
                                    'ഹാജർ സ്കോർ ലഭ്യമായിട്ടില്ല',
                                  )
                                : '${profile['score']}% ${tr(context, 'show-up score', 'ഹാജർ സ്കോർ')}',
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: edit,
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: tr(context, 'Edit profile', 'പ്രൊഫൈൽ തിരുത്തുക'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  for (final key in List<String>.from(
                    profile['interests'] as List,
                  ))
                    Chip(label: Text(categoryName(context, key))),
                ],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  tr(context, 'Community & safety', 'സമൂഹവും സുരക്ഷയും'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: muted,
                  ),
                ),
              ),
              Panel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    // Single unified trusted contacts entry (no duplicate legacy tile when safety_v2 is active).
                    if (home['safety_v2'] != true)
                      ListTile(
                        leading: const Icon(Icons.shield_outlined),
                        onTap: contact,
                        title: Text(
                          tr(context, 'Trusted contact', 'വിശ്വസ്ത കോൺടാക്റ്റ്'),
                        ),
                        subtitle: home['contact'] == null
                            ? null
                            : Text(home['contact']['name'] as String),
                        trailing: const Icon(Icons.chevron_right),
                      ),
                    ListTile(
                      leading: const Icon(Icons.policy_outlined),
                      title: Text(
                        tr(
                          context,
                          'Privacy and community rules',
                          'സ്വകാര്യതയും സമൂഹ ചട്ടങ്ങളും',
                        ),
                      ),
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(
                            tr(ctx, 'Meeting safely', 'സുരക്ഷിത കൂടിക്കാഴ്ച'),
                          ),
                          content: SingleChildScrollView(
                            child: Text(
                              tr(
                                ctx,
                                'Meet in a public place. Respect boundaries and never share private addresses. Harassment, unwanted romantic attention, discrimination and scams are prohibited. Report a concern or block a host from plan details. Your trusted contact receives a check-in only when you send the SMS. Only approved members and the host see the exact venue. You can delete your account from Profile.',
                                'പൊതുസ്ഥലത്ത് കൂടിക്കാഴ്ച നടത്തുക. സ്വകാര്യ വിലാസങ്ങൾ പങ്കിടരുത്. ഉപദ്രവം, അനാവശ്യ പ്രണയാഭ്യർത്ഥന, വിവേചനം, തട്ടിപ്പ് എന്നിവ അനുവദനീയമല്ല. പ്ലാൻ വിവരങ്ങളിൽ പ്രശ്നം റിപ്പോർട്ട് ചെയ്യാം, ഹോസ്റ്റിനെ തടയാം. നിങ്ങൾ എസ്എംഎസ് അയച്ചാൽ മാത്രമേ വിശ്വസ്ത വ്യക്തിക്ക് വിവരം ലഭിക്കൂ. കൃത്യമായ സ്ഥലം അംഗീകൃത അംഗങ്ങൾക്കും ഹോസ്റ്റിനും മാത്രമേ കാണാനാകൂ. പ്രൊഫൈലിൽ അക്കൗണ്ട് ഇല്ലാതാക്കാം.',
                              ),
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: Text(tr(ctx, 'Close', 'അടയ്ക്കുക')),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (home['connections_enabled'] == true)
                      ListTile(
                        leading: const Icon(Icons.group_outlined),
                        title: Text(
                          tr(context, 'Mutual connections', 'പരിചയക്കാർ'),
                        ),
                        subtitle: Text(
                          '${home['connection_count'] ?? 0}',
                        ),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  ConnectionsScreen(repo: widget.repo),
                            ),
                          );
                          await refresh();
                        },
                      ),
                    if (home['safety_v2'] == true) ...[
                      ListTile(
                        leading: const Icon(Icons.shield_outlined),
                        title: Text(
                          tr(
                            context,
                            'Trusted contacts',
                            'വിശ്വസ്ത കോൺടാക്റ്റുകൾ',
                          ),
                        ),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  TrustedContactsScreen(repo: widget.repo),
                            ),
                          );
                          await refresh();
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.flag_outlined),
                        title: Text(
                          tr(context, 'My reports', 'എന്റെ റിപ്പോർട്ടുകൾ'),
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MyReportsScreen(repo: widget.repo),
                          ),
                        ),
                      ),
                    ],
                    ListTile(
                      leading: const Icon(Icons.location_on_outlined),
                      title: Text(
                        tr(context, 'Update location', 'സ്ഥലം മാറ്റുക'),
                      ),
                      subtitle: Text((profile['city'] as String?) ?? ''),
                      onTap: () async {
                        final picked = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const LocationPickerScreen(
                              allowSkip: true,
                              titleEn: 'Update your location',
                              titleMl: 'നിങ്ങളുടെ സ്ഥലം മാറ്റുക',
                            ),
                          ),
                        );
                        if (picked != null && context.mounted) {
                          await guard(context, () async {
                            await widget.repo.run(
                              'save_location',
                              picked.toPayload(),
                            );
                            await refresh();
                          });
                        }
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.language_outlined),
                      onTap: widget.toggleLanguage,
                      title: Text(tr(context, 'Language', 'ഭാഷ')),
                      subtitle: Text(tr(context, 'മലയാളം', 'English')),
                    ),
                    if (home['notifications_enabled'] == true)
                      ListTile(
                        leading: const Icon(Icons.notifications_outlined),
                        title: Text(
                          tr(
                            context,
                            'Notification settings',
                            'അറിയിപ്പ് ക്രമീകരണങ്ങൾ',
                          ),
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                NotificationPrefsScreen(repo: widget.repo),
                          ),
                        ),
                      ),
                    if (moderation?['allowed'] == true &&
                        widget.repo is SupabaseRepository)
                      ListTile(
                        leading: const Icon(
                          Icons.admin_panel_settings_outlined,
                        ),
                        title: Text(tr(context, 'Moderation', 'മോഡറേഷൻ')),
                        onTap: () async {
                          await fetchModeration();
                          if (!context.mounted ||
                              moderation?['allowed'] != true) {
                            return;
                          }
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => Moderation(
                                repo: widget.repo as SupabaseRepository,
                                initial: moderation!,
                              ),
                            ),
                          );
                        },
                      ),
                    ListTile(
                      leading: const Icon(Icons.support_agent_outlined),
                      title: Text(
                        tr(
                          context,
                          'Support & grievance',
                          'സഹായവും പരാതികളും',
                        ),
                      ),
                      subtitle: const Text(
                        String.fromEnvironment(
                          'POKAM_SUPPORT_EMAIL',
                          defaultValue: 'Configured at release build',
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.logout_rounded),
                      onTap: () => guard(context, () async {
                        await PushService.instance.revoke(widget.repo);
                        await widget.repo.signOut();
                        selected = 0;
                        await refresh();
                      }),
                      title: Text(tr(context, 'Sign out', 'പുറത്തുകടക്കുക')),
                    ),
                    ListTile(
                      leading: const Icon(Icons.delete_outline),
                      onTap: erase,
                      title: Text(
                        tr(
                          context,
                          'Delete account and data',
                          'അക്കൗണ്ടും വിവരങ്ങളും ഇല്ലാതാക്കുക',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.repo.demo)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    tr(
                      context,
                      'Demo mode · data stays on this device',
                      'ഡെമോ മോഡ് · വിവരങ്ങൾ ഈ ഉപകരണത്തിൽ മാത്രം',
                    ),
                    style: const TextStyle(color: muted),
                  ),
                ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: line)),
        ),
        child: NavigationBar(
          selectedIndex: selected,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          height: 68,
          indicatorColor: lime,
          onDestinationSelected: (index) {
            if (index == 2) {
              create();
              return;
            }
            setState(() => selected = index);
            if (index == 4) {
              fetchAvatar();
              fetchModeration();
            }
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.explore_outlined),
              selectedIcon: const Icon(Icons.explore),
              label: tr(context, 'Discover', 'കണ്ടെത്തുക'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.calendar_today_outlined),
              selectedIcon: const Icon(Icons.calendar_today),
              label: tr(context, 'My plans', 'എന്റെ പ്ലാനുകൾ'),
            ),
            NavigationDestination(
              icon: Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: green,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.add_rounded, color: Colors.white),
              ),
              label: tr(context, 'Create', 'ഉണ്ടാക്കുക'),
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible:
                    ((home['unread_notifications'] as int?) ?? 0) > 0,
                label: Text('${home['unread_notifications'] ?? 0}'),
                child: const Icon(Icons.notifications_outlined),
              ),
              selectedIcon: const Icon(Icons.notifications),
              label: tr(context, 'Activity', 'അറിയിപ്പുകൾ'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline_rounded),
              selectedIcon: const Icon(Icons.person_rounded),
              label: tr(context, 'Profile', 'പ്രൊഫൈൽ'),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _ContactDialog extends StatefulWidget {
  const _ContactDialog({this.initial});
  final PokamData? initial;
  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  late final name = TextEditingController(
    text: widget.initial?['name'] as String?,
  );
  late final phone = TextEditingController(
    text: widget.initial?['phone'] as String?,
  );
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(context, 'Trusted contact', 'വിശ്വസ്ത കോൺടാക്റ്റ്')),
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: name,
            maxLength: 60,
            decoration: InputDecoration(labelText: tr(context, 'Name', 'പേര്')),
            validator: (value) => value?.trim().isNotEmpty == true
                ? null
                : tr(context, 'Enter a name', 'പേര് നൽകുക'),
          ),
          TextFormField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: tr(
                context,
                'Phone with country code',
                'രാജ്യ കോഡ് ഉൾപ്പെടെ ഫോൺ',
              ),
            ),
            validator: (value) =>
                RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(value?.trim() ?? '')
                ? null
                : tr(
                    context,
                    'Use a number like +919876543210',
                    '+919876543210 പോലുള്ള നമ്പർ നൽകുക',
                  ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr(context, 'Cancel', 'റദ്ദാക്കുക')),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, {
              'name': name.text.trim(),
              'phone': phone.text.trim(),
            });
          }
        },
        child: Text(tr(context, 'Save contact', 'കോൺടാക്റ്റ് സൂക്ഷിക്കുക')),
      ),
    ],
  );
}
