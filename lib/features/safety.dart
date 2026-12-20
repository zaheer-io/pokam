import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/ui.dart';
import '../data/repository.dart';
import 'account.dart' show normalizePhone;

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key, required this.repo});
  final PokamRepository repo;
  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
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
      final res = await widget.repo.run('my_reports');
      if (!mounted) return;
      setState(() {
        items = rows(res['reports']);
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> appeal(PokamData report) async {
    final controller = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Appeal report decision', 'അപ്പീൽ സമർപ്പിക്കുക')),
        content: TextField(
          controller: controller,
          maxLength: 300,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: tr(ctx, 'Why should we re-review?', 'കാരണം എഴുതുക'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr(ctx, 'Cancel', 'റദ്ദാക്കുക')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(tr(ctx, 'Submit appeal', 'അപ്പീൽ അയയ്ക്കുക')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (note == null || note.isEmpty || !mounted) return;
    setState(() => busy = true);
    await guard(context, () async {
      await widget.repo.run('appeal_report', {
        'report_id': report['id'],
        'note': note,
      });
      await load();
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SecondaryAppBar(
        title: tr(context, 'My reports', 'എന്റെ റിപ്പോർട്ടുകൾ'),
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: loading
            ? const SingleChildScrollView(child: SkeletonList(count: 4))
            : items.isEmpty
            ? Content(
                children: [
                  ScreenIntro(
                    icon: Icons.shield_outlined,
                    tone: mint,
                    title: tr(context, 'No reports yet', 'റിപ്പോർട്ടുകളില്ല'),
                    subtitle: tr(
                      context,
                      'Reports you submit will appear here.',
                      'നിങ്ങളുടെ റിപ്പോർട്ടുകൾ ഇവിടെ കാണാം.',
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final r = items[index];
                  final status = (r['status'] as String?) ?? 'pending';
                  final canAppeal = [
                    'reviewed',
                    'actioned',
                    'dismissed',
                  ].contains(status);
                  return Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${(r['category'] ?? 'other').toString().toUpperCase()} · $status',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              (r['severity'] ?? 'low').toString().toUpperCase(),
                              style: const TextStyle(
                                fontSize: 11,
                                color: muted,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        if (r['resolution_note'] is String &&
                            (r['resolution_note'] as String).isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text('${r['resolution_note']}'),
                        ],
                        if (r['appeal_note'] is String &&
                            (r['appeal_note'] as String).isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            '${tr(context, 'Appeal:', 'അപ്പീൽ:')} ${r['appeal_note']}',
                            style: const TextStyle(color: muted),
                          ),
                        ],
                        if (canAppeal) ...[
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: busy ? null : () => appeal(r),
                            child: Text(
                              tr(
                                context,
                                'Request re-review',
                                'വീണ്ടും പരിശോധിക്കുക',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class TrustedContactsScreen extends StatefulWidget {
  const TrustedContactsScreen({super.key, required this.repo});
  final PokamRepository repo;
  @override
  State<TrustedContactsScreen> createState() => _TrustedContactsScreenState();
}

class _TrustedContactsScreenState extends State<TrustedContactsScreen> {
  final nameCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final form = GlobalKey<FormState>();
  List<PokamData> contacts = [];
  bool loading = true, busy = false, failed = false, adding = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final res = await widget.repo.run('trusted_contacts');
      if (mounted) setState(() => contacts = rows(res['contacts']));
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> add() async {
    if (busy || form.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    await guard(context, () async {
      await widget.repo.run('add_trusted_contact', {
        'name': nameCtrl.text.trim(),
        'phone': normalizePhone(phoneCtrl.text)!,
      });
      if (!mounted) return;
      nameCtrl.clear();
      phoneCtrl.clear();
      setState(() => adding = false);
      await load();
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> remove(PokamData contact) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (sheet) => AlertDialog(
        title: Text(tr(sheet, 'Remove this contact?', 'കോൺടാക്റ്റ് നീക്കണോ?')),
        content: Text(contact['name'] as String),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(sheet, false),
            child: Text(tr(sheet, 'Cancel', 'റദ്ദാക്കുക')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(sheet, true),
            child: Text(tr(sheet, 'Remove', 'നീക്കുക')),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true || busy) return;
    setState(() => busy = true);
    await guard(context, () async {
      await widget.repo.run('delete_trusted_contact', {
        'contact_id': contact['id'],
      });
      if (mounted) await load();
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SecondaryAppBar(
      title: tr(context, 'Trusted contacts', 'വിശ്വസ്ത കോൺടാക്റ്റുകൾ'),
    ),
    body: RefreshIndicator(
      onRefresh: load,
      child: Content(
        children: [
          ScreenIntro(
            icon: Icons.shield_outlined,
            tone: peach,
            title: tr(
              context,
              'Check in with someone you trust',
              'വിശ്വസിക്കുന്ന ഒരാളെ വിവരമറിയിക്കുക',
            ),
            subtitle: tr(
              context,
              'On a confirmed plan, use Need help to open an SMS draft. You choose who receives it and send it yourself.',
              'ചേർന്ന പ്ലാനിൽ സഹായം വേണോ എന്നത് ഉപയോഗിച്ച് എസ്എംഎസ് തയ്യാറാക്കാം. ആർക്കാണ് അയയ്ക്കേണ്ടതെന്ന് നിങ്ങൾ തീരുമാനിക്കും.',
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            tone: mint,
            child: Text(
              tr(
                context,
                'Contacts are private. Pokam sends them no automatic messages or location updates.',
                'കോൺടാക്റ്റുകൾ സ്വകാര്യമാണ്. പോകാം സ്വയം സന്ദേശങ്ങളോ ലൊക്കേഷൻ വിവരങ്ങളോ അയയ്ക്കില്ല.',
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (loading)
            const SkeletonList(count: 3, padding: 0)
          else if (failed) ...[
            Text(
              tr(
                context,
                'Could not load your contacts.',
                'കോൺടാക്റ്റുകൾ ലോഡ് ചെയ്യാനായില്ല.',
              ),
            ),
            TextButton(
              onPressed: load,
              child: Text(tr(context, 'Try again', 'വീണ്ടും ശ്രമിക്കുക')),
            ),
          ] else ...[
            Text(
              tr(
                context,
                'Saved contacts · ${contacts.length}/5',
                'സൂക്ഷിച്ച കോൺടാക്റ്റുകൾ · ${contacts.length}/5',
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            for (final contact in contacts) ...[
              Panel(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: const IconTile(Icons.person_outline, tone: lilac),
                  title: Text(contact['name'] as String),
                  subtitle: Text(contact['phone'] as String),
                  trailing: IconButton(
                    onPressed: busy ? null : () => remove(contact),
                    tooltip: tr(
                      context,
                      'Remove contact',
                      'കോൺടാക്റ്റ് നീക്കുക',
                    ),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (!adding && contacts.length < 5)
              FilledButton.icon(
                onPressed: busy ? null : () => setState(() => adding = true),
                icon: const Icon(Icons.person_add_alt_outlined),
                label: Text(tr(context, 'Add contact', 'കോൺടാക്റ്റ് ചേർക്കുക')),
              ),
            if (adding)
              Panel(
                child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: nameCtrl,
                        maxLength: 60,
                        enabled: !busy,
                        validator: (value) => (value?.trim().isEmpty ?? true)
                            ? tr(context, 'Enter a name', 'പേര് നൽകുക')
                            : null,
                        decoration: InputDecoration(
                          labelText: tr(context, 'Name', 'പേര്'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        enabled: !busy,
                        validator: (value) =>
                            normalizePhone(value ?? '') == null
                            ? tr(
                                context,
                                'Enter a number with country code',
                                'രാജ്യ കോഡോടുകൂടിയ നമ്പർ നൽകുക',
                              )
                            : null,
                        decoration: InputDecoration(
                          labelText: tr(context, 'Phone number', 'ഫോൺ നമ്പർ'),
                          hintText: '+91 98765 43210',
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: busy ? null : add,
                        child: Text(
                          tr(
                            context,
                            'Save contact',
                            'കോൺടാക്റ്റ് സൂക്ഷിക്കുക',
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() => adding = false),
                        child: Text(tr(context, 'Cancel', 'റദ്ദാക്കുക')),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    ),
  );
}

Future<void> showNeedHelpSheet(
  BuildContext context, {
  required PokamData plan,
  required List<PokamData> contacts,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheet) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(sheet, 'Need help?', 'സഹായം വേണോ?'),
            style: Theme.of(sheet).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              sheet,
              'Pokam does not run a live emergency dispatch. Use your SMS app or dial emergency services directly.',
              'പോക്കാം നേരിട്ട് എമർജൻസി സർവീസ് നൽകുന്നില്ല. എസ്എംഎസ് അല്ലെങ്കിൽ എമർജൻസി നമ്പർ നേരിട്ട് വിളിക്കുക.',
            ),
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => guard(sheet, () async {
              final failure = tr(
                sheet,
                'Unable to open phone app.',
                'ഫോൺ ആപ്പ് തുറക്കാനായില്ല.',
              );
              final uri = Uri(scheme: 'tel', path: '112');
              if (!await launchUrl(uri)) {
                throw StateError(failure);
              }
            }),
            icon: const Icon(Icons.call_outlined),
            label: Text(
              tr(sheet, 'Call emergency (112)', 'എമർജൻസി (112) വിളിക്കുക'),
            ),
          ),
          const SizedBox(height: 12),
          if (contacts.isEmpty)
            Text(
              tr(
                sheet,
                'Add trusted contacts in Profile to prepare a quick SMS draft.',
                'വേഗത്തിൽ എസ്എംഎസ് ഡ്രാഫ്റ്റ് തയ്യാറാക്കാൻ പ്രൊഫൈലിൽ വിശ്വസ്ത കോൺടാക്റ്റുകൾ ചേർക്കുക.',
              ),
            )
          else
            for (final c in contacts) ...[
              OutlinedButton.icon(
                onPressed: () => guard(sheet, () async {
                  final failure = tr(
                    sheet,
                    'Unable to open your SMS app.',
                    'എസ്എംഎസ് ആപ്പ് തുറക്കാനായില്ല.',
                  );
                  final body =
                      '${tr(sheet, 'Check-in from Pokam', 'പോക്കാം ചെക്ക്-ഇൻ')}: '
                      '${plan['title']} · ${plan['exact_place'] ?? plan['area_name']}';
                  final uri = Uri(
                    scheme: 'sms',
                    path: c['phone'] as String,
                    query: 'body=${Uri.encodeComponent(body)}',
                  );
                  if (!await launchUrl(uri)) {
                    throw StateError(failure);
                  }
                }),
                icon: const Icon(Icons.sms_outlined),
                label: Text(
                  '${tr(sheet, 'Open SMS draft', 'എസ്എംഎസ് ഡ്രാഫ്റ്റ് തുറക്കുക')} · ${c['name']}',
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    ),
  ),
);
