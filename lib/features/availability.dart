import 'package:material_ui/material_ui.dart';

import '../core/ui.dart';
import '../data/repository.dart';
import 'discover.dart';

class SmartAvailabilityScreen extends StatefulWidget {
  const SmartAvailabilityScreen({
    super.key,
    required this.repo,
    this.initial,
    this.openPlan,
  });

  final PokamRepository repo;
  final PokamData? initial;
  final ValueChanged<String>? openPlan;

  @override
  State<SmartAvailabilityScreen> createState() =>
      _SmartAvailabilityScreenState();
}

class _SmartAvailabilityScreenState extends State<SmartAvailabilityScreen> {
  late int durationHours = (widget.initial?['duration_hours'] as int?) ?? 2;
  late Set<String> activities = {
    for (final a
        in (widget.initial?['activities'] as List?) ??
            const ['chai', 'study', 'beach'])
      a.toString(),
  };
  late Set<String> languages = {
    for (final l
        in (widget.initial?['languages'] as List?) ?? const ['en', 'ml'])
      l.toString(),
  };
  late int radiusKm = (widget.initial?['radius_km'] as int?) ?? 5;
  late String maxCost = (widget.initial?['max_cost'] as String?) ?? '300_plus';
  late bool inviteOptIn = widget.initial?['invite_opt_in'] != false;
  late DateTime? expiresAt = DateTime.tryParse(
    widget.initial?['expires_at'] as String? ?? '',
  );
  List<PokamData> matches = [];
  bool loadingMatches = true;
  bool busy = false;

  bool get isActive => expiresAt?.isAfter(DateTime.now()) ?? false;

  @override
  void initState() {
    super.initState();
    loadMatches();
  }

  Future<void> loadMatches() async {
    setState(() => loadingMatches = true);
    try {
      final res = await widget.repo.run('availability_matches');
      if (!mounted) return;
      setState(() {
        matches = rows(res['matches']);
        loadingMatches = false;
      });
    } catch (_) {
      if (mounted) setState(() => loadingMatches = false);
    }
  }

  Future<void> save(bool enable) async {
    if (enable && activities.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              context,
              'Choose at least one activity.',
              'കുറഞ്ഞത് ഒരു ആക്റ്റിവിറ്റി എങ്കിലും തിരഞ്ഞെടുക്കുക.',
            ),
          ),
        ),
      );
      return;
    }
    setState(() => busy = true);
    await guard(context, () async {
      final res = await widget.repo.run('set_availability', {
        'enabled': enable,
        'duration_hours': durationHours,
        'activities': activities.toList(),
        'languages': languages.isEmpty ? ['en', 'ml'] : languages.toList(),
        'radius_km': radiusKm,
        'max_cost': maxCost,
        'invite_opt_in': inviteOptIn,
      });
      final rawExp = res['expires_at'] as String?;
      if (mounted) {
        setState(
          () => expiresAt = rawExp != null ? DateTime.tryParse(rawExp) : null,
        );
      }
      await loadMatches();
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SecondaryAppBar(
        title: tr(context, "I'm Free Now", 'ഞാൻ ഇപ്പോൾ ഒഴിവാണ്'),
      ),
      body: RefreshIndicator(
        onRefresh: loadMatches,
        child: Content(
          children: [
            Panel(
              tone: isActive ? green : mint,
              child: Row(
                children: [
                  IconTile(
                    Icons.bolt_rounded,
                    tone: isActive ? lime : Colors.white,
                    color: ink,
                    size: 48,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (isActive) ...[
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: lime,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                isActive
                                    ? tr(
                                        context,
                                        'You’re free right now',
                                        'നിങ്ങൾ ഇപ്പോൾ ഒഴിവാണ്',
                                      )
                                    : tr(
                                        context,
                                        'Set your free window',
                                        'ഒഴിവുള്ള സമയം തിരഞ്ഞെടുക്കുക',
                                      ),
                                style: TextStyle(
                                  fontFamily: displayFont,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: isActive ? Colors.white : ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isActive && expiresAt != null
                              ? '${tr(context, 'Active until', 'സജീവം')} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(expiresAt!.toLocal()))}'
                              : tr(
                                  context,
                                  'Get matched with open plans nearby.',
                                  'സമീപത്തുള്ള ഓപ്പൺ പ്ലാനുകൾ കണ്ടെത്തൂ.',
                                ),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isActive
                                ? Colors.white.withValues(alpha: 0.85)
                                : muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(context, 'How long are you free?', 'എത്ര സമയം?'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final h in const [1, 2, 4])
                        PokamChip(
                          selected: durationHours == h,
                          label: '$h ${tr(context, 'hr', 'മണിക്കൂർ')}',
                          onSelected: () => setState(() => durationHours = h),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr(context, 'What sounds good?', 'പ്രവർത്തനങ്ങൾ'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final key in categories.keys)
                        PokamChip(
                          icon: categories[key]!.$3,
                          selected: activities.contains(key),
                          label: categoryName(context, key),
                          onSelected: () => setState(() {
                            if (activities.contains(key)) {
                              activities.remove(key);
                            } else {
                              activities.add(key);
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr(context, 'Distance', 'ദൂരം'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final km in const [1, 3, 5, 10, 25])
                        PokamChip(
                          selected: radiusKm == km,
                          label: '$km km',
                          onSelected: () => setState(() => radiusKm = km),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr(context, 'Budget', 'ബജറ്റ്'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final c in const [
                        'free',
                        'under_100',
                        '100_300',
                        '300_plus',
                      ])
                        PokamChip(
                          selected: maxCost == c,
                          label: c == '300_plus'
                              ? tr(context, 'Any', 'ഏതും')
                              : costLabel(context, c),
                          onSelected: () => setState(() => maxCost = c),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: line),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      PokamChip(
                        selected: languages.contains('en'),
                        label: 'English',
                        onSelected: () => setState(() {
                          if (languages.contains('en')) {
                            languages.remove('en');
                          } else {
                            languages.add('en');
                          }
                        }),
                      ),
                      PokamChip(
                        selected: languages.contains('ml'),
                        label: 'മലയാളം',
                        onSelected: () => setState(() {
                          if (languages.contains('ml')) {
                            languages.remove('ml');
                          } else {
                            languages.add('ml');
                          }
                        }),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: inviteOptIn,
                    onChanged: (v) => setState(() => inviteOptIn = v),
                    title: Text(
                      tr(
                        context,
                        'Allow hosts to invite me',
                        'ഹോസ്റ്റുകൾക്ക് ക്ഷണിക്കാൻ അനുവദിക്കുക',
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: busy ? null : () => save(true),
                          child: Text(
                            isActive
                                ? tr(
                                    context,
                                    'Update availability',
                                    'അപ്ഡേറ്റ് ചെയ്യുക',
                                  )
                                : tr(
                                    context,
                                    'Set free now',
                                    'ഒഴിവുണ്ടെന്ന് അറിയിക്കുക',
                                  ),
                          ),
                        ),
                      ),
                      if (isActive) ...[
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: busy ? null : () => save(false),
                          child: Text(tr(context, 'Stop', 'നിർത്തുക')),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr(
                context,
                'Compatible plans right now',
                'ഇപ്പോൾ യോജിക്കുന്ന പ്ലാനുകൾ',
              ),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (loadingMatches)
              const SkeletonList(count: 2, padding: 0)
            else if (matches.isEmpty)
              Panel(
                child: Text(
                  tr(
                    context,
                    'No matching plans in your window yet. Try expanding your radius or create a plan.',
                    'ഈ സമയത്ത് യോജിക്കുന്ന പ്ലാനുകളില്ല. ദൂരം കൂട്ടുകയോ പുതിയ പ്ലാൻ ഉണ്ടാക്കുകയോ ചെയ്യുക.',
                  ),
                ),
              )
            else
              for (final m in matches) ...[
                Panel(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      categories[m['category']]?.$3 ?? Icons.event_outlined,
                      color: green,
                    ),
                    title: Text(
                      (m['title'] as String?) ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${m['area_name']} · ${planTime(context, starts(m))} · ~${m['distance_km'] ?? '?'} km',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      final pid = m['id'] as String?;
                      if (pid != null && widget.openPlan != null) {
                        Navigator.pop(context);
                        widget.openPlan!(pid);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
          ],
        ),
      ),
    );
  }
}
