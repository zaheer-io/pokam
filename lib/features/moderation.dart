import 'package:material_ui/material_ui.dart';

import '../core/ui.dart';
import '../data/repository.dart';

class Moderation extends StatefulWidget {
  const Moderation({super.key, required this.repo, required this.initial});
  final SupabaseRepository repo;
  final PokamData initial;
  @override
  State<Moderation> createState() => _ModerationState();
}

class _ModerationState extends State<Moderation> {
  late PokamData queue = widget.initial;
  PokamData? health;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    loadHealth();
  }

  Future<void> loadHealth() async {
    try {
      final res = await widget.repo.opsHealth();
      if (mounted && res['allowed'] == true) {
        setState(() => health = res);
      }
    } catch (_) {
      // Optional diagnostics RPC may not yet be applied in older environments.
    }
  }

  Future<void> run(String action, String id, {bool enabled = true}) async {
    final controller = TextEditingController();
    final note = action == 'queue'
        ? null
        : await showDialog<String>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(tr(ctx, 'Moderation note', 'മോഡറേഷൻ കുറിപ്പ്')),
              content: TextField(
                controller: controller,
                maxLength: 300,
                decoration: InputDecoration(
                  labelText: tr(
                    ctx,
                    'Reason (optional)',
                    'കാരണം (നിർബന്ധമില്ല)',
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr(ctx, 'Cancel', 'റദ്ദാക്കുക')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, controller.text.trim()),
                  child: Text(tr(ctx, 'Confirm', 'ഉറപ്പാക്കുക')),
                ),
              ],
            ),
          );
    controller.dispose();
    if (action != 'queue' && note == null) return;
    if (!mounted) return;
    setState(() => busy = true);
    await guard(context, () async {
      await widget.repo.moderateV2(
        action: action,
        target: id,
        enabled: enabled,
        note: note,
      );
      final fresh = await widget.repo.moderateV2();
      if (mounted) setState(() => queue = fresh);
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SecondaryAppBar(title: tr(context, 'Moderation', 'മോഡറേഷൻ')),
    body: Content(
      children: [
        if (queue['allowed'] != true)
          Text(
            tr(
              context,
              'Moderation access is unavailable.',
              'മോഡറേഷൻ ലഭ്യമല്ല.',
            ),
          )
        else ...[
          Panel(
            tone: peach,
            child: Text(
              '${queue['profiles']} ${tr(context, 'profiles', 'പ്രൊഫൈലുകൾ')} · '
              '${queue['plans_today']} ${tr(context, 'plans today', 'ഇന്നത്തെ പ്ലാനുകൾ')} · '
              '${queue['report_count']} ${tr(context, 'pending reports', 'പരിശോധിക്കാനുള്ള റിപ്പോർട്ടുകൾ')}',
            ),
          ),
          if (health != null) ...[
            const SizedBox(height: 8),
            Panel(
              child: Text(
                '${tr(context, 'Ops health', 'സിസ്റ്റം ആരോഗ്യം')}: '
                '${health!['outbox_pending']} ${tr(context, 'pending outbox', 'പെൻഡിങ്')} · '
                '${health!['outbox_failed']} ${tr(context, 'failed', 'പരാജയപ്പെട്ടവ')} · '
                '${health!['high_severity_reports']} ${tr(context, 'high severity', 'ഗുരുതര റിപ്പോർട്ടുകൾ')} · '
                '${health!['active_device_tokens']} ${tr(context, 'tokens', 'ടോക്കണുകൾ')}',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ),
          ],
          for (final report in rows(queue['reports'])) ...[
            const SizedBox(height: 10),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          (report['title'] ??
                                  report['name'] ??
                                  'Message report')
                              as String,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (report['severity'] != null)
                        Text(
                          (report['severity'] as String).toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            color: muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  Text(report['reason'] as String),
                  if (report['appeal_note'] is String &&
                      (report['appeal_note'] as String).isNotEmpty)
                    Text(
                      '${tr(context, 'Appeal:', 'അപ്പീൽ:')} ${report['appeal_note']}',
                      style: const TextStyle(color: muted),
                    ),
                  Wrap(
                    spacing: 6,
                    children: [
                      if (report['target_plan_id'] case final String plan)
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => run(
                                  'plan',
                                  plan,
                                  enabled: report['hidden'] != true,
                                ),
                          child: Text(
                            report['hidden'] == true
                                ? tr(
                                    context,
                                    'Restore plan',
                                    'പ്ലാൻ പുനഃസ്ഥാപിക്കുക',
                                  )
                                : tr(context, 'Hide plan', 'പ്ലാൻ മറയ്ക്കുക'),
                          ),
                        ),
                      if (report['target_user_id'] case final String user)
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => run(
                                  'user',
                                  user,
                                  enabled: report['banned'] != true,
                                ),
                          child: Text(
                            report['banned'] == true
                                ? tr(
                                    context,
                                    'Restore account',
                                    'അക്കൗണ്ട് പുനഃസ്ഥാപിക്കുക',
                                  )
                                : tr(
                                    context,
                                    'Suspend account',
                                    'അക്കൗണ്ട് താൽക്കാലികമായി തടയുക',
                                  ),
                          ),
                        ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => run('review', report['id'] as String),
                        child: Text(
                          tr(
                            context,
                            'Mark reviewed',
                            'പരിശോധിച്ചതായി അടയാളപ്പെടുത്തുക',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ],
    ),
  );
}
