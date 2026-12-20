import 'package:material_ui/material_ui.dart';

import '../core/ui.dart';
import '../data/repository.dart';

class ConnectionsScreen extends StatefulWidget {
  const ConnectionsScreen({super.key, required this.repo});
  final PokamRepository repo;

  @override
  State<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<ConnectionsScreen> {
  List<PokamData> items = [];
  bool loading = true;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final res = await widget.repo.run('connections');
      if (!mounted) return;
      setState(() {
        items = rows(res['connections']);
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> disconnect(String userId) async {
    setState(() => busy = true);
    await guard(context, () async {
      await widget.repo.run('remove_connection', {'user_id': userId});
      await load();
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SecondaryAppBar(title: tr(context, 'Connections', 'പരിചയക്കാർ')),
      body: RefreshIndicator(
        onRefresh: load,
        child: loading
            ? const SingleChildScrollView(child: SkeletonList(count: 4))
            : items.isEmpty
            ? Content(
                children: [
                  ScreenIntro(
                    icon: Icons.people_outline,
                    tone: lilac,
                    title: tr(context, 'Meet again', 'വീണ്ടും കാണാം'),
                    subtitle: tr(
                      context,
                      'A connection appears when you both choose to meet again after a plan.',
                      'ഒരു പ്ലാനിന് ശേഷം ഇരുവരും വീണ്ടും കാണാൻ തിരഞ്ഞെടുത്താൽ പരിചയം ഇവിടെ കാണാം.',
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final c = items[index];
                  return Panel(
                    child: Row(
                      children: [
                        const CircleAvatar(child: Icon(Icons.person_outline)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (c['name'] as String?) ?? '',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                (c['city'] as String?) ?? '',
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => disconnect(c['user_id'] as String),
                          child: Text(tr(context, 'Remove', 'നീക്കം')),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

Future<PokamData?> showFeedbackSheet(
  BuildContext context, {
  required List<PokamData> people,
}) => showModalBottomSheet<PokamData>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _FeedbackSheet(people: people),
);

class _FeedbackSheet extends StatefulWidget {
  const _FeedbackSheet({required this.people});
  final List<PokamData> people;

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  bool attended = true;
  bool matchedDescription = true;
  bool feltComfortable = true;
  bool wouldJoinAgain = true;
  bool hadSafetyIssue = false;
  final Set<String> meetAgain = {};

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(
                context,
                'Post-meetup feedback',
                'കൂടിക്കാഴ്ചയ്ക്ക് ശേഷമുള്ള അഭിപ്രായം',
              ),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: attended,
              onChanged: (v) => setState(() => attended = v),
              title: Text(
                tr(context, 'Did you attend?', 'നിങ്ങൾ പങ്കെടുത്തോ?'),
              ),
            ),
            if (attended) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: matchedDescription,
                onChanged: (v) => setState(() => matchedDescription = v),
                title: Text(
                  tr(
                    context,
                    'Matched description?',
                    'വിവരണത്തിന് അനുസൃതമായിരുന്നോ?',
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: feltComfortable,
                onChanged: (v) => setState(() => feltComfortable = v),
                title: Text(
                  tr(
                    context,
                    'Did you feel comfortable?',
                    'സുരക്ഷിതമായി തോന്നിയോ?',
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: wouldJoinAgain,
                onChanged: (v) => setState(() => wouldJoinAgain = v),
                title: Text(
                  tr(
                    context,
                    'Would join similar plan?',
                    'ഇതുപോലുള്ള പ്ലാനിൽ വീണ്ടും ചേരുമോ?',
                  ),
                ),
              ),
              if (widget.people.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  tr(
                    context,
                    'Meet again? (private — only shared if mutual)',
                    'വീണ്ടും കാണണോ? (സ്വകാര്യമാണ് — ഇരുവരും തിരഞ്ഞെടുത്താൽ മാത്രം)',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final p in widget.people)
                      FilterChip(
                        selected: meetAgain.contains(p['user_id']),
                        label: Text((p['name'] as String?) ?? ''),
                        onSelected: (v) => setState(() {
                          final id = p['user_id'] as String;
                          if (v) {
                            meetAgain.add(id);
                          } else {
                            meetAgain.remove(id);
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: hadSafetyIssue,
              onChanged: (v) => setState(() => hadSafetyIssue = v),
              title: Text(
                tr(
                  context,
                  'Was there a safety issue?',
                  'സുരക്ഷാ പ്രശ്നമുണ്ടായിരുന്നോ?',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context, {
                'attended': attended,
                'matched_description': matchedDescription,
                'felt_comfortable': feltComfortable,
                'would_join_again': wouldJoinAgain,
                'had_safety_issue': hadSafetyIssue,
                'meet_again_ids': meetAgain.toList(),
              }),
              child: Text(tr(context, 'Submit feedback', 'സമർപ്പിക്കുക')),
            ),
          ],
        ),
      ),
    );
  }
}
