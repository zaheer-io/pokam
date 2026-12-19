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
  bool busy = false;

  Future<void> run(String action, String id, {bool enabled = true}) async {
    setState(() => busy = true);
    await guard(context, () async {
      await widget.repo.moderate(action: action, target: id, enabled: enabled);
      final fresh = await widget.repo.moderate();
      if (mounted) setState(() => queue = fresh);
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr(context, 'Moderation', 'മോഡറേഷൻ'))),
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
            child: Text(
              '${queue['profiles']} ${tr(context, 'profiles', 'പ്രൊഫൈലുകൾ')} · '
              '${queue['plans_today']} ${tr(context, 'plans today', 'ഇന്നത്തെ പ്ലാനുകൾ')} · '
              '${queue['report_count']} ${tr(context, 'pending reports', 'പരിശോധിക്കാനുള്ള റിപ്പോർട്ടുകൾ')}',
            ),
          ),
          for (final report in rows(queue['reports'])) ...[
            const SizedBox(height: 10),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (report['title'] ?? report['name']) as String,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(report['reason'] as String),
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
