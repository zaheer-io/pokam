import 'dart:async';

import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/area_map.dart';
import '../core/location_service.dart';
import '../core/ui.dart';
import '../data/repository.dart';
import 'discover.dart';
import 'connections.dart';
import 'location_picker.dart';
import 'safety.dart';

List<(String, String, DateTime)> upcomingTimePresets(DateTime now) {
  final minTime = now.add(const Duration(minutes: 5));
  final today = DateTime(now.year, now.month, now.day);
  final candidates = <(String, String, DateTime)>[
    ('In 15m', '15 മി.', now.add(const Duration(minutes: 15))),
    ('In 30m', '30 മി.', now.add(const Duration(minutes: 30))),
    ('In 1 hr', '1 മണി.', now.add(const Duration(hours: 1))),
    ('Tonight 7 PM', 'ഇന്ന് 7 PM', DateTime(today.year, today.month, today.day, 19)),
    ('Tonight 9 PM', 'ഇന്ന് 9 PM', DateTime(today.year, today.month, today.day, 21)),
    ('Tomorrow 9 AM', 'നാളെ 9 AM', DateTime(today.year, today.month, today.day + 1, 9)),
    ('Tomorrow 6 PM', 'നാളെ 6 PM', DateTime(today.year, today.month, today.day + 1, 18)),
  ];
  return candidates.where((c) => c.$3.isAfter(minTime)).toList();
}

class CreatePlan extends StatefulWidget {
  const CreatePlan({
    super.key,
    required this.repo,
    this.template = '',
    this.existing,
    this.privateNotes = false,
  });
  final PokamRepository repo;
  final String template;
  final PokamData? existing;
  final bool privateNotes;
  @override
  State<CreatePlan> createState() => _CreatePlanState();
}

class _CreatePlanState extends State<CreatePlan> {
  final title = TextEditingController(),
      description = TextEditingController(),
      area = TextEditingController(),
      place = TextEditingController(),
      instructions = TextEditingController();
  late String category =
      (widget.existing?['category'] as String?) ??
      (widget.template.isEmpty ? 'chai' : widget.template);
  late String estimatedCost =
      (widget.existing?['estimated_cost'] as String?) ?? 'free';
  late String paymentArrangement =
      (widget.existing?['payment_arrangement'] as String?) ?? 'own';
  late String activityLevel =
      (widget.existing?['activity_level'] as String?) ?? 'casual';
  late String planType =
      (widget.existing?['plan_type'] as String?) ??
      (widget.existing?['join_mode'] == 'approval' ? 'closed' : 'open');
  late String visibility =
      (widget.existing?['visibility'] as String?) ?? 'public';
  late String eligibility = switch (widget.existing?['eligibility']
      as String?) {
    'women_only' => 'women_only',
    _ => widget.existing?['women_only'] == true ? 'women_only' : 'everyone',
  };
  late bool capacityUnlimited = widget.existing?['capacity_unlimited'] == true;
  bool showMoreOptions = false;
  late Set<String> languages = {
    for (final l
        in (widget.existing?['languages'] as List?) ?? const ['en', 'ml'])
      l.toString(),
  };
  late DateTime start = widget.existing != null
      ? starts(widget.existing!)
      : DateTime.now().add(const Duration(hours: 1));
  bool get approval => planType == 'closed';
  bool get women => eligibility == 'women_only';
  bool busy = false;
  int step = 0;
  late int spots = (widget.existing?['max_spots'] as int?) ?? 4;
  late int minParticipants =
      ((widget.existing?['min_participants'] as int?) ?? 2).clamp(2, spots);
  late int durationMinutes =
      (widget.existing?['duration_minutes'] as int?) ?? 90;
  late int minAllowedSpots = widget.existing != null
      ? ((widget.existing!['joined'] as int?) ?? 2).clamp(2, 500)
      : 2;
  MapPoint? point;
  final form = GlobalKey<FormState>();

  bool get editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    if (ex != null) {
      title.text = (ex['title'] as String?) ?? '';
      description.text = (ex['description'] as String?) ?? '';
      area.text = (ex['area_name'] as String?) ?? '';
      place.text = (ex['exact_place'] as String?) ?? '';
      instructions.text = (ex['additional_instructions'] as String?) ?? '';
      if (ex['lat'] is num && ex['lng'] is num) {
        point = (
          lat: (ex['lat'] as num).toDouble(),
          lng: (ex['lng'] as num).toDouble(),
        );
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!editing && widget.template.isNotEmpty && title.text.isEmpty) {
      title.text = templateTitle(context, widget.template);
    }
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    area.dispose();
    place.dispose();
    instructions.dispose();
    super.dispose();
  }

  Future<void> chooseTime() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: start.isAfter(now) ? start : now,
      firstDate: DateUtils.dateOnly(now),
      lastDate: DateUtils.dateOnly(now.add(const Duration(days: 90))),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(start),
    );
    if (time != null && mounted) {
      setState(
        () => start = DateTime(
          day.year,
          day.month,
          day.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  bool get _isDirty =>
      title.text.trim().isNotEmpty ||
      area.text.trim().isNotEmpty ||
      place.text.trim().isNotEmpty ||
      description.text.trim().isNotEmpty;

  Future<void> handleBack() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (step > 0) {
      setState(() => step--);
      return;
    }
    if (!_isDirty || editing) {
      if (mounted) Navigator.pop(context);
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Discard this draft?', 'ഡ്രാഫ്റ്റ് ഉപേക്ഷിക്കണോ?')),
        content: Text(
          tr(
            ctx,
            'Your unsaved plan details will be lost.',
            'സംരക്ഷിക്കാത്ത പ്ലാൻ വിവരങ്ങൾ നഷ്ടപ്പെടും.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Keep editing', 'തിരുത്തൽ തുടരുക')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'Discard', 'ഉപേക്ഷിക്കുക')),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  void nextStep() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (step == 0) {
      if (title.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(context, 'Enter a plan title.', 'പ്ലാനിന്റെ പേര് നൽകുക.'),
            ),
          ),
        );
        return;
      }
      setState(() => step = 1);
      return;
    }
    if (step == 1) {
      final now = DateTime.now();
      if (!start.isAfter(now)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'Choose a start time in the future.',
                'ഭാവിയിലെ ഒരു സമയം തിരഞ്ഞെടുക്കുക.',
              ),
            ),
          ),
        );
        return;
      }
      if (area.text.trim().isEmpty || place.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'Enter both the public area and exact meeting place.',
                'പൊതു പ്രദേശവും കൃത്യമായ സ്ഥലവും നൽകുക.',
              ),
            ),
          ),
        );
        return;
      }
      if (point == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'Pick an area on the map.',
                'മാപ്പിൽ ഒരു പ്രദേശം തിരഞ്ഞെടുക്കുക.',
              ),
            ),
          ),
        );
        return;
      }
      setState(() => step = 2);
      return;
    }
    if (step == 2) {
      setState(() => step = 3);
      return;
    }
    publishNow();
  }

  Future<void> publishNow() async {
    if (busy) return;
    setState(() => busy = true);
    await guard(context, () async {
      final payload = {
        if (editing) 'plan_id': widget.existing!['id'],
        'title': title.text.trim(),
        'description': description.text.trim(),
        'area_name': area.text.trim(),
        'exact_place': place.text.trim(),
        if (widget.privateNotes)
          'additional_instructions': instructions.text.trim(),
        'category': category,
        'estimated_cost': estimatedCost,
        'payment_arrangement': paymentArrangement,
        'activity_level': activityLevel,
        'languages': languages.isEmpty ? ['en', 'ml'] : languages.toList(),
        'starts_at': start.toUtc().toIso8601String(),
        'duration_minutes': durationMinutes,
        'capacity_unlimited': capacityUnlimited,
        'max_spots': capacityUnlimited ? null : spots,
        'min_participants': capacityUnlimited ? 2 : minParticipants,
        'plan_type': 'open',
        'visibility': visibility,
        'eligibility': eligibility,
        'join_mode': 'open',
        'women_only': women,
        if (point != null) 'lat': point!.lat,
        if (point != null) 'lng': point!.lng,
      };
      final res = await widget.repo.run(
        editing ? 'edit_plan' : 'create',
        payload,
      );
      if (mounted && res['overlap_warning'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'Heads up: this time overlaps with another confirmed plan.',
                'ശ്രദ്ധിക്കുക: ഈ സമയം മറ്റൊരു ഉറപ്പായ പ്ലാനുമായി പൊരുത്തപ്പെടുന്നു.',
              ),
            ),
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final stepTitles = [
      tr(context, 'What', 'എന്ത്'),
      tr(context, 'When & where', 'എപ്പോൾ, എവിടെ'),
      tr(context, 'Who can join', 'ആർക്ക് ചേരാം'),
      tr(context, 'Review', 'പരിശോധിക്കുക'),
    ];
    final stepHeadings = [
      tr(context, 'Choose an activity', 'ഒരു ആക്റ്റിവിറ്റി തിരഞ്ഞെടുക്കുക'),
      tr(context, 'Set the time and place', 'സമയവും സ്ഥലവും തിരഞ്ഞെടുക്കുക'),
      tr(context, 'Set the group size', 'ഗ്രൂപ്പിന്റെ വലിപ്പം തിരഞ്ഞെടുക്കുക'),
      tr(context, 'Review your plan', 'നിങ്ങളുടെ പ്ലാൻ പരിശോധിക്കുക'),
    ];
    const stepIcons = [
      Icons.bolt_rounded,
      Icons.place_outlined,
      Icons.groups_2_outlined,
      Icons.check_rounded,
    ];
    const stepTones = [lime, mint, lilac, peach];
    final end = start.add(Duration(minutes: durationMinutes));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) handleBack();
      },
      child: Scaffold(
        appBar: SecondaryAppBar(
          isModal: !editing && step == 0,
          title: editing
              ? tr(context, 'Edit plan', 'പ്ലാൻ തിരുത്തുക')
              : tr(context, 'Create plan', 'പ്ലാൻ ഉണ്ടാക്കുക'),
          onBack: handleBack,
        ),
        body: Form(
          key: form,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                child: Semantics(
                  label:
                      '${tr(context, 'Step', 'ഘട്ടം')} ${step + 1}/4 · ${stepTitles[step]}',
                  child: Row(
                    children: [
                      for (var index = 0; index < 4; index++)
                        Expanded(
                          child: Container(
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: index <= step ? green : line,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      const SizedBox(width: 8),
                      Text(
                        '${tr(context, 'Step', 'ഘട്ടം')} ${step + 1}/4',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Content(
                  children: [
                    ScreenIntro(
                      icon: stepIcons[step],
                      title: stepHeadings[step],
                      tone: stepTones[step],
                    ),
                    const SizedBox(height: 14),
                    if (step == 0) ...[
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 3.1,
                        children: [
                          for (final key in categories.keys)
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => setState(() => category = key),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: category == key
                                      ? lime
                                      : categories[key]!.$4,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: category == key ? green : line,
                                    width: category == key ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      categories[key]!.$3,
                                      size: 18,
                                      color: ink,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        categoryName(context, key),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: category == key
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(
                                context,
                                'Make it anything you want',
                                'ഇഷ്ടമുള്ള എന്ത് പ്ലാനും തുടങ്ങാം',
                              ),
                              style: const TextStyle(
                                fontFamily: displayFont,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr(
                                context,
                                'Pick a vibe above or write your own — movie, coding, walk, cricket, anything.',
                                'മുകളിൽ നിന്ന് തിരഞ്ഞെടുക്കുകയോ സ്വന്തമായി എഴുതുകയോ ചെയ്യാം.',
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: title,
                              maxLength: 80,
                              decoration: InputDecoration(
                                labelText: tr(
                                  context,
                                  'Plan title',
                                  'പ്ലാനിന്റെ പേര്',
                                ),
                                hintText: tr(
                                  context,
                                  'e.g. Evening chai near Kaloor',
                                  'ഉദാ: കലൂരിൽ വൈകുന്നേരം ചായ',
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: description,
                              maxLength: 400,
                              maxLines: 3,
                              decoration: InputDecoration(
                                labelText: tr(
                                  context,
                                  'Short description (optional)',
                                  'ചെറിയ വിവരണം (നിർബന്ധമില്ല)',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (step == 1) ...[
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(context, 'When', 'എപ്പോൾ'),
                              style: const TextStyle(
                                fontFamily: displayFont,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final preset
                                    in upcomingTimePresets(DateTime.now()))
                                  ActionChip(
                                    backgroundColor: mint,
                                    side: const BorderSide(color: line),
                                    label: Text(
                                      tr(context, preset.$1, preset.$2),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: ink,
                                      ),
                                    ),
                                    onPressed: () =>
                                        setState(() => start = preset.$3),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: chooseTime,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF7F7EF),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: line),
                                ),
                                child: Row(
                                  children: [
                                    const IconTile(
                                      Icons.schedule_rounded,
                                      tone: lime,
                                      size: 40,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            planTime(context, start),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14.5,
                                            ),
                                          ),
                                          Text(
                                            '${tr(context, 'Ends around', 'അവസാനിക്കുന്നത്')} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(end))}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      tr(context, 'Change', 'മാറ്റുക'),
                                      style: const TextStyle(
                                        color: green,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  onPressed: start
                                          .subtract(const Duration(minutes: 15))
                                          .isAfter(DateTime.now())
                                      ? () => setState(
                                          () => start = start.subtract(
                                            const Duration(minutes: 15),
                                          ),
                                        )
                                      : null,
                                  icon: const Icon(Icons.remove, size: 16),
                                  label: const Text('15m'),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () => setState(
                                    () => start = start.add(
                                      const Duration(minutes: 15),
                                    ),
                                  ),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('15m'),
                                ),
                                const Spacer(),
                                TextButton.icon(
                                  onPressed: chooseTime,
                                  icon: const Icon(
                                    Icons.calendar_today_outlined,
                                    size: 15,
                                  ),
                                  label: Text(
                                    tr(context, 'Pick exact', 'സമയം'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              tr(context, 'Duration', 'സമയദൈർഘ്യം'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final item in const [
                                  (15, '15m', '15 മി.'),
                                  (30, '30m', '30 മി.'),
                                  (45, '45m', '45 മി.'),
                                  (60, '1h', '1 മ.'),
                                  (120, '2h', '2 മ.'),
                                  (180, '3h', '3 മ.'),
                                ])
                                  PokamChip(
                                    selected: durationMinutes == item.$1,
                                    label: tr(context, item.$2, item.$3),
                                    onSelected: () => setState(
                                      () => durationMinutes = item.$1,
                                    ),
                                  ),
                              ],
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
                              tr(context, 'Where', 'എവിടെ'),
                              style: const TextStyle(
                                fontFamily: displayFont,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () async {
                                final picked = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const LocationPickerScreen(
                                      titleEn: 'Pick meeting area',
                                      titleMl: 'കൂടുന്ന പ്രദേശം തിരഞ്ഞെടുക്കുക',
                                    ),
                                  ),
                                );
                                if (picked != null && mounted) {
                                  setState(() {
                                    point = (lat: picked.lat, lng: picked.lng);
                                    if (area.text.trim().isEmpty) {
                                      area.text = picked.displayName;
                                    }
                                  });
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: point == null
                                      ? const Color(0xFFF7F7EF)
                                      : mint,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: point == null ? line : green,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    IconTile(
                                      point == null
                                          ? Icons.add_location_alt_outlined
                                          : Icons.check_circle_outline_rounded,
                                      tone: point == null ? lilac : lime,
                                      color: point == null ? ink : green,
                                      size: 40,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            point == null
                                                ? tr(
                                                    context,
                                                    'Pick area on map',
                                                    'മാപ്പിൽ സ്ഥലം തിരഞ്ഞെടുക്കുക',
                                                  )
                                                : (area.text.trim().isNotEmpty
                                                      ? area.text.trim()
                                                      : tr(
                                                          context,
                                                          'Map pin selected',
                                                          'മാപ്പ് പിൻ തിരഞ്ഞെടുത്തു',
                                                        )),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14,
                                            ),
                                          ),
                                          Text(
                                            point == null
                                                ? tr(
                                                    context,
                                                    'Search a spot or drag the pin',
                                                    'തിരയുക അല്ലെങ്കിൽ പിൻ നീക്കുക',
                                                  )
                                                : tr(
                                                    context,
                                                    'Tap to adjust map pin',
                                                    'പിൻ മാറ്റാൻ ടാപ്പ് ചെയ്യുക',
                                                  ),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: muted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: area,
                              maxLength: 80,
                              decoration: InputDecoration(
                                prefixIcon: const Icon(
                                  Icons.location_city_outlined,
                                ),
                                labelText: tr(
                                  context,
                                  'Public area (everyone sees)',
                                  'പൊതുവായ പ്രദേശം',
                                ),
                                hintText: tr(
                                  context,
                                  'e.g. Palarivattom, Kochi',
                                  'ഉദാ: പാലാരിവട്ടം, കൊച്ചി',
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: place,
                              maxLength: 150,
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.place_outlined),
                                labelText: tr(
                                  context,
                                  'Exact meeting spot (joined members only)',
                                  'കൃത്യമായ സ്ഥലം (അംഗങ്ങൾക്ക് മാത്രം)',
                                ),
                                hintText: tr(
                                  context,
                                  'e.g. Chai corner near Metro Gate 2',
                                  'ഉദാ: മെട്രോ ഗേറ്റ് 2-ന് സമീപമുള്ള ചായക്കട',
                                ),
                              ),
                            ),
                            Text(
                              tr(
                                context,
                                'Pick a public place like a café, park, or turf.',
                                'ജനസാന്നിധ്യമുള്ള പൊതുസ്ഥലം തിരഞ്ഞെടുക്കുക.',
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (step == 2) ...[
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const IconTile(
                                  Icons.group_outlined,
                                  tone: mint,
                                  color: green,
                                  size: 40,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr(
                                          context,
                                          'How many can join?',
                                          'എത്ര പേർക്ക് ചേരാം?',
                                        ),
                                        style: const TextStyle(
                                          fontFamily: displayFont,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        tr(
                                          context,
                                          'Count yourself in the group size.',
                                          'ഗ്രൂപ്പിന്റെ വലിപ്പത്തിൽ നിങ്ങളെയും ഉൾപ്പെടുത്തുക.',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final preset in const [4, 6, 10])
                                  PokamChip(
                                    selected:
                                        !capacityUnlimited && spots == preset,
                                    label:
                                        '$preset ${tr(context, 'people', 'പേർ')}',
                                    onSelected: preset < minAllowedSpots
                                        ? null
                                        : () => setState(() {
                                            capacityUnlimited = false;
                                            spots = preset;
                                            if (minParticipants > spots) {
                                              minParticipants = spots;
                                            }
                                          }),
                                  ),
                                PokamChip(
                                  selected: capacityUnlimited,
                                  icon: Icons.all_inclusive_rounded,
                                  label: tr(context, 'Unlimited', 'പരിധിയില്ല'),
                                  onSelected: () =>
                                      setState(() => capacityUnlimited = true),
                                ),
                              ],
                            ),
                            if (!capacityUnlimited) ...[
                              const SizedBox(height: 14),
                              const Divider(height: 1, color: line),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          tr(
                                            context,
                                            'Custom group size',
                                            'ഇഷ്ടമുള്ള അംഗസംഖ്യ',
                                          ),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          tr(
                                            context,
                                            'Includes you as host',
                                            'നിങ്ങളുൾപ്പെടെ',
                                          ),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton.outlined(
                                    tooltip: tr(
                                      context,
                                      'Fewer spots',
                                      'കുറയ്ക്കുക',
                                    ),
                                    onPressed: spots <= minAllowedSpots
                                        ? null
                                        : () => setState(() {
                                            spots--;
                                            if (minParticipants > spots) {
                                              minParticipants = spots;
                                            }
                                          }),
                                    icon: const Icon(Icons.remove, size: 18),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    child: Text(
                                      '$spots',
                                      style: const TextStyle(
                                        fontFamily: displayFont,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  IconButton.outlined(
                                    tooltip: tr(
                                      context,
                                      'More spots',
                                      'കൂട്ടുക',
                                    ),
                                    onPressed: spots >= 500
                                        ? null
                                        : () => setState(() => spots++),
                                    icon: const Icon(Icons.add, size: 18),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Panel(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            ListTile(
                              leading: const IconTile(
                                Icons.tune_rounded,
                                tone: lilac,
                                size: 38,
                              ),
                              title: Text(
                                tr(
                                  context,
                                  'More options (optional)',
                                  'കൂടുതൽ ക്രമീകരണങ്ങൾ (നിർബന്ധമില്ല)',
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${women ? tr(context, 'Women only', 'സ്ത്രീകൾക്ക് മാത്രം') : tr(context, 'Everyone', 'എല്ലാവർക്കും')}'
                                '${capacityUnlimited ? '' : ' · ${tr(context, 'Min', 'കുറഞ്ഞത്')} $minParticipants'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: muted,
                                ),
                              ),
                              trailing: Icon(
                                showMoreOptions
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                              ),
                              onTap: () => setState(
                                () => showMoreOptions = !showMoreOptions,
                              ),
                            ),
                            if (showMoreOptions) ...[
                              const Divider(height: 1, color: line),
                              if (!capacityUnlimited)
                                ListTile(
                                  leading: const Icon(Icons.people_outline),
                                  title: Text(
                                    tr(
                                      context,
                                      'Minimum to go ahead',
                                      'കുറഞ്ഞ അംഗങ്ങൾ',
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: tr(
                                          context,
                                          'Fewer minimum',
                                          'കുറയ്ക്കുക',
                                        ),
                                        onPressed: minParticipants <= 2
                                            ? null
                                            : () => setState(
                                                () => minParticipants--,
                                              ),
                                        icon: const Icon(Icons.remove),
                                      ),
                                      Text(
                                        '$minParticipants',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: tr(
                                          context,
                                          'More minimum',
                                          'കൂട്ടുക',
                                        ),
                                        onPressed: minParticipants >= spots
                                            ? null
                                            : () => setState(
                                                () => minParticipants++,
                                              ),
                                        icon: const Icon(Icons.add),
                                      ),
                                    ],
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  10,
                                  16,
                                  12,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tr(
                                        context,
                                        'Who can join',
                                        'പങ്കെടുക്കാവുന്നവർ',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        PokamChip(
                                          selected: eligibility == 'everyone',
                                          label: tr(
                                            context,
                                            'Everyone',
                                            'എല്ലാവർക്കും',
                                          ),
                                          onSelected: () => setState(
                                            () => eligibility = 'everyone',
                                          ),
                                        ),
                                        PokamChip(
                                          selected: eligibility == 'women_only',
                                          label: tr(
                                            context,
                                            'Women only',
                                            'സ്ത്രീകൾക്ക് മാത്രം',
                                          ),
                                          onSelected: () => setState(
                                            () => eligibility = 'women_only',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.privateNotes)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    4,
                                    16,
                                    16,
                                  ),
                                  child: TextFormField(
                                    controller: instructions,
                                    maxLength: 400,
                                    maxLines: 2,
                                    decoration: InputDecoration(
                                      labelText: tr(
                                        context,
                                        'Private meetup notes (optional)',
                                        'സ്വകാര്യ കൂടിക്കാഴ്ചാ കുറിപ്പുകൾ (നിർബന്ധമില്ല)',
                                      ),
                                      helperText: tr(
                                        context,
                                        'For example, which entrance to use.',
                                        'ഉദാഹരണത്തിന്, ഏത് പ്രവേശന കവാടം ഉപയോഗിക്കണം.',
                                      ),
                                      helperMaxLines: 2,
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (step == 3) ...[
                      Text(
                        visibility == 'unlisted'
                            ? tr(context, 'Link preview', 'ലിങ്ക് പ്രിവ്യൂ')
                            : tr(
                                context,
                                'Discover preview',
                                'ഡിസ്കവർ പ്രിവ്യൂ',
                              ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    title.text.trim(),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setState(() => step = 0),
                                  child: Text(tr(context, 'Edit', 'തിരുത്തുക')),
                                ),
                              ],
                            ),
                            Text(
                              '${categoryName(context, category)} · ${area.text.trim()}',
                            ),
                            Text(
                              '${planTime(context, start)} · $durationMinutes ${tr(context, 'min', 'മിനിറ്റ്')}',
                            ),
                            Text(
                              '${planType == 'closed' ? tr(context, 'Approval required', 'അംഗീകാരം വേണം') : tr(context, 'Open plan', 'ഓപ്പൺ')} · '
                              '${capacityUnlimited ? tr(context, 'Unlimited', 'പരിധിയില്ല') : '$spots ${tr(context, 'spots', 'ഇടങ്ങൾ')}'} · '
                              '${costLabel(context, estimatedCost)}',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr(
                          context,
                          'Visible after joining',
                          'ചേർന്നതിന് ശേഷം കാണാം',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Panel(
                        tone: mint,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.lock_outline, color: green),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    place.text.trim(),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setState(() => step = 1),
                                  child: Text(
                                    tr(context, 'Edit place', 'സ്ഥലം മാറ്റുക'),
                                  ),
                                ),
                              ],
                            ),
                            if (widget.privateNotes &&
                                instructions.text.trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(instructions.text.trim()),
                              TextButton(
                                onPressed: () => setState(() {
                                  step = 2;
                                  showMoreOptions = true;
                                }),
                                child: Text(
                                  tr(
                                    context,
                                    'Edit private notes',
                                    'സ്വകാര്യ കുറിപ്പുകൾ മാറ്റുക',
                                  ),
                                ),
                              ),
                            ],
                            Text(
                              tr(
                                context,
                                'People see the area before joining. Exact spot and notes unlock once they join.',
                                'ചേരുന്നതിന് മുമ്പ് പ്രദേശം കാണാം. ചേർന്നാൽ കൃത്യമായ സ്ഥലവും സ്വകാര്യ കുറിപ്പുകളും കാണാം.',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: busy ? null : nextStep,
                      child: Text(
                        step < 3
                            ? tr(context, 'Continue', 'തുടരുക')
                            : editing
                            ? tr(
                                context,
                                'Save changes',
                                'മാറ്റങ്ങൾ സംരക്ഷിക്കുക',
                              )
                            : tr(
                                context,
                                'Publish plan',
                                'പ്ലാൻ പോസ്റ്റ് ചെയ്യുക',
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PlanDetail extends StatefulWidget {
  const PlanDetail({
    super.key,
    required this.repo,
    required this.initial,
    this.lifecycleEnabled = false,
    this.lifecycleV2 = false,
    this.safetyV2 = false,
    this.waitlistEnabled = false,
    this.privateNotes = false,
    required this.contact,
    this.trustedContacts = const [],
    this.available = const [],
  });
  final PokamRepository repo;
  final PokamData initial;
  final bool lifecycleEnabled;
  final bool lifecycleV2;
  final bool safetyV2;
  final bool waitlistEnabled;
  final bool privateNotes;
  final PokamData? contact;
  final List<PokamData> trustedContacts;
  final List<PokamData> available;
  @override
  State<PlanDetail> createState() => _PlanDetailState();
}

class _PlanDetailState extends State<PlanDetail> {
  late PokamData plan = widget.initial;
  bool busy = false;

  Future<void> reload() async {
    final home = await widget.repo.run('home');
    final updated = rows(home['plans'])
        .where((p) => p['id'] == plan['id'])
        .firstOrNull;
    if (!mounted) return;
    if (updated == null) {
      Navigator.pop(context);
    } else {
      setState(() => plan = updated);
    }
  }

  Future<void> act(String action, [PokamData data = const {}]) async {
    setState(() => busy = true);
    await guard(context, () async {
      final res = await widget.repo.run(action, {
        'plan_id': plan['id'],
        ...data,
      });
      await reload();
      if (!mounted) return;
      if (action == 'report' ||
          action == 'invite' ||
          action == 'reconfirm' ||
          action == 'remove_member') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                action == 'invite'
                    ? 'Invitation sent'
                    : action == 'reconfirm'
                    ? 'Attendance reconfirmed'
                    : action == 'remove_member'
                    ? 'Member removed'
                    : 'Report submitted',
                action == 'invite'
                    ? 'ക്ഷണം അയച്ചു'
                    : action == 'reconfirm'
                    ? 'പങ്കാളിത്തം വീണ്ടും ഉറപ്പിച്ചു'
                    : action == 'remove_member'
                    ? 'അംഗത്തെ നീക്കം ചെയ്തു'
                    : 'റിപ്പോർട്ട് അയച്ചു',
              ),
            ),
          ),
        );
      } else if (action == 'join' && res['overlap_warning'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'Heads up: this time overlaps with another confirmed plan.',
                'ശ്രദ്ധിക്കുക: ഈ സമയം മറ്റൊരു ഉറപ്പായ പ്ലാനുമായി പൊരുത്തപ്പെടുന്നു.',
              ),
            ),
          ),
        );
      }
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> editPlan() async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreatePlan(
          repo: widget.repo,
          existing: plan,
          privateNotes: widget.privateNotes,
        ),
      ),
    );
    if (updated == true && mounted) {
      await reload();
    }
  }

  Future<void> removeMember(PokamData member) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          tr(
            ctx,
            'Remove ${member['name']}?',
            '${member['name']} എന്നയാളെ നീക്കം ചെയ്യണോ?',
          ),
        ),
        content: TextField(
          controller: controller,
          maxLength: 200,
          decoration: InputDecoration(
            labelText: tr(ctx, 'Reason (optional)', 'കാരണം (നിർബന്ധമില്ല)'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr(ctx, 'Cancel', 'റദ്ദാക്കുക')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(tr(ctx, 'Remove', 'നീക്കം ചെയ്യുക')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason != null && mounted) {
      await act('remove_member', {
        'user_id': member['user_id'],
        if (reason.isNotEmpty) 'reason': reason,
      });
    }
  }

  Future<void> safety(String action) async {
    final result = await showDialog<String>(
      context: context,
      builder: (context) => _SafetyDialog(action),
    );
    if (result == null || !mounted) return;
    await act(action == 'block' ? 'block' : 'report', {
      if (action != 'plan') 'user_id': plan['host_id'],
      if (action == 'plan') 'target_plan_id': plan['id'],
      if (action != 'block') 'reason': result,
    });
  }

  Future<void> share() => guard(context, () async {
    final contact = widget.contact;
    if (contact == null) {
      throw StateError(
        tr(
          context,
          'Add a trusted contact in Profile first.',
          'ആദ്യം പ്രൊഫൈലിൽ വിശ്വസ്ത കോൺടാക്റ്റ് ചേർക്കുക.',
        ),
      );
    }
    final message = tr(context, 'I’m at the plan', 'ഞാൻ പ്ലാനിന്റെ സ്ഥലത്താണ്');
    final uri = Uri(
      scheme: 'sms',
      path: contact['phone'] as String,
      query:
          'body=${Uri.encodeComponent('$message: ${plan['title']} · ${plan['exact_place']}')}',
    );
    final failure = tr(
      context,
      'Unable to open your SMS app.',
      'എസ്എംഎസ് ആപ്പ് തുറക്കാനായില്ല.',
    );
    if (!await launchUrl(uri)) throw StateError(failure);
  });

  void openMemberSheet({
    required String name,
    required bool isHost,
    int? score,
    bool canReport = false,
  }) {
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? 'P' : trimmed[0].toUpperCase();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: isHost ? lime : mint,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        fontFamily: displayFont,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trimmed.isEmpty
                              ? tr(sheet, 'Member', 'അംഗം')
                              : trimmed,
                          style: const TextStyle(
                            fontFamily: displayFont,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isHost ? green : lilac,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                isHost
                                    ? tr(sheet, 'Host', 'ഹോസ്റ്റ്')
                                    : tr(sheet, 'Going', 'പങ്കെടുക്കുന്നു'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isHost ? lime : ink,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: mint,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                score != null
                                    ? '$score% ${tr(sheet, 'show-up', 'ഹാജർ')}'
                                    : tr(sheet, 'New member', 'പുതിയ അംഗം'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: green,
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
              if (canReport) ...[
                const SizedBox(height: 16),
                const Divider(height: 1, color: line),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.flag_outlined),
                  title: Text(
                    tr(sheet, 'Report host', 'ഹോസ്റ്റിനെ റിപ്പോർട്ട് ചെയ്യുക'),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    safety('user');
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.block_outlined, color: danger),
                  title: Text(
                    tr(sheet, 'Block host', 'ഹോസ്റ്റിനെ തടയുക'),
                    style: const TextStyle(color: danger),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    safety('block');
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void openPlanOptionsSheet({
    required bool host,
    required bool approved,
    required bool isCompleted,
    required bool isCancelled,
    required bool ended,
    required bool chatOpen,
    required bool full,
    required Object? status,
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  tr(sheet, 'Plan options', 'പ്ലാൻ ക്രമീകരണങ്ങൾ'),
                  style: Theme.of(sheet).textTheme.titleLarge,
                ),
              ),
              if (widget.lifecycleV2 &&
                  host &&
                  !isCompleted &&
                  !isCancelled) ...[
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: Text(
                    tr(sheet, 'Edit or reschedule', 'തിരുത്തുക / സമയം മാറ്റുക'),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    editPlan();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(
                    tr(
                      sheet,
                      'Mark plan completed',
                      'പൂർത്തിയായതായി അടയാളപ്പെടുത്തുക',
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    act('complete_plan');
                  },
                ),
              ],
              if (host && !ended && !full && widget.available.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.person_add_alt_1_outlined),
                  title: Text(
                    tr(
                      sheet,
                      'Invite someone who’s free',
                      'ഒഴിവുള്ള ഒരാളെ ക്ഷണിക്കുക',
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(sheet);
                    final user = await showDialog<String>(
                      context: context,
                      builder: (ctx) => SimpleDialog(
                        title: Text(
                          tr(
                            ctx,
                            'Invite someone who’s free',
                            'ഒഴിവുള്ള ഒരാളെ ക്ഷണിക്കുക',
                          ),
                        ),
                        children: [
                          for (final person in widget.available)
                            SimpleDialogOption(
                              onPressed: () => Navigator.pop(ctx, person['id']),
                              child: Text(person['name'] as String),
                            ),
                        ],
                      ),
                    );
                    if (user != null && mounted) {
                      await act('invite', {'user_id': user});
                    }
                  },
                ),
              if (approved && widget.waitlistEnabled && !ended && chatOpen)
                ListTile(
                  leading: const Icon(Icons.schedule_send_outlined),
                  title: Text(
                    tr(sheet, "I'm running late", 'ഞാൻ കുറച്ച് വൈകും'),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    act('running_late');
                  },
                ),
              if (approved && host)
                ListTile(
                  leading: const Icon(Icons.qr_code_2_outlined),
                  title: Text(
                    tr(sheet, 'Show check-in code', 'ചെക്ക്-ഇൻ കോഡ് കാണിക്കുക'),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    guard(context, () async {
                      final res = await widget.repo.run(
                        'generate_checkin_code',
                        {'plan_id': plan['id']},
                      );
                      if (!mounted) return;
                      await showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(
                            tr(ctx, 'Check-in code', 'ചെക്ക്-ഇൻ കോഡ്'),
                          ),
                          content: Text(
                            '${res['code']}\n\n${tr(ctx, 'Share this code in person. Valid for 30 minutes.', 'ഈ കോഡ് നേരിട്ട് പങ്കിടുക. 30 മിനിറ്റ് സാധുവാണ്.')}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 3,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: Text(tr(ctx, 'Close', 'അടയ്ക്കുക')),
                            ),
                          ],
                        ),
                      );
                    });
                  },
                ),
              if (approved && !host && plan['checked_in'] != true)
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text(
                    tr(
                      sheet,
                      'Check in with code',
                      'കോഡ് ഉപയോഗിച്ച് ചെക്ക്-ഇൻ',
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(sheet);
                    final ctrl = TextEditingController();
                    final code = await showDialog<String>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(
                          tr(
                            ctx,
                            'Enter check-in code',
                            'ചെക്ക്-ഇൻ കോഡ് നൽകുക',
                          ),
                        ),
                        content: TextField(
                          controller: ctrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: InputDecoration(
                            labelText: tr(ctx, '6-digit code', '6 അക്ക കോഡ്'),
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(tr(ctx, 'Cancel', 'റദ്ദാക്കുക')),
                          ),
                          FilledButton(
                            onPressed: () =>
                                Navigator.pop(ctx, ctrl.text.trim()),
                            child: Text(tr(ctx, 'Verify', 'സ്ഥിരീകരിക്കുക')),
                          ),
                        ],
                      ),
                    );
                    ctrl.dispose();
                    if (code != null && code.isNotEmpty && mounted) {
                      await act('verify_checkin_code', {'code': code});
                    }
                  },
                ),
              if (approved && host)
                ListTile(
                  leading: const Icon(Icons.copy_outlined),
                  title: Text(
                    tr(
                      sheet,
                      'Repeat similar plan',
                      'സമാനമായ പ്ലാൻ വീണ്ടും ഉണ്ടാക്കുക',
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(sheet);
                    final posted = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CreatePlan(
                          repo: widget.repo,
                          template: (plan['category'] as String?) ?? 'chai',
                          privateNotes: widget.privateNotes,
                          existing: null,
                        ),
                      ),
                    );
                    if (posted == true && mounted) {
                      await reload();
                    }
                  },
                ),
              if (approved) ...[
                ListTile(
                  leading: const Icon(Icons.sms_outlined),
                  title: Text(
                    tr(sheet, 'Open SMS draft', 'എസ്എംഎസ് ഡ്രാഫ്റ്റ് തുറക്കുക'),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    share();
                  },
                ),
                if (widget.safetyV2)
                  ListTile(
                    leading: const Icon(Icons.shield_outlined),
                    title: Text(tr(sheet, 'Need help?', 'സഹായം വേണോ?')),
                    onTap: () {
                      Navigator.pop(sheet);
                      showNeedHelpSheet(
                        context,
                        plan: plan,
                        contacts: [
                          if (widget.trustedContacts.isNotEmpty)
                            ...widget.trustedContacts
                          else if (widget.contact != null)
                            widget.contact!,
                        ],
                      );
                    },
                  ),
              ],
              if (widget.lifecycleEnabled &&
                  !ended &&
                  (host || approved || status == 'requested')) ...[
                const Divider(height: 16, color: line),
                ListTile(
                  leading: const Icon(Icons.event_busy_outlined, color: danger),
                  title: Text(
                    host
                        ? tr(sheet, 'Cancel plan', 'പ്ലാൻ റദ്ദാക്കുക')
                        : tr(
                            sheet,
                            'Withdraw from plan',
                            'പ്ലാനിൽ നിന്ന് പിന്മാറുക',
                          ),
                    style: const TextStyle(
                      color: danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(sheet);
                    final label = host
                        ? tr(context, 'Cancel this plan', 'പ്ലാൻ റദ്ദാക്കുക')
                        : tr(
                            context,
                            'Withdraw from plan',
                            'പ്ലാനിൽ നിന്ന് പിന്മാറുക',
                          );
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(label),
                        content: Text(
                          host
                              ? tr(
                                  ctx,
                                  'Members will see the cancellation in My Plans.',
                                  'അംഗങ്ങൾക്ക് റദ്ദാക്കൽ എന്റെ പ്ലാനുകളിൽ കാണാം.',
                                )
                              : tr(
                                  ctx,
                                  'Your place or request will be released. You cannot rejoin this plan.',
                                  'ഈ പ്ലാനിലെ സ്ഥാനം നഷ്ടമാകും. വീണ്ടും ചേരാനാവില്ല.',
                                ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(tr(ctx, 'Go back', 'മടങ്ങുക')),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: Text(label),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true && mounted) {
                      await act(host ? 'cancel' : 'withdraw');
                    }
                  },
                ),
              ],
              if (!host) ...[
                const Divider(height: 16, color: line),
                ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: Text(
                    tr(sheet, 'Report plan', 'പ്ലാൻ റിപ്പോർട്ട് ചെയ്യുക'),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    safety('plan');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.person_off_outlined),
                  title: Text(
                    tr(sheet, 'Report host', 'ഹോസ്റ്റിനെ റിപ്പോർട്ട് ചെയ്യുക'),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    safety('user');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.block_outlined, color: danger),
                  title: Text(
                    tr(sheet, 'Block host', 'ഹോസ്റ്റിനെ തടയുക'),
                    style: const TextStyle(color: danger),
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    safety('block');
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = plan['member_status'];
    final host = status == 'host';
    final approved = host || status == 'approved';
    final start = starts(plan);
    final lifeStatus = plan['lifecycle_status'] as String?;
    final isCompleted =
        lifeStatus == 'completed' || plan['completed_at'] != null;
    final isCancelled = lifeStatus == 'cancelled' || plan['cancelled'] == true;
    final ended = isCompleted || isCancelled || !start.isAfter(DateTime.now());
    final chatOpen =
        !isCancelled &&
        start.add(const Duration(hours: 24)).isAfter(DateTime.now());
    final isUnlimited = plan['capacity_unlimited'] == true;
    final full =
        !isUnlimited &&
        plan['max_spots'] != null &&
        plan['joined'] >= plan['max_spots'];
    final isClosedPlan =
        plan['plan_type'] == 'closed' || plan['join_mode'] == 'approval';
    final members = rows(plan['members']);
    final pendingMembers = host && !ended
        ? members.where((m) => m['status'] == 'requested').toList()
        : const <PokamData>[];
    final approvedMembers = widget.lifecycleV2 && host && !ended
        ? members.where((m) => m['status'] == 'approved').toList()
        : const <PokamData>[];
    return Scaffold(
      appBar: SecondaryAppBar(
        title: tr(context, 'Plan details', 'പ്ലാൻ വിവരങ്ങൾ'),
        actions: [
          IconButton(
            tooltip: tr(context, 'Share plan', 'പ്ലാൻ പങ്കിടുക'),
            onPressed: () {
              const baseUrl = String.fromEnvironment(
                'POKAM_SHARE_BASE_URL',
                defaultValue: 'https://pokam.app/plan',
              );
              final link = '$baseUrl/${plan['id']}';
              final shortArea = formatShortArea(
                plan['area_name'] as String? ?? '',
              );
              final spotsText = isUnlimited
                  ? tr(context, 'Open spots', 'പരിധിയില്ലാത്ത ഇടങ്ങൾ')
                  : '${((plan['max_spots'] as int?) ?? 0) - ((plan['joined'] as int?) ?? 0)} ${tr(context, 'spots left', 'ഇടങ്ങൾ ബാക്കി')}';
              final whenText = planTime(context, start);
              final costText = costLabel(
                context,
                plan['estimated_cost'] as String?,
              );
              final cat = categories[plan['category']]!;
              final inviteText =
                  '${plan['title']}\n'
                  '📅 $whenText\n'
                  '📍 $shortArea\n'
                  '👥 $spotsText · $costText\n\n'
                  'Join on Pokam: $link';
              showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (sheet) => SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          tr(sheet, 'Invite friends', 'സുഹൃത്തുക്കളെ ക്ഷണിക്കുക'),
                          style: Theme.of(sheet).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: green,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: lime,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      'POKAM · ${categoryName(sheet, plan['category'] as String).toUpperCase()}',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.6,
                                        color: ink,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Icon(cat.$3, color: lime, size: 22),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                plan['title'] as String,
                                style: const TextStyle(
                                  fontFamily: displayFont,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '$whenText · $shortArea',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.9),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$spotsText · $costText',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: lime,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final copiedMsg = tr(
                              context,
                              'Invite copied — ready for WhatsApp or DMs!',
                              'ക്ഷണം കോപ്പി ചെയ്തു!',
                            );
                            await Clipboard.setData(
                              ClipboardData(text: inviteText),
                            );
                            HapticFeedback.lightImpact();
                            if (sheet.mounted) Navigator.pop(sheet);
                            messenger.showSnackBar(
                              SnackBar(content: Text(copiedMsg)),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: Text(
                            tr(
                              sheet,
                              'Copy invite text',
                              'ക്ഷണ സന്ദേശം കോപ്പി ചെയ്യുക',
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr(
                            sheet,
                            'Exact meeting spot and member details stay private.',
                            'കൃത്യമായ സ്ഥലവും അംഗങ്ങളുടെ വിവരങ്ങളും സ്വകാര്യമായിരിക്കും.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11, color: muted),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            tooltip: tr(context, 'Plan options', 'പ്ലാൻ ക്രമീകരണങ്ങൾ'),
            onPressed: busy
                ? null
                : () => openPlanOptionsSheet(
                    host: host,
                    approved: approved,
                    isCompleted: isCompleted,
                    isCancelled: isCancelled,
                    ended: ended,
                    chatOpen: chatOpen,
                    full: full,
                    status: status,
                  ),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        displacement: 28,
        onRefresh: reload,
        child: Content(
          children: [
            Panel(
              tone: mint,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconTile(
                        categories[plan['category']]!.$3,
                        tone: categories[plan['category']]!.$4,
                        size: 52,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${categoryName(context, plan['category'] as String).toUpperCase()} · ${isClosedPlan ? tr(context, 'Approval required', 'അംഗീകാരം വേണം') : tr(context, 'Open plan', 'ഓപ്പൺ')}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: green,
                              ),
                            ),
                            Text(
                              plan['title'] as String,
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${planTime(context, start)} · ${plan['duration_minutes'] ?? 90} ${tr(context, 'min', 'മിനിറ്റ്')}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isUnlimited
                        ? '${plan['joined']} ${tr(context, 'joined · Unlimited', 'ചേർന്നു · പരിധിയില്ല')} · ${costLabel(context, plan['estimated_cost'] as String?)}'
                        : '${plan['joined']} ${tr(context, 'of', '/')} ${plan['max_spots']} ${tr(context, 'joined', 'ചേർന്നു')} · ${costLabel(context, plan['estimated_cost'] as String?)}',
                    style: const TextStyle(color: muted, fontSize: 14),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Panel(
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => openMemberSheet(
                      name: plan['host_name'] as String? ?? '',
                      isHost: true,
                      score: plan['score'] as int?,
                      canReport: !host,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: lime,
                      child: Text(
                        ((plan['host_name'] as String?) ?? 'P')
                                .trim()
                                .isEmpty
                            ? 'P'
                            : (plan['host_name'] as String)
                                .trim()[0]
                                .toUpperCase(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                    ),
                    title: Text(
                      plan['host_name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(tr(context, 'Host', 'ഹോസ്റ്റ്')),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: mint,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            plan['score'] != null
                                ? '${plan['score']}% ${tr(context, 'show-up', 'ഹാജർ')}'
                                : tr(context, 'New', 'പുതിയത്'),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: green,
                            ),
                          ),
                        ),
                      ],
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: muted,
                      size: 20,
                    ),
                  ),
                  if (members.any((m) => m['status'] == 'approved')) ...[
                    const Divider(height: 12, color: line),
                    Builder(
                      builder: (ctx) {
                        final going = members
                            .where((m) => m['status'] == 'approved')
                            .toList();
                        final shown = going.take(5).toList();
                        final extra = going.length - shown.length;
                        final firstNames = shown
                            .map(
                              (m) => ((m['name'] as String?) ?? '')
                                  .trim()
                                  .split(RegExp(r'\s+'))
                                  .first,
                            )
                            .where((n) => n.isNotEmpty)
                            .take(2)
                            .join(', ');
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 28.0 + (shown.length - 1) * 18.0,
                                height: 28,
                                child: Stack(
                                  children: [
                                    for (var i = 0; i < shown.length; i++)
                                      Positioned(
                                        left: i * 18.0,
                                        child: Container(
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            color: i.isEven ? mint : lilac,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            ((shown[i]['name'] as String?) ??
                                                        'P')
                                                    .trim()
                                                    .isEmpty
                                                ? 'P'
                                                : (shown[i]['name'] as String)
                                                    .trim()[0]
                                                    .toUpperCase(),
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: ink,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  extra > 0
                                      ? '$firstNames +$extra ${tr(ctx, 'more going', 'പേർ കൂടി')}'
                                      : '${going.length} ${tr(ctx, 'going', 'പേർ ചേർന്നു')}${firstNames.isNotEmpty ? ' · $firstNames' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  const Divider(height: 12, color: line),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      approved ? Icons.place_outlined : Icons.lock_outline,
                      color: green,
                    ),
                    title: Text(
                      approved
                          ? plan['exact_place'] as String? ?? ''
                          : formatShortArea(
                              plan['area_name'] as String? ?? '',
                            ),
                    ),
                    subtitle: Text(
                      approved
                          ? tr(context, 'Meeting place', 'കൂടുന്ന സ്ഥലം')
                          : tr(
                              context,
                              'Exact place unlocks after joining',
                              'ചേർന്നതിന് ശേഷം കൃത്യമായ സ്ഥലം കാണാം',
                            ),
                    ),
                  ),
                  if (plan['description'] is String &&
                      (plan['description'] as String).trim().isNotEmpty) ...[
                    const Divider(height: 12, color: line),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(plan['description'] as String),
                      ),
                    ),
                  ],
                  if (approved &&
                      plan['additional_instructions'] is String &&
                      (plan['additional_instructions'] as String)
                          .trim()
                          .isNotEmpty) ...[
                    const Divider(height: 12, color: line),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '${tr(context, 'Instructions:', 'നിർദ്ദേശങ്ങൾ:')} ${plan['additional_instructions']}',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  const Divider(height: 12, color: line),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          isClosedPlan
                              ? tr(context, 'Closed Plan', 'ക്ലോസ്ഡ് പ്ലാൻ')
                              : tr(context, 'Open Plan', 'ഓപ്പൺ പ്ലാൻ'),
                          style: const TextStyle(
                            color: green,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          costLabel(context, plan['estimated_cost'] as String?),
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                        Text(
                          '${plan['duration_minutes'] ?? 90} ${tr(context, 'min', 'മിനിറ്റ്')}',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                        if (plan['activity_level'] != null)
                          Text(
                            (plan['activity_level'] as String).toUpperCase(),
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (isCancelled)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  tone: const Color(0xFFFDECEC),
                  child: Row(
                    children: [
                      const Icon(Icons.event_busy_rounded, color: danger),
                      const SizedBox(width: 10),
                      Text(
                        tr(context, 'Plan cancelled', 'പ്ലാൻ റദ്ദാക്കി'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (isCompleted && !isCancelled)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  tone: mint,
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_outline, color: green),
                      const SizedBox(width: 10),
                      Text(
                        tr(context, 'Plan completed', 'പ്ലാൻ പൂർത്തിയായി'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: green,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (status == 'requested')
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Text(
                    tr(
                      context,
                      'Waiting for the host to approve your request.',
                      'ഹോസ്റ്റിന്റെ അംഗീകാരത്തിനായി കാത്തിരിക്കുന്നു.',
                    ),
                  ),
                ),
              ),
            if (status == 'rejected')
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Text(
                    tr(
                      context,
                      'The host declined your request.',
                      'ഹോസ്റ്റ് അഭ്യർത്ഥന നിരസിച്ചു.',
                    ),
                  ),
                ),
              ),
            if (status == 'withdrawn')
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  tr(
                    context,
                    'You withdrew from this plan.',
                    'നിങ്ങൾ ഈ പ്ലാനിൽ നിന്ന് പിന്മാറി.',
                  ),
                  style: const TextStyle(color: muted),
                ),
              ),
            if (status == 'removed')
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Text(
                    plan['removed_reason'] is String &&
                            (plan['removed_reason'] as String).isNotEmpty
                        ? '${tr(context, 'You were removed from this plan.', 'നിങ്ങളെ ഈ പ്ലാനിൽ നിന്ന് നീക്കം ചെയ്തു.')} ${plan['removed_reason']}'
                        : tr(
                            context,
                            'You were removed from this plan.',
                            'നിങ്ങളെ ഈ പ്ലാനിൽ നിന്ന് നീക്കം ചെയ്തു.',
                          ),
                  ),
                ),
              ),
            if (approved && !host && plan['checked_in'] == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  tone: mint,
                  child: Row(
                    children: [
                      const Icon(Icons.verified_outlined, color: green),
                      const SizedBox(width: 8),
                      Text(
                        tr(
                          context,
                          'Attendance verified',
                          'ഹാജർ സ്ഥിരീകരിച്ചു',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            if (widget.waitlistEnabled &&
                host &&
                !ended &&
                plan['below_min'] == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Text(
                    '${tr(context, 'Below minimum participants', 'കുറഞ്ഞ അംഗങ്ങളുടെ എണ്ണം തികഞ്ഞിട്ടില്ല')} '
                    '(${plan['joined']}/${plan['min_participants'] ?? 2}).',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              ),
            if (widget.lifecycleV2 &&
                plan['needs_reconfirm'] == true &&
                !ended) ...[
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr(
                        context,
                        'The host updated the time or venue. Please confirm you can still make it.',
                        'ഹോസ്റ്റ് സമയമോ സ്ഥലമോ മാറ്റിയിട്ടുണ്ട്. പങ്കെടുക്കാമോ എന്ന് വീണ്ടും ഉറപ്പിക്കുക.',
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: busy ? null : () => act('reconfirm'),
                      child: Text(
                        tr(context, 'Reconfirm', 'വീണ്ടും ഉറപ്പിക്കുക'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (status == null && !ended) ...[
              FilledButton(
                onPressed: busy || full ? null : () => act('join'),
                child: Text(
                  full
                      ? tr(context, 'Plan is full', 'പ്ലാൻ നിറഞ്ഞു')
                      : plan['join_mode'] == 'approval' &&
                            plan['invited'] != true
                      ? tr(context, 'Request to join', 'ചേരാൻ അഭ്യർത്ഥിക്കുക')
                      : tr(context, 'Join plan', 'പ്ലാനിൽ ചേരുക'),
                ),
              ),
              if (widget.waitlistEnabled && full) ...[
                const SizedBox(height: 8),
                if (plan['waitlist_status'] == 'offered')
                  FilledButton(
                    onPressed: busy ? null : () => act('accept_waitlist_offer'),
                    child: Text(
                      tr(
                        context,
                        'Accept open spot (15 min)',
                        'ഒഴിവുള്ള ഇടം സ്വീകരിക്കുക',
                      ),
                    ),
                  )
                else if (plan['waitlist_status'] == 'waiting')
                  OutlinedButton(
                    onPressed: busy ? null : () => act('leave_waitlist'),
                    child: Text(
                      '${tr(context, 'Leave waitlist', 'വെയ്റ്റ്‌ലിസ്റ്റിൽ നിന്ന് മാറുക')} (#${plan['waitlist_position'] ?? 1})',
                    ),
                  )
                else
                  OutlinedButton(
                    onPressed: busy ? null : () => act('join_waitlist'),
                    child: Text(
                      tr(context, 'Join waitlist', 'വെയ്റ്റ്‌ലിസ്റ്റിൽ ചേരുക'),
                    ),
                  ),
              ],
            ],
            if (approved && chatOpen)
              FilledButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PlanChat(repo: widget.repo, plan: plan),
                  ),
                ),
                icon: const Icon(Icons.chat_bubble_outline),
                label: Text(tr(context, 'Open plan chat', 'പ്ലാൻ ചാറ്റ്')),
              ),
            if (approved && ended) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.reviews_outlined, size: 18),
                      label: Text(
                        tr(context, 'Feedback', 'അഭിപ്രായം'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () async {
                        final fb = await showFeedbackSheet(
                          context,
                          people: [
                            if (!host)
                              {
                                'user_id': plan['host_id'],
                                'name': plan['host_name'],
                              },
                            ...members.where(
                              (m) =>
                                  m['status'] == 'approved' &&
                                  m['user_id'] != widget.repo.userId,
                            ),
                          ],
                        );
                        if (fb != null && mounted) {
                          await act('submit_feedback', fb);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.fact_check_outlined, size: 18),
                      label: Text(
                        tr(context, 'Who came?', 'ആരൊക്കെ വന്നു?'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () async {
                        final checks = await showDialog<PokamData>(
                          context: context,
                          builder: (_) => _Attendance(
                            members: [
                              if (!host)
                                {
                                  'user_id': plan['host_id'],
                                  'name': plan['host_name'],
                                },
                              ...members.where(
                                (m) =>
                                    m['status'] == 'approved' &&
                                    m['user_id'] != widget.repo.userId,
                              ),
                            ],
                          ),
                        );
                        if (checks != null && mounted) {
                          await act('attendance', checks);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
            if (pendingMembers.isNotEmpty || approvedMembers.isNotEmpty) ...[
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(bottom: 8, left: 2),
                child: Text(
                  tr(context, 'Participants', 'അംഗങ്ങൾ').toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    color: muted,
                  ),
                ),
              ),
              Panel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < pendingMembers.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: line),
                      ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: lilac,
                          child: Icon(Icons.person_outline, color: ink),
                        ),
                        title: Text(
                          pendingMembers[i]['name'] as String,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          tr(context, 'Wants to join', 'ചേരാൻ ആഗ്രഹിക്കുന്നു'),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: tr(context, 'Decline', 'നിരസിക്കുക'),
                              onPressed: busy
                                  ? null
                                  : () => act('decide', {
                                      'user_id': pendingMembers[i]['user_id'],
                                      'approve': false,
                                    }),
                              icon: const Icon(Icons.close, color: danger),
                            ),
                            IconButton(
                              tooltip: tr(context, 'Approve', 'അംഗീകരിക്കുക'),
                              onPressed: busy || full
                                  ? null
                                  : () => act('decide', {
                                      'user_id': pendingMembers[i]['user_id'],
                                      'approve': true,
                                    }),
                              icon: const Icon(Icons.check, color: green),
                            ),
                          ],
                        ),
                      ),
                    ],
                    for (var i = 0; i < approvedMembers.length; i++) ...[
                      if (i > 0 || pendingMembers.isNotEmpty)
                        const Divider(height: 1, color: line),
                      ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: mint,
                          child: Icon(Icons.person_outline, color: green),
                        ),
                        title: Text(
                          approvedMembers[i]['name'] as String,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(tr(context, 'Joined', 'ചേർന്നു')),
                        trailing: TextButton(
                          onPressed: busy
                              ? null
                              : () => removeMember(approvedMembers[i]),
                          child: Text(
                            tr(context, 'Remove', 'നീക്കം'),
                            style: const TextStyle(color: danger),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SafetyDialog extends StatefulWidget {
  const _SafetyDialog(this.action);
  final String action;
  @override
  State<_SafetyDialog> createState() => _SafetyDialogState();
}

class _SafetyDialogState extends State<_SafetyDialog> {
  String reason = '';
  String? category;
  static const choices = {
    'harassment': ('Harassment', 'ഉപദ്രവം'),
    'safety': ('Threat or safety concern', 'ഭീഷണി അല്ലെങ്കിൽ സുരക്ഷാ പ്രശ്നം'),
    'spam': ('Spam or scam', 'സ്പാം അല്ലെങ്കിൽ തട്ടിപ്പ്'),
    'impersonation': ('Impersonation', 'ആൾമാറാട്ടം'),
    'content': ('Inappropriate content', 'അനുചിതമായ ഉള്ളടക്കം'),
    'other': ('Other', 'മറ്റുള്ളവ'),
  };
  @override
  Widget build(BuildContext context) {
    final block = widget.action == 'block';
    return AlertDialog(
      title: Text(
        block
            ? tr(context, 'Block this host?', 'ഹോസ്റ്റിനെ തടയണോ?')
            : tr(context, 'Submit a report', 'റിപ്പോർട്ട് അയയ്ക്കുക'),
      ),
      content: block
          ? Text(
              tr(
                context,
                'Their plans and chat messages will be hidden.',
                'അവരുടെ പ്ലാനുകളും സന്ദേശങ്ങളും മറയ്ക്കും.',
              ),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: tr(context, 'Category', 'വിഭാഗം'),
                    ),
                    items: [
                      for (final entry in choices.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            tr(context, entry.value.$1, entry.value.$2),
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => category = value),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    maxLength: 260,
                    onChanged: (value) => setState(() => reason = value.trim()),
                    decoration: InputDecoration(
                      labelText: tr(
                        context,
                        'Details (optional)',
                        'വിശദാംശങ്ങൾ (ഐച്ഛികം)',
                      ),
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
          onPressed: block || category != null
              ? () => Navigator.pop(
                  context,
                  block ? '' : '[$category] $reason'.trim(),
                )
              : null,
          child: Text(
            block
                ? tr(context, 'Block', 'തടയുക')
                : tr(context, 'Report', 'റിപ്പോർട്ട് ചെയ്യുക'),
          ),
        ),
      ],
    );
  }
}

class _Attendance extends StatefulWidget {
  const _Attendance({required this.members});
  final List<PokamData> members;
  @override
  State<_Attendance> createState() => _AttendanceState();
}

class _AttendanceState extends State<_Attendance> {
  final checks = <String, bool>{};
  int rating = 0;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(context, 'Who came?', 'ആരൊക്കെ വന്നു?')),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final member in widget.members) ...[
            Text(member['name'] as String),
            Wrap(
              spacing: 8,
              children: [
                for (final came in [true, false])
                  ChoiceChip(
                    label: Text(
                      came
                          ? tr(context, 'Yes', 'അതെ')
                          : tr(context, 'No', 'ഇല്ല'),
                    ),
                    selected: checks[member['user_id']] == came,
                    onSelected: (_) => setState(
                      () => checks[member['user_id'] as String] = came,
                    ),
                  ),
              ],
            ),
          ],
          Text(tr(context, 'Rate this plan', 'പ്ലാൻ വിലയിരുത്തുക')),
          Wrap(
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i / 5',
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 44,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () => setState(() => rating = i),
                  icon: Icon(
                    i <= rating
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                  ),
                ),
            ],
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
        onPressed: checks.isEmpty && rating == 0
            ? null
            : () => Navigator.pop(context, {
                'checks': checks,
                'rating': rating == 0 ? null : rating,
              }),
        child: Text(tr(context, 'Save', 'സൂക്ഷിക്കുക')),
      ),
    ],
  );
}

class PlanChat extends StatefulWidget {
  const PlanChat({super.key, required this.repo, required this.plan});
  final PokamRepository repo;
  final PokamData plan;
  @override
  State<PlanChat> createState() => _PlanChatState();
}

class _PlanChatState extends State<PlanChat> {
  final composer = TextEditingController();
  final scroll = ScrollController();
  Timer? timer;
  RealtimeChannel? channel;
  List<PokamData> messages = [];
  Future<void>? refreshInProgress;
  bool refreshQueued = false;
  bool sending = false, closed = false, loaded = false, canSharePin = false;
  bool live = false;
  String? error;
  PokamData get planId => {'plan_id': widget.plan['id']};
  DateTime get closesAt => starts(widget.plan).add(const Duration(hours: 24));

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
    final repo = widget.repo;
    if (repo is SupabaseRepository) {
      channel = repo.client
          .channel('pokam-chat-${widget.plan['id']}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'pokam_chat_updates',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'plan_id',
              value: widget.plan['id'],
            ),
            callback: (_) => unawaited(refresh()),
          )
          .subscribe((status, _) {
            if (!mounted) return;
            final subscribed = status == RealtimeSubscribeStatus.subscribed;
            if (live != subscribed) setState(() => live = subscribed);
            if (subscribed) unawaited(refresh());
          });
    }
    // Also recheck authorization when a removal or block prevents further socket events.
    timer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => unawaited(refresh()),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    final repo = widget.repo;
    if (repo is SupabaseRepository && channel != null) {
      repo.client.removeChannel(channel!);
    }
    composer.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> refresh() {
    refreshQueued = true;
    return refreshInProgress ??= drainRefreshes().whenComplete(() {
      refreshInProgress = null;
    });
  }

  Future<void> drainRefreshes() async {
    while (refreshQueued && mounted) {
      refreshQueued = false;
      if (!closesAt.isAfter(DateTime.now())) {
        if (!closed) {
          setState(() {
            closed = true;
            messages = [];
          });
        }
        return;
      }
      try {
        final result = await widget.repo.run('chat', planId);
        if (mounted) {
          setState(() {
            messages = rows(result['messages']);
            canSharePin = result['chat_pins_enabled'] == true;
            error = null;
            loaded = true;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            messages = [];
            loaded = true;
            error = tr(
              context,
              'Could not load this chat. Retrying…',
              'ചാറ്റ് ലോഡ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കുന്നു…',
            );
          });
        }
      }
    }
  }

  Future<void> sharePin() async {
    if (sending || closed || error != null) return;
    final location = await Navigator.push<LocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => const LocationPickerScreen(
          titleEn: 'Choose a public meetup pin',
          titleMl: 'പൊതുസ്ഥലത്തെ പിൻ തിരഞ്ഞെടുക്കുക',
        ),
      ),
    );
    if (!mounted || location == null || closed || error != null || sending) {
      return;
    }
    final share = await showDialog<bool>(
      context: context,
      builder: (sheet) => AlertDialog(
        title: Text(
          tr(sheet, 'Share approximate pin?', 'ഏകദേശ സ്ഥലം പങ്കിടണോ?'),
        ),
        content: Text(
          tr(
            sheet,
            'The host and confirmed members can open this one-time pin. Choose a public place and avoid sharing your home address.',
            'ഹോസ്റ്റിനും ചേർന്ന അംഗങ്ങൾക്കും ഈ സ്ഥലം കാണാം. പൊതുസ്ഥലം തിരഞ്ഞെടുക്കുക. വീടിന്റെ വിലാസം പങ്കുവയ്ക്കരുത്.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(sheet, false),
            child: Text(tr(sheet, 'Cancel', 'റദ്ദാക്കുക')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(sheet, true),
            child: Text(tr(sheet, 'Share pin', 'പിൻ പങ്കിടുക')),
          ),
        ],
      ),
    );
    if (!mounted || share != true || closed || error != null || sending) return;
    setState(() => sending = true);
    await guard(context, () async {
      await widget.repo.run('send_chat_pin', {
        ...planId,
        'lat': coarseCoordinate(location.lat),
        'lng': coarseCoordinate(location.lng),
      });
      await refresh();
      if (mounted && scroll.hasClients) scroll.jumpTo(0);
    });
    if (mounted) setState(() => sending = false);
  }

  Future<void> openPin(Map pin) async {
    if (closed || !closesAt.isAfter(DateTime.now())) return;
    final lat = pin['lat'] as num;
    final lng = pin['lng'] as num;
    final url = Uri.https('www.openstreetmap.org', '/', {
      'mlat': '$lat',
      'mlon': '$lng',
    }).replace(fragment: 'map=14/$lat/$lng');
    await guard(context, () async {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        if (!mounted) return;
        throw StateError(
          tr(context, 'Could not open the map.', 'മാപ്പ് തുറക്കാനായില്ല.'),
        );
      }
    });
  }

  Future<void> send() async {
    final text = composer.text.trim();
    if (text.isEmpty || sending || closed || error != null) return;
    setState(() => sending = true);
    await guard(context, () async {
      await widget.repo.run('send', {...planId, 'text': text});
      if (!mounted) return;
      if (composer.text.trim() == text) composer.clear();
      await refresh();
      if (mounted && scroll.hasClients) scroll.jumpTo(0);
    });
    if (mounted) setState(() => sending = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SecondaryAppBar(title: widget.plan['title'] as String),
    body: SafeArea(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: mint,
              border: Border(bottom: BorderSide(color: line)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: closed ? muted : (live ? green : Colors.orange),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        closed
                            ? tr(context, 'Chat closed', 'ചാറ്റ് അടച്ചു')
                            : live
                            ? tr(
                                context,
                                'Live · Group chat',
                                'തത്സമയം · ഗ്രൂപ്പ് ചാറ്റ്',
                              )
                            : tr(
                                context,
                                'Connecting · Group chat',
                                'കണക്റ്റുചെയ്യുന്നു · ഗ്രൂപ്പ് ചാറ്റ്',
                              ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                      if (!closed)
                        Text(
                          '${tr(context, 'Closes', 'അടയ്ക്കുന്നത്')} · ${planTime(context, closesAt)}',
                          style: const TextStyle(color: muted, fontSize: 11.5),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (error != null)
            Container(
              width: double.infinity,
              color: const Color(0xFFFDECEC),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                error!,
                style: const TextStyle(color: danger, fontSize: 12.5),
              ),
            ),
          Expanded(
            child: !loaded && !closed
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: const [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SkeletonBox(width: 210, height: 54, radius: 18),
                      ),
                      SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: SkeletonBox(width: 170, height: 48, radius: 18),
                      ),
                      SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SkeletonBox(width: 230, height: 60, radius: 18),
                      ),
                      SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: SkeletonBox(width: 145, height: 44, radius: 18),
                      ),
                    ],
                  )
                : ListView(
                    controller: scroll,
                    reverse: messages.isNotEmpty,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                    children: [
                      if (loaded &&
                          messages.isEmpty &&
                          error == null &&
                          !closed) ...[
                        const SizedBox(height: 12),
                        Panel(
                          child: Column(
                            children: [
                              const IconTile(
                                Icons.chat_bubble_outline_rounded,
                                tone: mint,
                                color: green,
                                size: 48,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                tr(
                                  context,
                                  'Say hi to the group',
                                  'ഗ്രൂപ്പിൽ ആദ്യ സന്ദേശം അയയ്ക്കുക',
                                ),
                                style: const TextStyle(
                                  fontFamily: displayFont,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tr(
                                  context,
                                  'Coordinate meeting spots or let everyone know you’re on the way.',
                                  'കാണുന്ന സ്ഥലം ഉറപ്പിക്കാനോ എത്തുന്ന സമയം അറിയിക്കാനോ ഉപയോഗിക്കാം.',
                                ),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (!closed)
                        for (final message in messages.reversed)
                          Builder(
                            builder: (ctx) {
                              final mine =
                                  message['user_id'] == widget.repo.userId;
                              final name =
                                  (message['name'] as String?) ?? 'Member';
                              final initials = name
                                  .trim()
                                  .split(RegExp(r'\s+'))
                                  .take(2)
                                  .map((w) => w.isEmpty ? '' : w[0])
                                  .join()
                                  .toUpperCase();
                              final stamp = DateTime.tryParse(
                                message['created_at'] as String? ?? '',
                              );
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  mainAxisAlignment: mine
                                      ? MainAxisAlignment.end
                                      : MainAxisAlignment.start,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (!mine) ...[
                                      CircleAvatar(
                                        radius: 14,
                                        backgroundColor: lilac,
                                        child: Text(
                                          initials.isEmpty ? 'P' : initials,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: ink,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Flexible(
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth:
                                              MediaQuery.sizeOf(ctx).width *
                                              0.76,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.fromLTRB(
                                            13,
                                            9,
                                            13,
                                            8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: mine ? green : Colors.white,
                                            borderRadius: BorderRadius.only(
                                              topLeft: const Radius.circular(
                                                18,
                                              ),
                                              topRight: const Radius.circular(
                                                18,
                                              ),
                                              bottomLeft: Radius.circular(
                                                mine ? 18 : 4,
                                              ),
                                              bottomRight: Radius.circular(
                                                mine ? 4 : 18,
                                              ),
                                            ),
                                            border: mine
                                                ? null
                                                : Border.all(color: line),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              if (!mine)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        bottom: 3,
                                                      ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                color: green,
                                                              ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      InkWell(
                                                        onTap: () => guard(ctx, () async {
                                                          final reason =
                                                              await showDialog<
                                                                String
                                                              >(
                                                                context: ctx,
                                                                builder: (_) =>
                                                                    const _SafetyDialog(
                                                                      'user',
                                                                    ),
                                                              );
                                                          if (reason == null ||
                                                              !ctx.mounted) {
                                                            return;
                                                          }
                                                          await widget.repo.run(
                                                            'report_safety',
                                                            {
                                                              'message_id':
                                                                  message['id'],
                                                              'category':
                                                                  reason
                                                                      .contains(
                                                                        ':',
                                                                      )
                                                                  ? reason
                                                                        .split(
                                                                          ':',
                                                                        )
                                                                        .first
                                                                  : 'other',
                                                              'reason': reason,
                                                            },
                                                          );
                                                          if (ctx.mounted) {
                                                            ScaffoldMessenger.of(
                                                              ctx,
                                                            ).showSnackBar(
                                                              SnackBar(
                                                                content: Text(
                                                                  tr(
                                                                    ctx,
                                                                    'Report submitted',
                                                                    'റിപ്പോർട്ട് അയച്ചു',
                                                                  ),
                                                                ),
                                                              ),
                                                            );
                                                          }
                                                        }),
                                                        child: const Icon(
                                                          Icons.flag_outlined,
                                                          size: 13,
                                                          color: muted,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              if (message['pin']
                                                  case final Map pin) ...[
                                                InkWell(
                                                  onTap: () => openPin(pin),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .location_on_rounded,
                                                        color: mine
                                                            ? lime
                                                            : green,
                                                        size: 19,
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Flexible(
                                                        child: Text(
                                                          tr(
                                                            ctx,
                                                            'Meetup pin · Tap to open',
                                                            'സ്ഥലം · തുറക്കാൻ ടാപ്പ് ചെയ്യുക',
                                                          ),
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: mine
                                                                ? Colors.white
                                                                : ink,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (mine)
                                                  TextButton(
                                                    style: TextButton.styleFrom(
                                                      foregroundColor: lime,
                                                      padding: EdgeInsets.zero,
                                                      minimumSize: const Size(
                                                        0,
                                                        28,
                                                      ),
                                                    ),
                                                    onPressed: () =>
                                                        guard(ctx, () async {
                                                          await widget.repo.run(
                                                            'remove_chat_pin',
                                                            {
                                                              ...planId,
                                                              'message_id':
                                                                  message['id'],
                                                            },
                                                          );
                                                          await refresh();
                                                        }),
                                                    child: Text(
                                                      tr(
                                                        ctx,
                                                        'Remove pin',
                                                        'പിൻ നീക്കുക',
                                                      ),
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                              ] else
                                                Text(
                                                  message['text'] as String,
                                                  style: TextStyle(
                                                    fontSize: 14.5,
                                                    height: 1.32,
                                                    color: mine
                                                        ? Colors.white
                                                        : ink,
                                                  ),
                                                ),
                                              if (stamp != null)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 3,
                                                      ),
                                                  child: Text(
                                                    MaterialLocalizations.of(
                                                      ctx,
                                                    ).formatTimeOfDay(
                                                      TimeOfDay.fromDateTime(
                                                        stamp.toLocal(),
                                                      ),
                                                    ),
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      color: mine
                                                          ? Colors.white
                                                                .withValues(
                                                                  alpha: 0.72,
                                                                )
                                                          : muted,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                    ],
                  ),
          ),
          if (!closed) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
              child: Row(
                children: [
                  for (final quick in [
                    tr(context, 'Hey everyone!', 'ഹലോ എല്ലാവർക്കും!'),
                    tr(context, 'On my way!', 'ഞാൻ വരുന്നു!'),
                    tr(context, '5 min away', '5 മിനിറ്റിൽ എത്തും'),
                    tr(context, 'I’m here', 'ഞാൻ എത്തി'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: line),
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          quick,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: sending || error != null
                            ? null
                            : () => composer.text = quick,
                      ),
                    ),
                ],
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: line)),
              ),
              padding: const EdgeInsets.fromLTRB(8, 8, 10, 10),
              child: Row(
                children: [
                  if (canSharePin)
                    IconButton(
                      onPressed: sending || error != null ? null : sharePin,
                      tooltip: tr(
                        context,
                        'Share a meetup pin',
                        'സ്ഥലം പങ്കിടുക',
                      ),
                      icon: const Icon(
                        Icons.add_location_alt_outlined,
                        color: green,
                      ),
                    ),
                  Expanded(
                    child: TextField(
                      controller: composer,
                      enabled: error == null,
                      maxLength: 500,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => send(),
                      decoration: InputDecoration(
                        counterText: '',
                        filled: true,
                        fillColor: const Color(0xFFF7F7EF),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        hintText: tr(
                          context,
                          'Write a message…',
                          'സന്ദേശം എഴുതുക…',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: green,
                      foregroundColor: lime,
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: sending || error != null ? null : send,
                    tooltip: tr(context, 'Send message', 'സന്ദേശം അയയ്ക്കുക'),
                    icon: const Icon(Icons.send_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
