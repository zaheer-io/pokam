import 'package:material_ui/material_ui.dart';

import '../core/ui.dart';
import '../data/repository.dart';

class NotificationsInbox extends StatefulWidget {
  const NotificationsInbox({
    super.key,
    required this.repo,
    this.openPlan,
    this.isRootTab = false,
  });
  final PokamRepository repo;
  final ValueChanged<String>? openPlan;
  final bool isRootTab;

  @override
  State<NotificationsInbox> createState() => _NotificationsInboxState();
}

class _NotificationsInboxState extends State<NotificationsInbox> {
  List<PokamData> items = [];
  bool loading = true;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final res = await widget.repo.run('notifications');
      if (!mounted) return;
      setState(() {
        items = rows(res['notifications']);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> markAllRead() async {
    setState(() => busy = true);
    await guard(context, () async {
      await widget.repo.run('read_notification', {'all': true});
      await load();
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> openItem(PokamData item) async {
    if (item['read_at'] == null) {
      final prev = item['read_at'];
      setState(() {
        item['read_at'] = DateTime.now().toUtc().toIso8601String();
      });
      try {
        await widget.repo.run('read_notification', {'id': item['id']});
      } catch (e) {
        if (mounted) {
          setState(() => item['read_at'] = prev);
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(e.toString())));
        }
        return;
      }
    }
    final pid = item['plan_id'] as String?;
    if (pid != null && widget.openPlan != null && mounted) {
      if (!widget.isRootTab) Navigator.pop(context);
      widget.openPlan!(pid);
    }
  }

  String dayGroup(BuildContext context, PokamData item) {
    final created = DateTime.tryParse(item['created_at'] as String? ?? '')
        ?.toLocal();
    if (created == null) return tr(context, 'Earlier', 'മുമ്പുള്ളവ');
    final now = DateTime.now();
    if (DateUtils.isSameDay(created, now)) return tr(context, 'Today', 'ഇന്ന്');
    if (DateUtils.isSameDay(created, now.subtract(const Duration(days: 1)))) {
      return tr(context, 'Yesterday', 'ഇന്നലെ');
    }
    return tr(context, 'Earlier', 'മുമ്പുള്ളവ');
  }

  String relativeTime(BuildContext context, PokamData item) {
    final created = DateTime.tryParse(item['created_at'] as String? ?? '')
        ?.toLocal();
    if (created == null) return '';
    final diff = DateTime.now().difference(created);
    if (diff.inMinutes < 1) return tr(context, 'Just now', 'ഇപ്പോൾ');
    if (diff.inMinutes < 60) {
      return tr(context, '${diff.inMinutes}m ago', '${diff.inMinutes} മി.');
    }
    if (diff.inHours < 24) {
      return tr(context, '${diff.inHours}h ago', '${diff.inHours} മണി.');
    }
    if (diff.inDays < 7) {
      return tr(context, '${diff.inDays}d ago', '${diff.inDays} ദി.');
    }
    return '${created.day}/${created.month}';
  }

  IconData iconFor(String? eventType) => switch (eventType) {
    'join_request' => Icons.person_add_outlined,
    'join_approved' => Icons.check_circle_outline,
    'join_declined' => Icons.cancel_outlined,
    'invite' => Icons.mail_outline,
    'plan_changed' => Icons.edit_calendar_outlined,
    'plan_cancelled' => Icons.event_busy_outlined,
    'member_removed' => Icons.person_remove_outlined,
    'reminder_30m' => Icons.alarm_outlined,
    'chat_message' => Icons.chat_bubble_outline,
    'nearby_plan' => Icons.explore_outlined,
    _ => Icons.notifications_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final unread = items.where((i) => i['read_at'] == null).length;
    return Scaffold(
      appBar: widget.isRootTab
          ? AppBar(
              automaticallyImplyLeading: false,
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tr(context, 'Activity', 'അറിയിപ്പുകൾ')),
                  if (unread > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: green,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '$unread',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: lime,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                if (unread > 0)
                  TextButton(
                    onPressed: busy ? null : markAllRead,
                    child: Text(
                      tr(context, 'Mark all read', 'എല്ലാം വായിച്ചു'),
                    ),
                  ),
              ],
            )
          : SecondaryAppBar(
              title: tr(context, 'Activity', 'അറിയിപ്പുകൾ'),
              actions: [
                if (unread > 0)
                  TextButton(
                    onPressed: busy ? null : markAllRead,
                    child: Text(
                      tr(context, 'Mark all read', 'എല്ലാം വായിച്ചു'),
                    ),
                  ),
              ],
            ),
      body: RefreshIndicator(
        onRefresh: load,
        child: loading
            ? ListView(
                padding: EdgeInsets.zero,
                children: const [SkeletonList(count: 5)],
              )
            : error != null
            ? Content(
                children: [
                  Panel(
                    child: Column(
                      children: [
                        const IconTile(
                          Icons.cloud_off_rounded,
                          tone: Color(0xFFFDECEC),
                          color: danger,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        Text(error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: load,
                          child: Text(
                            tr(context, 'Try again', 'വീണ്ടും ശ്രമിക്കുക'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : items.isEmpty
            ? Content(
                children: [
                  const SizedBox(height: 8),
                  Text(
                    tr(context, 'Activity', 'അറിയിപ്പുകൾ'),
                    style: const TextStyle(
                      fontFamily: displayFont,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.7,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr(context, 'Stay in the loop.', 'പുതിയ വിവരങ്ങൾ അറിയാം.'),
                    style: const TextStyle(fontSize: 15, color: muted),
                  ),
                  const SizedBox(height: 32),
                  Center(
                    child: Image.asset(
                      'assets/pokam/empty_activity.png',
                      width: 196,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    tr(context, 'You’re caught up', 'പുതിയ അറിയിപ്പുകളില്ല'),
                    style: const TextStyle(
                      fontFamily: displayFont,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: ink,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      context,
                      'Join requests, invites, plan updates,\nand reminders will show up here.',
                      'ക്ഷണങ്ങൾ, അഭ്യർത്ഥനകൾ, ഓർമ്മപ്പെടുത്തലുകൾ\nഎന്നിവ ഇവിടെ കാണാം.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14.5,
                      height: 1.35,
                      color: muted,
                    ),
                  ),
                ],
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  final group = dayGroup(context, item);
                  final showHeader =
                      index == 0 ||
                      dayGroup(context, items[index - 1]) != group;
                  final isUnread = item['read_at'] == null;
                  final hasPlan =
                      item['plan_id'] != null && widget.openPlan != null;
                  final timeLabel = relativeTime(context, item);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showHeader)
                        Padding(
                          padding: EdgeInsets.only(
                            top: index == 0 ? 0 : 14,
                            bottom: 8,
                            left: 2,
                          ),
                          child: Text(
                            group.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                              color: muted,
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Semantics(
                          label: isUnread
                              ? tr(
                                  context,
                                  'Unread notification',
                                  'വായിക്കാത്ത അറിയിപ്പ്',
                                )
                              : tr(
                                  context,
                                  'Read notification',
                                  'വായിച്ച അറിയിപ്പ്',
                                ),
                          child: Panel(
                            tone: isUnread ? mint : Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => openItem(item),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      IconTile(
                                        iconFor(item['event_type'] as String?),
                                        tone: isUnread ? lime : mint,
                                        color: isUnread ? ink : green,
                                      ),
                                      if (isUnread)
                                        Positioned(
                                          right: -2,
                                          top: -2,
                                          child: Container(
                                            width: 9,
                                            height: 9,
                                            decoration: BoxDecoration(
                                              color: green,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 1.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                (item['title'] as String?) ??
                                                    '',
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: isUnread
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            if (timeLabel.isNotEmpty) ...[
                                              const SizedBox(width: 8),
                                              Text(
                                                timeLabel,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: isUnread
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: isUnread
                                                      ? green
                                                      : muted,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          (item['body'] as String?) ?? '',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: muted,
                                            height: 1.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (hasPlan) ...[
                                    const SizedBox(width: 4),
                                    const Padding(
                                      padding: EdgeInsets.only(top: 10),
                                      child: Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

class NotificationPrefsScreen extends StatefulWidget {
  const NotificationPrefsScreen({super.key, required this.repo});
  final PokamRepository repo;

  @override
  State<NotificationPrefsScreen> createState() =>
      _NotificationPrefsScreenState();
}

class _NotificationPrefsScreenState extends State<NotificationPrefsScreen> {
  bool loading = true;
  bool busy = false;
  bool joinUpdates = true;
  bool invites = true;
  bool reminders = true;
  bool messages = true;
  bool planChanges = true;
  bool nearbyOptIn = false;
  int quietStart = 22;
  int quietEnd = 7;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final res = await widget.repo.run('notifications');
      final prefs = res['prefs'] as PokamData? ?? {};
      if (!mounted) return;
      setState(() {
        joinUpdates = prefs['join_updates'] != false;
        invites = prefs['invites'] != false;
        reminders = prefs['reminders'] != false;
        messages = prefs['messages'] != false;
        planChanges = prefs['plan_changes'] != false;
        nearbyOptIn = prefs['nearby_opt_in'] == true;
        quietStart = (prefs['quiet_start_hour'] as int?) ?? 22;
        quietEnd = (prefs['quiet_end_hour'] as int?) ?? 7;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    setState(() => busy = true);
    await guard(context, () async {
      await widget.repo.run('save_notification_prefs', {
        'join_updates': joinUpdates,
        'invites': invites,
        'reminders': reminders,
        'messages': messages,
        'plan_changes': planChanges,
        'nearby_opt_in': nearbyOptIn,
        'quiet_start_hour': quietStart,
        'quiet_end_hour': quietEnd,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'Notification preferences saved',
                'അറിയിപ്പ് ക്രമീകരണങ്ങൾ സംരക്ഷിച്ചു',
              ),
            ),
          ),
        );
        Navigator.pop(context);
      }
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SecondaryAppBar(
        title: tr(context, 'Notification settings', 'അറിയിപ്പ് ക്രമീകരണങ്ങൾ'),
      ),
      body: loading
          ? const SingleChildScrollView(child: SkeletonList(count: 5))
          : Content(
              children: [
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: joinUpdates,
                        onChanged: (v) => setState(() => joinUpdates = v),
                        title: Text(
                          tr(
                            context,
                            'Plan join updates',
                            'ചേരൽ അപ്ഡേറ്റുകൾ',
                          ),
                        ),
                      ),
                      SwitchListTile(
                        value: invites,
                        onChanged: (v) => setState(() => invites = v),
                        title: Text(tr(context, 'Invitations', 'ക്ഷണങ്ങൾ')),
                      ),
                      SwitchListTile(
                        value: reminders,
                        onChanged: (v) => setState(() => reminders = v),
                        title: Text(
                          tr(
                            context,
                            '30-minute reminders',
                            '30 മിനിറ്റ് ഓർമ്മപ്പെടുത്തലുകൾ',
                          ),
                        ),
                      ),
                      SwitchListTile(
                        value: messages,
                        onChanged: (v) => setState(() => messages = v),
                        title: Text(
                          tr(context, 'Plan chat alerts', 'ചാറ്റ് അറിയിപ്പുകൾ'),
                        ),
                      ),
                      SwitchListTile(
                        value: planChanges,
                        onChanged: (v) => setState(() => planChanges = v),
                        title: Text(
                          tr(
                            context,
                            'Changes & cancellations',
                            'മാറ്റങ്ങളും റദ്ദാക്കലുകളും',
                          ),
                        ),
                      ),
                      SwitchListTile(
                        value: nearbyOptIn,
                        onChanged: (v) => setState(() => nearbyOptIn = v),
                        title: Text(
                          tr(
                            context,
                            'Nearby plan suggestions',
                            'സമീപത്തുള്ള പ്ലാനുകൾ',
                          ),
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
                        tr(context, 'Quiet hours (IST)', 'നിശ്ശബ്ദ സമയം (IST)'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: quietStart,
                              decoration: InputDecoration(
                                labelText: tr(context, 'From', 'മുതൽ'),
                              ),
                              items: [
                                for (var h = 0; h < 24; h++)
                                  DropdownMenuItem(
                                    value: h,
                                    child: Text(
                                      '${h.toString().padLeft(2, '0')}:00',
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => quietStart = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: quietEnd,
                              decoration: InputDecoration(
                                labelText: tr(context, 'To', 'വരെ'),
                              ),
                              items: [
                                for (var h = 0; h < 24; h++)
                                  DropdownMenuItem(
                                    value: h,
                                    child: Text(
                                      '${h.toString().padLeft(2, '0')}:00',
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => quietEnd = v);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : save,
                  child: Text(tr(context, 'Save settings', 'സംരക്ഷിക്കുക')),
                ),
              ],
            ),
    );
  }
}
