import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart'
    show HapticFeedback, SystemUiOverlayStyle, rootBundle;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/push_service.dart';
import 'core/location_service.dart';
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

const supportEmail = String.fromEnvironment('POKAM_SUPPORT_EMAIL');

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
                      fontFamily: displayFont,
                      color: Colors.white,
                      fontSize: 52,
                      fontWeight: FontWeight.w800,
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
  bool _sawOnboarding = false;
  bool _showWelcome = false;
  Object? error;
  int selected = 0;
  String myPlansTab = 'upcoming';
  ImageProvider? avatar;
  PokamData? moderation;
  StreamSubscription<AuthState>? authSubscription;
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
                  'Your session could not be restored. Sign in again.',
                  'സെഷൻ തുറക്കാനായില്ല. വീണ്ടും പ്രവേശിക്കുക.',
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
                  : rows(home['plans']).where((p) => p['id'] == planId).firstOrNull;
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
          reviewEnabled: home['meetup_review_enabled'] == true,
          privateNotes: widget.repo.demo || home['private_plan_notes'] == true,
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
        builder: (_) => CreatePlan(
          repo: widget.repo,
          template: template,
          approvalEnabled: false,
          privateNotes: widget.repo.demo || home['private_plan_notes'] == true,
        ),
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

  Future<void> chooseLocation() async {
    final picked = await Navigator.push<LocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initial: LocationResult.fromPayload(home['user_location']),
        ),
      ),
    );
    if (picked != null && mounted) {
      await guard(context, () async {
        final payload = picked.toPayload();
        await widget.repo.run('save_location', payload);
        if (mounted) {
          setState(() {
            home['user_location'] = payload;
          });
        }
        await refresh();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr(
                  context,
                  'Discovery area set to ${picked.displayName}',
                  'പ്രദേശം ${picked.displayName} ആയി സജ്ജീകരിച്ചു',
                ),
              ),
            ),
          );
        }
      });
    }
  }

  Future<void> settings() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (page) => Scaffold(
          appBar: SecondaryAppBar(title: tr(page, 'Settings', 'ക്രമീകരണങ്ങൾ')),
          body: Content(
            children: [
              ScreenIntro(
                icon: Icons.tune_rounded,
                tone: lilac,
                title: tr(
                  page,
                  'Account & preferences',
                  'അക്കൗണ്ടും ക്രമീകരണങ്ങളും',
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.phone_outlined),
                      title: Text(tr(page, 'Mobile number', 'മൊബൈൽ നമ്പർ')),
                      subtitle: Text(
                        widget.repo.phone ??
                            tr(
                              page,
                              'Add a verified number',
                              'സ്ഥിരീകരിച്ച നമ്പർ ചേർക്കുക',
                            ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.push<void>(
                          page,
                          MaterialPageRoute(
                            builder: (verification) => Scaffold(
                              appBar: SecondaryAppBar(
                                title: tr(
                                  verification,
                                  'Mobile number',
                                  'മൊബൈൽ നമ്പർ',
                                ),
                              ),
                              body: Content(
                                width: 440,
                                children: [
                                  Panel(
                                    child: PhoneVerification(
                                      repo: widget.repo,
                                      link: true,
                                      done: () async {
                                        if (verification.mounted) {
                                          Navigator.pop(verification);
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                        if (page.mounted) Navigator.pop(page);
                        await refresh();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: Text(
                        tr(page, 'Discovery area', 'പ്ലാനുകൾ തിരയുന്ന പ്രദേശം'),
                      ),
                      subtitle: Text(
                        LocationResult.fromPayload(home['user_location'])
                                ?.displayName ??
                            tr(
                              page,
                              'Choose an area or use GPS',
                              'പ്രദേശം തിരഞ്ഞെടുക്കുക അല്ലെങ്കിൽ ജിപിഎസ് ഉപയോഗിക്കുക',
                            ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.pop(page);
                        chooseLocation();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.language_outlined),
                      title: Text(tr(page, 'Language', 'ഭാഷ')),
                      subtitle: Text(tr(page, 'മലയാളം', 'English')),
                      onTap: widget.toggleLanguage,
                    ),
                    if (home['notifications_enabled'] == true)
                      ListTile(
                        leading: const Icon(Icons.notifications_outlined),
                        title: Text(tr(page, 'Notifications', 'അറിയിപ്പുകൾ')),
                        onTap: () => Navigator.push(
                          page,
                          MaterialPageRoute(
                            builder: (_) =>
                                NotificationPrefsScreen(repo: widget.repo),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.logout_rounded),
                      title: Text(tr(page, 'Sign out', 'പുറത്തുകടക്കുക')),
                      onTap: () async {
                        Navigator.pop(page);
                        if (!mounted) return;
                        await guard(context, () async {
                          await PushService.instance.revoke(widget.repo);
                          await widget.repo.signOut();
                          selected = 0;
                          await refresh();
                        });
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.delete_outline, color: danger),
                      title: Text(
                        tr(
                          page,
                          'Delete account and data',
                          'അക്കൗണ്ടും വിവരങ്ങളും ഇല്ലാതാക്കുക',
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(page);
                        erase();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> openTrustedContacts() async {
    if (home['safety_v2'] != true) {
      await contact();
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => TrustedContactsScreen(repo: widget.repo),
      ),
    );
    if (mounted) await refresh();
  }

  Future<void> confirmAdult() async {
    final now = DateTime.now();
    final born = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: tr(context, 'Enter your date of birth', 'ജനനത്തീയതി നൽകുക'),
    );
    if (!mounted || born == null) return;
    await guard(context, () async {
      await widget.repo.run('attest_adult', {
        'birth_date': born.toIso8601String().substring(0, 10),
      });
      await refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final profile = home['profile'] as PokamData?;
    if (loading) {
      return const Scaffold(body: SkeletonHome());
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
      _sawOnboarding = true;
      return _rootSwitcher(
        KeyedSubtree(
          key: const ValueKey('onboarding-root'),
          child: Onboarding(
            repo: widget.repo,
            done: refresh,
            toggleLanguage: widget.toggleLanguage,
          ),
        ),
      );
    }
    if (_sawOnboarding && !_showWelcome) {
      _sawOnboarding = false;
      _showWelcome = true;
    }
    if (_showWelcome) {
      final firstName = ((profile['name'] as String?) ?? '')
          .trim()
          .split(RegExp(r'\s+'))
          .first;
      return _rootSwitcher(
        _WelcomeTransition(
          key: const ValueKey('welcome-transition'),
          firstName: firstName,
          onDone: () {
            if (mounted) setState(() => _showWelcome = false);
          },
        ),
      );
    }
    if (home['adult_confirmation_required'] == true) {
      return Scaffold(
        appBar: AppBar(title: const Brand()),
        body: Content(
          width: 440,
          children: [
            ScreenIntro(
              icon: Icons.shield_outlined,
              tone: mint,
              title: tr(context, 'Confirm your age', 'പ്രായം സ്ഥിരീകരിക്കുക'),
              subtitle: tr(
                context,
                'This beta is for adults 18 and older. We save your birth year and confirmation, not your full birthday.',
                'ഈ ബീറ്റ 18 വയസ്സിനു മുകളിലുള്ളവർക്കാണ്. ജനനവർഷവും സ്ഥിരീകരണവും മാത്രം സൂക്ഷിക്കും.',
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: confirmAdult,
              child: Text(
                tr(context, 'Enter date of birth', 'ജനനത്തീയതി നൽകുക'),
              ),
            ),
            TextButton(
              onPressed: () => guard(context, () async {
                await widget.repo.signOut();
                await refresh();
              }),
              child: Text(tr(context, 'Sign out', 'പുറത്തുകടക്കുക')),
            ),
            TextButton(
              onPressed: erase,
              child: Text(
                tr(context, 'Delete account', 'അക്കൗണ്ട് ഇല്ലാതാക്കുക'),
              ),
            ),
          ],
        ),
      );
    }
    final now = DateTime.now();
    final mineAll =
        rows(home['plans'])
            .where(
              (plan) =>
                  plan['member_status'] != null ||
                  plan['invited'] == true ||
                  plan['interested'] == true ||
                  plan['waitlist_status'] != null,
            )
            .toList()
          ..sort((a, b) => starts(a).compareTo(starts(b)));
    bool isUpcoming(PokamData p) =>
        ['host', 'approved'].contains(p['member_status']) &&
        ['upcoming', 'waiting', 'ongoing'].contains(meetupPhase(p, now));
    bool isPast(PokamData p) =>
        ['past', 'completed', 'cancelled'].contains(meetupPhase(p, now));
    final mine = mineAll.where((plan) {
      return switch (myPlansTab) {
        'upcoming' => isUpcoming(plan),
        'hosted' => plan['member_status'] == 'host',
        'pending' =>
          plan['member_status'] == 'requested' ||
              plan['waitlist_status'] != null,
        'invites' => plan['invited'] == true,
        'saved' => plan['interested'] == true,
        'past' => isPast(plan),
        _ => true,
      };
    }).toList();
    return _rootSwitcher(
      PopScope(
        key: const ValueKey('dashboard-root'),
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
                      TextButton.icon(
                        onPressed: chooseLocation,
                        icon: const Icon(Icons.location_on_outlined, size: 17),
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 112),
                          child: Text(
                            LocationResult.fromPayload(home['user_location'])
                                    ?.displayName ??
                                tr(
                                  context,
                                  'Choose area',
                                  'പ്രദേശം തിരഞ്ഞെടുക്കുക',
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    if (selected == 4)
                      IconButton(
                        tooltip: tr(context, 'Settings', 'ക്രമീകരണങ്ങൾ'),
                        onPressed: settings,
                        icon: const Icon(Icons.settings_outlined),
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
                chooseLocation: chooseLocation,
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
                    Builder(
                      builder: (ctx) {
                        final nextPlan = mineAll
                            .where(
                              (p) =>
                                  starts(p).isAfter(now) &&
                                  (p['member_status'] == 'host' ||
                                      p['member_status'] == 'approved'),
                            )
                            .firstOrNull;
                        if (nextPlan == null) {
                          return ScreenIntro(
                            icon: Icons.event_available_rounded,
                            tone: lilac,
                            title: tr(ctx, 'Your plans', 'നിങ്ങളുടെ പ്ലാനുകൾ'),
                            subtitle: tr(
                              ctx,
                              'Meetups you host, join, or get invited to.',
                              'നിങ്ങൾ ഒരുക്കുന്ന, ചേരുന്ന, അല്ലെങ്കിൽ ക്ഷണം കിട്ടുന്ന പ്ലാനുകൾ.',
                            ),
                          );
                        }
                        final catKey = nextPlan['category'] as String?;
                        final catIcon =
                            categories[catKey]?.$3 ?? Icons.event_rounded;
                        final isHost = nextPlan['member_status'] == 'host';
                        return Panel(
                          tone: green,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => open(nextPlan),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: lime,
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                  child: Icon(catIcon, color: ink, size: 24),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr(
                                          ctx,
                                          isHost
                                              ? 'NEXT UP · HOSTING'
                                              : 'NEXT UP · GOING',
                                          isHost
                                              ? 'അടുത്തത് · ഹോസ്റ്റ്'
                                              : 'അടുത്തത് · പങ്കെടുക്കുന്നു',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.7,
                                          color: lime,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        nextPlan['title'] as String? ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: displayFont,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${planTime(ctx, starts(nextPlan))} · ${formatShortArea(nextPlan['area_name'] as String? ?? '')}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.white.withValues(
                                            alpha: 0.85,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 15,
                                  color: lime,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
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
                              mineAll.where(isUpcoming).length,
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
                            if (home['meetup_review_enabled'] == true)
                              (
                                'saved',
                                'Saved',
                                'സൂക്ഷിച്ചത്',
                                mineAll
                                    .where((p) => p['interested'] == true)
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
                              mineAll.where(isPast).length,
                            ),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                showCheckmark: false,
                                selectedColor: lime,
                                backgroundColor: Colors.white,
                                side: BorderSide(
                                  color: myPlansTab == tab.$1 ? ink : line,
                                ),
                                labelStyle: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: myPlansTab == tab.$1
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: ink,
                                ),
                                selected: myPlansTab == tab.$1,
                                label: Text(
                                  tab.$4 > 0
                                      ? '${tr(context, tab.$2, tab.$3)} · ${tab.$4}'
                                      : tr(context, tab.$2, tab.$3),
                                ),
                                onSelected: (_) =>
                                    setState(() => myPlansTab = tab.$1),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    for (final p in rows(home['cancellations']))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Panel(
                          tone: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const IconTile(
                                Icons.event_busy_rounded,
                                tone: Color(0xFFFDECEC),
                                color: danger,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p['title'] as String,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      tr(
                                        context,
                                        'Cancelled by host',
                                        'ഹോസ്റ്റ് റദ്ദാക്കി',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: danger,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (mine.isEmpty && rows(home['cancellations']).isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Column(
                          children: [
                            Image.asset(
                              'assets/pokam/empty_my_plans.png',
                              width: 220,
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              switch (myPlansTab) {
                                'upcoming' => tr(
                                  context,
                                  'No upcoming plans yet',
                                  'വരാനിരിക്കുന്ന പ്ലാനുകളില്ല',
                                ),
                                'hosted' => tr(
                                  context,
                                  'You haven’t hosted a plan yet',
                                  'നിങ്ങൾ ഇതുവരെ പ്ലാൻ ഉണ്ടാക്കിയിട്ടില്ല',
                                ),
                                'pending' => tr(
                                  context,
                                  'No pending requests',
                                  'കാത്തിരിക്കുന്ന അഭ്യർത്ഥനകളില്ല',
                                ),
                                'invites' => tr(
                                  context,
                                  'No invites right now',
                                  'ഇപ്പോൾ ക്ഷണങ്ങളൊന്നുമില്ല',
                                ),
                                'past' => tr(
                                  context,
                                  'No past plans yet',
                                  'കഴിഞ്ഞ പ്ലാനുകളില്ല',
                                ),
                                _ => tr(
                                  context,
                                  'Your plan list is empty',
                                  'നിങ്ങളുടെ പ്ലാൻ ലിസ്റ്റ് ശൂന്യമാണ്',
                                ),
                              },
                              style: const TextStyle(
                                fontFamily: displayFont,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                                color: ink,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              tr(
                                context,
                                'Plans you host, join, or get invited to\nwill show up here.',
                                'നിങ്ങൾ ഉണ്ടാക്കുന്നതോ ചേരുന്നതോ ആയ പ്ലാനുകൾ\nഇവിടെ കാണാം.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14.5,
                                height: 1.35,
                                color: muted,
                              ),
                            ),
                            const SizedBox(height: 22),
                            SizedBox(
                              height: 50,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: green,
                                  foregroundColor: Colors.white,
                                  shape: const StadiumBorder(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 28,
                                  ),
                                ),
                                onPressed: myPlansTab == 'hosted'
                                    ? create
                                    : () => setState(() => selected = 0),
                                icon: Icon(
                                  myPlansTab == 'hosted'
                                      ? Icons.add_rounded
                                      : Icons.explore_outlined,
                                  size: 20,
                                ),
                                label: Text(
                                  myPlansTab == 'hosted'
                                      ? tr(
                                          context,
                                          'Create a plan',
                                          'പ്ലാൻ ഉണ്ടാക്കുക',
                                        )
                                      : tr(
                                          context,
                                          'Explore nearby',
                                          'സമീപത്തുള്ളവ കാണുക',
                                        ),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            if (myPlansTab != 'hosted') ...[
                              const SizedBox(height: 10),
                              TextButton(
                                onPressed: create,
                                child: Text(
                                  tr(
                                    context,
                                    'Create a plan',
                                    'പ്ലാൻ ഉണ്ടാക്കുക',
                                  ),
                                  style: const TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w700,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ],
                          ],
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
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 40,
                        backgroundColor: mint,
                        backgroundImage:
                            avatar ??
                            const AssetImage(
                              'assets/pokam/avatar_placeholder.png',
                            ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile['name'] as String,
                              style: const TextStyle(
                                fontFamily: displayFont,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                height: 1.08,
                                letterSpacing: -0.5,
                                color: ink,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: mint,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.location_on_outlined,
                                        size: 13,
                                        color: green,
                                      ),
                                      const SizedBox(width: 3),
                                      Flexible(
                                        child: Text(
                                          formatShortArea(
                                            LocationResult.fromPayload(
                                                  home['user_location'],
                                                )?.displayName ??
                                                (profile['city'] as String),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: ink,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: green,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    profile['score'] == null
                                        ? tr(
                                            context,
                                            'New member',
                                            'പുതിയ അംഗം',
                                          )
                                        : '${profile['score']}% ${tr(context, 'show-up', 'ഹാജർ')}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: lime,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if ((profile['bio'] as String?)?.trim().isNotEmpty ??
                      false) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        profile['bio'] as String,
                        style: const TextStyle(fontSize: 13.5, color: muted),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _ProfileStat(
                          value:
                              '${home['profile_stats']?['hosted'] ?? mineAll.where((p) => p['member_status'] == 'host').length}',
                          label: tr(context, 'Hosted', 'നടത്തിയത്'),
                        ),
                      ),
                      Container(width: 1, height: 34, color: line),
                      Expanded(
                        child: _ProfileStat(
                          value:
                              '${home['profile_stats']?['attended'] ?? mineAll.where((p) => p['checked_in'] == true).length}',
                          label: tr(context, 'Check-ins', 'ചെക്ക്-ഇൻ'),
                        ),
                      ),
                      Container(width: 1, height: 34, color: line),
                      Expanded(
                        child: _ProfileStat(
                          value: '${home['connection_count'] ?? 0}',
                          label: tr(context, 'Connections', 'പരിചയക്കാർ'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 48,
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: ink,
                        side: const BorderSide(color: green, width: 1.3),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: edit,
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: Text(
                        tr(context, 'Edit profile', 'പ്രൊഫൈൽ തിരുത്തുക'),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Panel(
                    tone: peach,
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      leading: const IconTile(
                        Icons.shield_outlined,
                        tone: Colors.white,
                      ),
                      title: Text(
                        tr(
                          context,
                          'Trusted contacts',
                          'വിശ്വസ്ത കോൺടാക്റ്റുകൾ',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        tr(
                          context,
                          'Choose who you can text for help from a plan.',
                          'പ്ലാനിൽ നിന്ന് സഹായത്തിനായി സന്ദേശമയയ്ക്കാവുന്നവരെ തിരഞ്ഞെടുക്കുക.',
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: openTrustedContacts,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      tr(context, 'Interests', 'നിങ്ങളുടെ താൽപ്പര്യങ്ങൾ'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: muted,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final key in List<String>.from(
                        profile['interests'] as List,
                      ))
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: line),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (categories[key] != null) ...[
                                Icon(
                                  categories[key]!.$3,
                                  size: 16,
                                  color: green,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                categoryName(context, key),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      tr(context, 'Preferences', 'ക്രമീകരണങ്ങൾ'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: muted,
                      ),
                    ),
                  ),
                  Panel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          leading: const IconTile(
                            Icons.place_outlined,
                            tone: mint,
                            color: green,
                          ),
                          title: Text(
                            tr(
                              context,
                              'Discovery area',
                              'പ്ലാനുകൾ തിരയുന്ന പ്രദേശം',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            LocationResult.fromPayload(home['user_location'])
                                    ?.displayName ??
                                tr(
                                  context,
                                  'Choose an area or use GPS',
                                  'പ്രദേശം തിരഞ്ഞെടുക്കുക അല്ലെങ്കിൽ ജിപിഎസ് ഉപയോഗിക്കുക',
                                ),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: chooseLocation,
                        ),
                        const Divider(height: 1, indent: 70, color: line),
                        ListTile(
                          leading: const IconTile(
                            Icons.language_outlined,
                            tone: mint,
                            color: green,
                          ),
                          title: Text(
                            tr(context, 'Language', 'ഭാഷ'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(tr(context, 'മലയാളം', 'English')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: widget.toggleLanguage,
                        ),
                        if (home['notifications_enabled'] == true) ...[
                          const Divider(height: 1, indent: 70, color: line),
                          ListTile(
                            leading: const IconTile(
                              Icons.notifications_outlined,
                              tone: mint,
                              color: green,
                            ),
                            title: Text(
                              tr(context, 'Notifications', 'അറിയിപ്പുകൾ'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    NotificationPrefsScreen(repo: widget.repo),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      tr(context, 'Community & safety', 'സമൂഹവും സുരക്ഷയും'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: muted,
                      ),
                    ),
                  ),
                  Panel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        if (home['safety_v2'] == true) ...[
                          ListTile(
                            leading: const IconTile(
                              Icons.flag_outlined,
                              tone: lilac,
                            ),
                            title: Text(
                              tr(context, 'My reports', 'എന്റെ റിപ്പോർട്ടുകൾ'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    MyReportsScreen(repo: widget.repo),
                              ),
                            ),
                          ),
                          const Divider(height: 1, indent: 70, color: line),
                        ],
                        if (home['connections_enabled'] == true) ...[
                          ListTile(
                            leading: const IconTile(
                              Icons.group_outlined,
                              tone: lilac,
                            ),
                            title: Text(
                              tr(context, 'Mutual connections', 'പരിചയക്കാർ'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text('${home['connection_count'] ?? 0}'),
                            trailing: const Icon(Icons.chevron_right),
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
                          const Divider(height: 1, indent: 70, color: line),
                        ],
                        ListTile(
                          leading: const IconTile(
                            Icons.policy_outlined,
                            tone: lilac,
                          ),
                          title: Text(
                            tr(
                              context,
                              'Privacy and community rules',
                              'സ്വകാര്യതയും സമൂഹ ചട്ടങ്ങളും',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => showDialog<void>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(
                                tr(
                                  ctx,
                                  'Meeting safely',
                                  'സുരക്ഷിത കൂടിക്കാഴ്ച',
                                ),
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
                        if (moderation?['allowed'] == true &&
                            widget.repo is SupabaseRepository) ...[
                          const Divider(height: 1, indent: 70, color: line),
                          ListTile(
                            leading: const IconTile(
                              Icons.admin_panel_settings_outlined,
                              tone: lilac,
                            ),
                            title: Text(
                              tr(context, 'Moderation', 'മോഡറേഷൻ'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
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
                        ],
                        const Divider(height: 1, indent: 70, color: line),
                        ListTile(
                          leading: const IconTile(
                            Icons.support_agent_outlined,
                            tone: lilac,
                          ),
                          title: Text(
                            tr(
                              context,
                              'Support & grievance',
                              'സഹായവും പരാതികളും',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            supportEmail.isEmpty
                                ? tr(
                                    context,
                                    'Report a safety concern from a plan or chat.',
                                    'പ്ലാനിലോ ചാറ്റിലോ സുരക്ഷാ പ്രശ്നം റിപ്പോർട്ട് ചെയ്യാം.',
                                  )
                                : supportEmail,
                          ),
                          trailing: supportEmail.isEmpty
                              ? null
                              : const Icon(Icons.open_in_new),
                          onTap: supportEmail.isEmpty
                              ? null
                              : () {
                                  final error = tr(
                                    context,
                                    'Could not open your email app.',
                                    'ഇമെയിൽ ആപ്പ് തുറക്കാനായില്ല.',
                                  );
                                  guard(context, () async {
                                    if (!await launchUrl(
                                      Uri(scheme: 'mailto', path: supportEmail),
                                      mode: LaunchMode.externalApplication,
                                    )) {
                                      throw StateError(error);
                                    }
                                  });
                                },
                        ),
                      ],
                    ),
                  ),
                  if (widget.repo.demo)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Center(
                        child: Text(
                          tr(
                            context,
                            'Demo mode · data stays on this device',
                            'ഡെമോ മോഡ് · വിവരങ്ങൾ ഈ ഉപകരണത്തിൽ മാത്രം',
                          ),
                          style: const TextStyle(color: muted, fontSize: 12.5),
                        ),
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
              height: 72,
              labelTextStyle: WidgetStateProperty.resolveWith(
                (states) => TextStyle(
                  fontSize: 11,
                  fontWeight: states.contains(WidgetState.selected)
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: states.contains(WidgetState.selected) ? ink : muted,
                ),
              ),
              indicatorColor: lime,
              onDestinationSelected: (index) {
                HapticFeedback.lightImpact();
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
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: BorderRadius.circular(17),
                      boxShadow: [
                        BoxShadow(
                          color: green.withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      color: lime,
                      size: 27,
                    ),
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
      ),
    );
  }

  Widget _rootSwitcher(Widget child) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 520),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.97, end: 1.0).animate(animation),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
    ),
    child: child,
  );
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: const TextStyle(
          fontFamily: displayFont,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: muted,
        ),
      ),
    ],
  );
}

class _WelcomeTransition extends StatefulWidget {
  const _WelcomeTransition({
    super.key,
    required this.firstName,
    required this.onDone,
  });
  final String firstName;
  final VoidCallback onDone;

  @override
  State<_WelcomeTransition> createState() => _WelcomeTransitionState();
}

class _WelcomeTransitionState extends State<_WelcomeTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1650),
  );
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller.forward().whenComplete(_finish);
  }

  void _finish() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final greeting = widget.firstName.isEmpty
        ? tr(context, 'You’re all set!', 'എല്ലാം തയ്യാറാണ്!')
        : tr(
            context,
            'You’re all set, ${widget.firstName}!',
            'എല്ലാം തയ്യാറാണ്, ${widget.firstName}!',
          );
    const overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: green,
      systemNavigationBarIconBrightness: Brightness.light,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: green,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final t = _controller.value;
                    final logoOpacity = Curves.easeOut.transform(
                      (t / 0.25).clamp(0.0, 1.0),
                    );
                    final logoScale =
                        0.82 +
                        0.18 *
                            Curves.easeOutBack.transform(
                              (t / 0.35).clamp(0.0, 1.0),
                            );
                    final wordmarkOpacity = Curves.easeOut.transform(
                      ((t - 0.14) / 0.26).clamp(0.0, 1.0),
                    );
                    final welcomeProgress = Curves.easeOutCubic.transform(
                      ((t - 0.24) / 0.30).clamp(0.0, 1.0),
                    );
                    final supportOpacity = Curves.easeOut.transform(
                      ((t - 0.38) / 0.26).clamp(0.0, 1.0),
                    );
                    final loaderOpacity = Curves.easeOut.transform(
                      ((t - 0.44) / 0.22).clamp(0.0, 1.0),
                    );
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // 1. Pokam animated logo (isolated inside its own box)
                        Opacity(
                          opacity: logoOpacity,
                          child: Transform.scale(
                            scale: logoScale,
                            child: SizedBox(
                              width: 96,
                              height: 96,
                              child: Center(
                                child: Container(
                                  width: 84,
                                  height: 84,
                                  decoration: BoxDecoration(
                                    color: lime,
                                    borderRadius: BorderRadius.circular(26),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.18,
                                        ),
                                        blurRadius: 20,
                                        offset: const Offset(0, 8),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.arrow_outward_rounded,
                                    color: green,
                                    size: 46,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        // 2. Pokam wordmark
                        Opacity(
                          opacity: wordmarkOpacity,
                          child: const Text(
                            'pokam',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: displayFont,
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        // 3. Personalized welcome message
                        Opacity(
                          opacity: welcomeProgress,
                          child: Transform.translate(
                            offset: Offset(0, (1.0 - welcomeProgress) * 14),
                            child: Text(
                              greeting,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: displayFont,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                                color: lime,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // 4. Supporting message
                        Opacity(
                          opacity: supportOpacity,
                          child: Text(
                            tr(
                              context,
                              'Finding open plans nearby…',
                              'സമീപത്തുള്ള പ്ലാനുകൾ കണ്ടെത്തുന്നു…',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        // 5. Loading indicator in its own separate container below text
                        Opacity(
                          opacity: loaderOpacity,
                          child: SizedBox(
                            width: 140,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: Curves.easeInOut.transform(t),
                                minHeight: 4,
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.18,
                                ),
                                color: lime,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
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
