import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/area_map.dart';
import '../core/ui.dart';
import '../data/repository.dart';
import 'discover.dart';
import 'connections.dart';
import 'location_picker.dart';
import 'safety.dart';

class CreatePlan extends StatefulWidget {
  const CreatePlan({
    super.key,
    required this.repo,
    this.template = '',
    this.existing,
  });
  final PokamRepository repo;
  final String template;
  final PokamData? existing;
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
  late String eligibility =
      (widget.existing?['eligibility'] as String?) ??
      (widget.existing?['women_only'] == true ? 'women_only' : 'everyone');
  late bool capacityUnlimited =
      widget.existing?['capacity_unlimited'] == true;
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
        'plan_type': planType,
        'visibility': visibility,
        'eligibility': eligibility,
        'join_mode': approval ? 'approval' : 'open',
        'women_only': women,
        if (!editing) 'lat': point!.lat,
        if (!editing) 'lng': point!.lng,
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
              : '${tr(context, 'Step', 'ഘട്ടം')} ${step + 1}/4 · ${stepTitles[step]}',
          onBack: handleBack,
        ),
        body: Form(
          key: form,
          child: Column(
            children: [
              LinearProgressIndicator(
                value: (step + 1) / 4,
                minHeight: 3,
                backgroundColor: line,
                color: green,
              ),
              Expanded(
                child: Content(
                  children: [
                    if (step == 0) ...[
                      Text(
                        tr(context, 'Choose an activity', 'ഒരു ആക്റ്റിവിറ്റി തിരഞ്ഞെടുക്കുക'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final key in categories.keys)
                            ChoiceChip(
                              showCheckmark: false,
                              label: Text(categoryName(context, key)),
                              avatar: Icon(categories[key]!.$3, size: 16),
                              selected: category == key,
                              onSelected: (_) => setState(() => category = key),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: title,
                        maxLength: 80,
                        decoration: InputDecoration(
                          labelText: tr(context, 'Plan title', 'പ്ലാനിന്റെ പേര്'),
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
                    if (step == 1) ...[
                      Panel(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.schedule, color: green),
                              title: Text(tr(context, 'Starts', 'തുടക്കം')),
                              subtitle: Text(
                                '${planTime(context, start)} → ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(end))}',
                              ),
                              trailing: const Icon(Icons.edit_calendar_outlined),
                              onTap: chooseTime,
                            ),
                            ListTile(
                              leading: const Icon(Icons.timelapse_outlined),
                              title: Text(tr(context, 'Duration', 'സമയദൈർഘ്യം')),
                              trailing: DropdownButton<int>(
                                value: [30, 60, 90, 120, 180].contains(durationMinutes)
                                    ? durationMinutes
                                    : 90,
                                underline: const SizedBox.shrink(),
                                items: [
                                  for (final mins in const [30, 60, 90, 120, 180])
                                    DropdownMenuItem(
                                      value: mins,
                                      child: Text('$mins ${tr(context, 'min', 'മിനിറ്റ്')}'),
                                    ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    setState(() => durationMinutes = value);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: () async {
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
                        icon: const Icon(Icons.map_outlined),
                        label: Text(
                          point == null
                              ? tr(context, 'Pick area on map', 'മാപ്പിൽ സ്ഥലം തിരഞ്ഞെടുക്കുക')
                              : tr(context, 'Change map pin', 'മാപ്പ് പിൻ മാറ്റുക'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: area,
                        maxLength: 80,
                        decoration: InputDecoration(
                          labelText: tr(context, 'Public area (everyone sees)', 'പൊതുവായ പ്രദേശം'),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: place,
                        maxLength: 150,
                        decoration: InputDecoration(
                          labelText: tr(
                            context,
                            'Exact public meeting place (members only)',
                            'കൃത്യമായ പൊതുസ്ഥലം (അംഗങ്ങൾക്ക് മാത്രം)',
                          ),
                        ),
                      ),
                      Text(
                        tr(
                          context,
                          'Choose a populated public place (cafe, park, turf). Avoid private homes for first-time meetups.',
                          'ജനസാന്നിധ്യമുള്ള പൊതുസ്ഥലം തിരഞ്ഞെടുക്കുക. സ്വകാര്യ വീടുകൾ ഒഴിവാക്കുക.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    if (step == 2) ...[
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(context, 'Participation type', 'പങ്കാളിത്ത രീതി'),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                ChoiceChip(
                                  showCheckmark: false,
                                  selected: planType == 'open',
                                  avatar: const Icon(Icons.lock_open_outlined, size: 16),
                                  label: Text(tr(context, 'Join instantly', 'നേരിട്ട് ചേരാം')),
                                  onSelected: (_) => setState(() => planType = 'open'),
                                ),
                                ChoiceChip(
                                  showCheckmark: false,
                                  selected: planType == 'closed',
                                  avatar: const Icon(Icons.lock_outline, size: 16),
                                  label: Text(tr(context, 'Request approval', 'അംഗീകാരം വേണം')),
                                  onSelected: (_) => setState(() => planType = 'closed'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Panel(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            SwitchListTile(
                              value: capacityUnlimited,
                              onChanged: (value) => setState(() => capacityUnlimited = value),
                              title: Text(tr(context, 'Unlimited participants', 'പരിധിയില്ലാത്ത അംഗങ്ങൾ')),
                            ),
                            if (!capacityUnlimited)
                              ListTile(
                                leading: const Icon(Icons.group_outlined),
                                title: Text(tr(context, 'Max participants', 'പരമാവധി അംഗങ്ങൾ')),
                                subtitle: Text(tr(context, 'Includes you', 'നിങ്ങളുൾപ്പെടെ')),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: tr(context, 'Fewer spots', 'കുറയ്ക്കുക'),
                                      onPressed: spots <= minAllowedSpots
                                          ? null
                                          : () => setState(() {
                                              spots--;
                                              if (minParticipants > spots) minParticipants = spots;
                                            }),
                                      icon: const Icon(Icons.remove),
                                    ),
                                    Text('$spots'),
                                    IconButton(
                                      tooltip: tr(context, 'More spots', 'കൂട്ടുക'),
                                      onPressed: spots >= 500
                                          ? null
                                          : () => setState(() => spots++),
                                      icon: const Icon(Icons.add),
                                    ),
                                  ],
                                ),
                              ),
                            if (!capacityUnlimited)
                              ListTile(
                                leading: const Icon(Icons.people_outline),
                                title: Text(tr(context, 'Minimum participants', 'കുറഞ്ഞ അംഗങ്ങൾ')),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: tr(context, 'Fewer minimum', 'കുറയ്ക്കുക'),
                                      onPressed: minParticipants <= 2
                                          ? null
                                          : () => setState(() => minParticipants--),
                                      icon: const Icon(Icons.remove),
                                    ),
                                    Text('$minParticipants'),
                                    IconButton(
                                      tooltip: tr(context, 'More minimum', 'കൂട്ടുക'),
                                      onPressed: minParticipants >= spots
                                          ? null
                                          : () => setState(() => minParticipants++),
                                      icon: const Icon(Icons.add),
                                    ),
                                  ],
                                ),
                              ),
                            ListTile(
                              leading: const Icon(Icons.visibility_outlined),
                              title: Text(tr(context, 'Visibility', 'ദൃശ്യത')),
                              trailing: DropdownButton<String>(
                                value: visibility,
                                underline: const SizedBox.shrink(),
                                items: [
                                  DropdownMenuItem(
                                    value: 'public',
                                    child: Text(tr(context, 'Public', 'പൊതുവായത്')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'unlisted',
                                    child: Text(tr(context, 'Unlisted', 'ലിങ്ക് മാത്രം')),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => visibility = v);
                                },
                              ),
                            ),
                            ListTile(
                              leading: const Icon(Icons.diversity_3_outlined),
                              title: Text(tr(context, 'Eligibility', 'യോഗ്യത')),
                              trailing: DropdownButton<String>(
                                value: eligibility,
                                underline: const SizedBox.shrink(),
                                items: [
                                  DropdownMenuItem(
                                    value: 'everyone',
                                    child: Text(tr(context, 'Everyone', 'എല്ലാവർക്കും')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'women_only',
                                    child: Text(tr(context, 'Women only', 'സ്ത്രീകൾക്ക് മാത്രം')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'adults_only',
                                    child: Text(tr(context, 'Adults (18+)', 'മുതിർന്നവർ (18+)')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'youth_only',
                                    child: Text(tr(context, 'Youth (13–17)', 'യുവാക്കൾ (13–17)')),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => eligibility = v);
                                },
                              ),
                            ),
                            ListTile(
                              leading: const Icon(Icons.payments_outlined),
                              title: Text(tr(context, 'Estimated cost', 'ഏകദേശ ചെലവ്')),
                              trailing: DropdownButton<String>(
                                value: estimatedCost,
                                underline: const SizedBox.shrink(),
                                items: [
                                  for (final c in const ['free', 'under_100', '100_300', '300_plus'])
                                    DropdownMenuItem(value: c, child: Text(costLabel(context, c))),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => estimatedCost = v);
                                },
                              ),
                            ),
                            ListTile(
                              leading: const Icon(Icons.flag_outlined),
                              title: Text(tr(context, 'Activity level', 'ലെവൽ')),
                              trailing: DropdownButton<String>(
                                value: activityLevel,
                                underline: const SizedBox.shrink(),
                                items: [
                                  DropdownMenuItem(
                                    value: 'beginner',
                                    child: Text(tr(context, 'Beginner-friendly', 'തുടക്കക്കാർക്ക്')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'casual',
                                    child: Text(tr(context, 'Casual', 'സാധാരണ')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'active',
                                    child: Text(tr(context, 'Active', 'സജീവം')),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => activityLevel = v);
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: instructions,
                        maxLength: 400,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: tr(
                            context,
                            'Additional instructions (optional)',
                            'കൂടുതൽ നിർദ്ദേശങ്ങൾ (നിർബന്ധമില്ല)',
                          ),
                        ),
                      ),
                    ],
                    if (step == 3) ...[
                      Text(
                        tr(context, 'Public preview (everyone sees)', 'പൊതു പ്രിവ്യൂ'),
                        style: const TextStyle(fontWeight: FontWeight.w700, color: muted),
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
                                    style: Theme.of(context).textTheme.titleLarge,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setState(() => step = 0),
                                  child: Text(tr(context, 'Edit', 'തിരുത്തുക')),
                                ),
                              ],
                            ),
                            Text('${categoryName(context, category)} · ${area.text.trim()}'),
                            Text('${planTime(context, start)} · $durationMinutes ${tr(context, 'min', 'മിനിറ്റ്')}'),
                            Text(
                              '${planType == 'closed' ? tr(context, 'Approval required', 'അംഗീകാരം വേണം') : tr(context, 'Open plan', 'ഓപ്പൺ')} · '
                              '${capacityUnlimited ? tr(context, 'Unlimited', 'പരിധിയില്ല') : '$spots ${tr(context, 'spots', 'ഇടങ്ങൾ')}'} · '
                              '${costLabel(context, estimatedCost)}',
                              style: const TextStyle(color: muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr(context, 'Approved members only', 'അംഗീകൃത അംഗങ്ങൾക്ക് മാത്രം'),
                        style: const TextStyle(fontWeight: FontWeight.w700, color: muted),
                      ),
                      const SizedBox(height: 6),
                      Panel(
                        child: Row(
                          children: [
                            const Icon(Icons.lock_outline, color: green),
                            const SizedBox(width: 10),
                            Expanded(child: Text(place.text.trim())),
                            TextButton(
                              onPressed: () => setState(() => step = 1),
                              child: Text(tr(context, 'Edit', 'തിരുത്തുക')),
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
                            ? tr(context, 'Save changes', 'മാറ്റങ്ങൾ സംരക്ഷിക്കുക')
                            : tr(context, 'Publish plan', 'പ്ലാൻ പോസ്റ്റ് ചെയ്യുക'),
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
        builder: (_) => CreatePlan(repo: widget.repo, existing: plan),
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

  @override
  Widget build(BuildContext context) {
    final status = plan['member_status'];
    final host = status == 'host';
    final approved = host || status == 'approved';
    final start = starts(plan);
    final lifeStatus = plan['lifecycle_status'] as String?;
    final isCompleted =
        lifeStatus == 'completed' || plan['completed_at'] != null;
    final isCancelled =
        lifeStatus == 'cancelled' || plan['cancelled'] == true;
    final ended = isCompleted || isCancelled || !start.isAfter(DateTime.now());
    final chatOpen = !isCancelled &&
        start.add(const Duration(hours: 24)).isAfter(DateTime.now());
    final isUnlimited = plan['capacity_unlimited'] == true;
    final full =
        !isUnlimited &&
        plan['max_spots'] != null &&
        plan['joined'] >= plan['max_spots'];
    final isClosedPlan =
        plan['plan_type'] == 'closed' || plan['join_mode'] == 'approval';
    final members = rows(plan['members']);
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
              final preview =
                  '${plan['title']}\n'
                  '${plan['area_name']} · ${planTime(context, start)}\n'
                  '${costLabel(context, plan['estimated_cost'] as String?)}\n'
                  '$link';
              showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (sheet) => SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          tr(sheet, 'Share public preview', 'പൊതു വിവരങ്ങൾ പങ്കിടുക'),
                          style: Theme.of(sheet).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Panel(child: SelectableText(preview)),
                        const SizedBox(height: 8),
                        Text(
                          tr(
                            sheet,
                            'Exact venue and participant details are never included in public links.',
                            'കൃത്യമായ സ്ഥലവും അംഗങ്ങളുടെ വിവരങ്ങളും പൊതു ലിങ്കിൽ ഉൾപ്പെടുത്തുന്നില്ല.',
                          ),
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
          if (!host)
            PopupMenuButton<String>(
              enabled: !busy,
              onSelected: safety,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'plan',
                  child: Text(
                    tr(context, 'Report plan', 'പ്ലാൻ റിപ്പോർട്ട് ചെയ്യുക'),
                  ),
                ),
                PopupMenuItem(
                  value: 'user',
                  child: Text(
                    tr(
                      context,
                      'Report host',
                      'ഹോസ്റ്റിനെ റിപ്പോർട്ട് ചെയ്യുക',
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: Text(tr(context, 'Block host', 'ഹോസ്റ്റിനെ തടയുക')),
                ),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(
        displacement: 28,
        onRefresh: reload,
        child: Content(
          children: [
            // Dedicated non-tappable summary header (no repeated PlanCard).
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: categories[plan['category']]!.$4,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          categories[plan['category']]!.$3,
                          color: ink,
                          size: 22,
                        ),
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
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text(plan['host_name'] as String),
                    subtitle: Text(tr(context, 'Host', 'ഹോസ്റ്റ്')),
                  ),
                  const Divider(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      approved ? Icons.place_outlined : Icons.lock_outline,
                      color: green,
                    ),
                    title: Text(
                      approved
                          ? plan['exact_place'] as String? ?? ''
                          : plan['area_name'] as String,
                    ),
                    subtitle: Text(
                      approved
                          ? tr(context, 'Meeting place', 'കൂടുന്ന സ്ഥലം')
                          : tr(
                              context,
                              'Exact place unlocks after approval',
                              'അംഗീകാരത്തിന് ശേഷം കൃത്യമായ സ്ഥലം കാണാം',
                            ),
                    ),
                  ),
                  if (plan['description'] is String &&
                      (plan['description'] as String).trim().isNotEmpty) ...[
                    const Divider(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(plan['description'] as String),
                      ),
                    ),
                  ],
                  if (plan['additional_instructions'] is String &&
                      (plan['additional_instructions'] as String)
                          .trim()
                          .isNotEmpty) ...[
                    const Divider(height: 12),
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
                  const Divider(height: 12),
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
            if (status == 'requested')
              Panel(
                child: Text(
                  tr(
                    context,
                    'Waiting for the host to approve your request.',
                    'ഹോസ്റ്റിന്റെ അംഗീകാരത്തിനായി കാത്തിരിക്കുന്നു.',
                  ),
                ),
              ),
            if (status == 'rejected')
              Panel(
                child: Text(
                  tr(
                    context,
                    'The host declined your request.',
                    'ഹോസ്റ്റ് അഭ്യർത്ഥന നിരസിച്ചു.',
                  ),
                ),
              ),
            if (status == null && !ended) ...[
              Text(
                tr(
                  context,
                  'Free to join. If plans change, withdraw before start so someone else can take the spot.',
                  'ചേരാൻ സൗജന്യമാണ്. മാറ്റം വന്നാൽ തുടങ്ങുന്നതിന് മുമ്പ് പിന്മാറുക.',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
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
                    onPressed: busy
                        ? null
                        : () => act('accept_waitlist_offer'),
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
            if (widget.waitlistEnabled &&
                host &&
                !ended &&
                plan['below_min'] == true) ...[
              const SizedBox(height: 8),
              Panel(
                child: Text(
                  '${tr(context, 'Below minimum participants', 'കുറഞ്ഞ അംഗങ്ങളുടെ എണ്ണം തികഞ്ഞിട്ടില്ല')} '
                  '(${plan['joined']}/${plan['min_participants'] ?? 2}).',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ),
            ],
            if (status == 'withdrawn')
              Text(
                tr(
                  context,
                  'You withdrew from this plan.',
                  'നിങ്ങൾ ഈ പ്ലാനിൽ നിന്ന് പിന്മാറി.',
                ),
              ),
            if (status == 'removed')
              Panel(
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
            if (widget.lifecycleV2 && host && !isCompleted && !isCancelled) ...[
              OutlinedButton.icon(
                onPressed: busy ? null : editPlan,
                icon: const Icon(Icons.edit_outlined),
                label: Text(
                  tr(context, 'Edit or reschedule', 'തിരുത്തുക / സമയം മാറ്റുക'),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : () => act('complete_plan'),
                icon: const Icon(Icons.check_circle_outline),
                label: Text(
                  tr(context, 'Mark plan completed', 'പൂർത്തിയായതായി അടയാളപ്പെടുത്തുക'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (isCancelled)
              Panel(
                child: Text(
                  tr(context, 'Plan cancelled', 'പ്ലാൻ റദ്ദാക്കി'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            if (isCompleted && !isCancelled)
              Panel(
                child: Text(
                  tr(context, 'Plan completed', 'പ്ലാൻ പൂർത്തിയായി'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            if (widget.lifecycleEnabled &&
                !ended &&
                (host || approved || status == 'requested'))
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () async {
                        final label = host
                            ? tr(
                                context,
                                'Cancel this plan',
                                'പ്ലാൻ റദ്ദാക്കുക',
                              )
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
                child: Text(
                  host
                      ? tr(context, 'Cancel plan', 'പ്ലാൻ റദ്ദാക്കുക')
                      : tr(context, 'Withdraw', 'പിന്മാറുക'),
                ),
              ),
            if (approved) ...[
              if (chatOpen)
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
              if (widget.waitlistEnabled && !ended && chatOpen)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => act('running_late'),
                  icon: const Icon(Icons.schedule_send_outlined),
                  label: Text(
                    tr(context, "I'm running late", 'ഞാൻ കുറച്ച് വൈകും'),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: share,
                icon: const Icon(Icons.sms_outlined),
                label: Text(
                  tr(context, 'Open SMS draft', 'എസ്എംഎസ് ഡ്രാഫ്റ്റ് തുറക്കുക'),
                ),
              ),
              if (widget.safetyV2)
                OutlinedButton.icon(
                  onPressed: () => showNeedHelpSheet(
                    context,
                    plan: plan,
                    contacts: [
                      if (widget.trustedContacts.isNotEmpty)
                        ...widget.trustedContacts
                      else if (widget.contact != null)
                        widget.contact!,
                    ],
                  ),
                  icon: const Icon(Icons.shield_outlined),
                  label: Text(tr(context, 'Need help?', 'സഹായം വേണോ?')),
                ),
              if (host)
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => guard(context, () async {
                          final res = await widget.repo.run(
                            'generate_checkin_code',
                            {'plan_id': plan['id']},
                          );
                          if (!context.mounted) return;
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
                        }),
                  icon: const Icon(Icons.qr_code_2_outlined),
                  label: Text(
                    tr(context, 'Show check-in code', 'ചെക്ക്-ഇൻ കോഡ് കാണിക്കുക'),
                  ),
                )
              else if (plan['checked_in'] == true)
                Panel(
                  child: Row(
                    children: [
                      const Icon(Icons.verified_outlined, color: green),
                      const SizedBox(width: 8),
                      Text(
                        tr(context, 'Attendance verified', 'ഹാജർ സ്ഥിരീകരിച്ചു'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          final ctrl = TextEditingController();
                          final code = await showDialog<String>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(
                                tr(ctx, 'Enter check-in code', 'ചെക്ക്-ഇൻ കോഡ് നൽകുക'),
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
                  icon: const Icon(Icons.verified_user_outlined),
                  label: Text(
                    tr(context, 'Check in with code', 'കോഡ് ഉപയോഗിച്ച് ചെക്ക്-ഇൻ'),
                  ),
                ),
              if (host)
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          final fresh = <String, dynamic>{
                            ...plan,
                            'starts_at': DateTime.now()
                                .add(const Duration(days: 1))
                                .toUtc()
                                .toIso8601String(),
                          }..remove('id');
                          final posted = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => CreatePlan(
                                repo: widget.repo,
                                template: (plan['category'] as String?) ?? 'chai',
                                existing: null,
                              ),
                            ),
                          );
                          fresh.clear();
                          if (posted == true && mounted) {
                            await reload();
                          }
                        },
                  icon: const Icon(Icons.copy_outlined),
                  label: Text(
                    tr(context, 'Repeat similar plan', 'സമാനമായ പ്ലാൻ വീണ്ടും ഉണ്ടാക്കുക'),
                  ),
                ),
              if (ended)
                OutlinedButton.icon(
                  icon: const Icon(Icons.reviews_outlined),
                  label: Text(
                    tr(context, 'Feedback & meet again', 'അഭിപ്രായവും വീണ്ടും കാണലും'),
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
              if (ended)
                OutlinedButton.icon(
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(tr(context, 'Who came?', 'ആരൊക്കെ വന്നു?')),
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
            ],
            if (host && !ended && !full && widget.available.isNotEmpty)
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        final user = await showDialog<String>(
                          context: context,
                          builder: (context) => SimpleDialog(
                            title: Text(
                              tr(
                                context,
                                'Invite someone who’s free',
                                'ഒഴിവുള്ള ഒരാളെ ക്ഷണിക്കുക',
                              ),
                            ),
                            children: [
                              for (final person in widget.available)
                                SimpleDialogOption(
                                  onPressed: () =>
                                      Navigator.pop(context, person['id']),
                                  child: Text(person['name'] as String),
                                ),
                            ],
                          ),
                        );
                        if (user != null && mounted) {
                          await act('invite', {'user_id': user});
                        }
                      },
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: Text(
                  tr(
                    context,
                    'Invite someone who’s free',
                    'ഒഴിവുള്ള ഒരാളെ ക്ഷണിക്കുക',
                  ),
                ),
              ),
            if (host)
              for (final member in members.where(
                (m) => m['status'] == 'requested' && !ended,
              ))
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${member['name']} · ${tr(context, 'Wants to join', 'ചേരാൻ ആഗ്രഹിക്കുന്നു')}',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => act('decide', {
                                    'user_id': member['user_id'],
                                    'approve': false,
                                  }),
                            child: Text(tr(context, 'Decline', 'നിരസിക്കുക')),
                          ),
                          FilledButton(
                            onPressed: busy || full
                                ? null
                                : () => act('decide', {
                                    'user_id': member['user_id'],
                                    'approve': true,
                                  }),
                            child: Text(tr(context, 'Approve', 'അംഗീകരിക്കുക')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            if (widget.lifecycleV2 && host && !ended)
              for (final member in members.where(
                (m) => m['status'] == 'approved',
              ))
                Panel(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${member['name']} · ${tr(context, 'Approved', 'അംഗീകരിച്ചു')}',
                        ),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => removeMember(member),
                        child: Text(tr(context, 'Remove', 'നീക്കം ചെയ്യുക')),
                      ),
                    ],
                  ),
                ),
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
  late final Timer timer;
  RealtimeChannel? channel;
  List<PokamData> messages = [];
  bool sending = false, closed = false, loading = false;
  String? error;
  PokamData get planId => {'plan_id': widget.plan['id']};
  @override
  void initState() {
    super.initState();
    refresh();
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
            callback: (_) => refresh(),
          )
          .subscribe();
    }
    timer = Timer.periodic(const Duration(seconds: 8), (_) => refresh());
  }

  @override
  void dispose() {
    timer.cancel();
    final repo = widget.repo;
    if (repo is SupabaseRepository && channel != null) {
      repo.client.removeChannel(channel!);
    }
    composer.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (loading) return;
    if (starts(widget.plan)
        .add(const Duration(hours: 24))
        .isBefore(DateTime.now())) {
      if (mounted) setState(() => closed = true);
      return;
    }
    loading = true;
    try {
      final result = await widget.repo.run('chat', planId);
      if (mounted) {
        setState(() {
          messages = rows(result['messages']);
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          messages = [];
          error = tr(
            context,
            'Chat is unavailable. Trying again…',
            'ചാറ്റ് ലഭ്യമല്ല. വീണ്ടും ശ്രമിക്കുന്നു…',
          );
        });
      }
    } finally {
      loading = false;
    }
  }

  Future<void> send() async {
    final text = composer.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    await guard(context, () async {
      await widget.repo.run('send', {...planId, 'text': text});
      if (!mounted) return;
      if (composer.text.trim() == text) composer.clear();
      await refresh();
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
            color: lime,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              closed
                  ? tr(context, 'Chat closed', 'ചാറ്റ് അടച്ചു')
                  : '${tr(context, 'Chat closes', 'ചാറ്റ് അടയ്ക്കുന്നത്')}: ${planTime(context, starts(widget.plan).add(const Duration(hours: 24)))}',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          if (error != null)
            Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (messages.isEmpty && error == null && !closed) ...[
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(
                            context,
                            'Break the ice with the group.',
                            'ഗ്രൂപ്പിൽ ആദ്യ സന്ദേശം അയയ്ക്കുക.',
                          ),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final greeting in [
                              tr(context, 'Hey everyone!', 'ഹലോ എല്ലാവർക്കും!'),
                              tr(context, 'On my way!', 'ഞാൻ വരുന്ന വഴിയിലാണ്'),
                              tr(
                                context,
                                'See you at the entrance',
                                'പ്രവേശന കവാടത്തിൽ കാണാം',
                              ),
                            ])
                              ActionChip(
                                label: Text(greeting),
                                onPressed: () => composer.text = greeting,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (!closed)
                  for (final message in messages)
                    Align(
                      alignment: message['user_id'] == widget.repo.userId
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    message['name'] as String,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: green,
                                    ),
                                  ),
                                  if (message['user_id'] !=
                                      widget.repo.userId) ...[
                                    const SizedBox(width: 6),
                                    InkWell(
                                      onTap: () => guard(context, () async {
                                        final reason = await showDialog<String>(
                                          context: context,
                                          builder: (_) =>
                                              const _SafetyDialog('user'),
                                        );
                                        if (reason == null || !context.mounted) {
                                          return;
                                        }
                                        await widget.repo.run('report_safety', {
                                          'message_id': message['id'],
                                          'category': reason.contains(':')
                                              ? reason.split(':').first
                                              : 'other',
                                          'reason': reason,
                                        });
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                tr(
                                                  context,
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
                                        size: 14,
                                        color: muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              Text(message['text'] as String),
                            ],
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
          if (!closed)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: composer,
                      enabled: error == null,
                      maxLength: 500,
                      onSubmitted: (_) => send(),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: tr(
                          context,
                          'Write a message',
                          'സന്ദേശം എഴുതുക',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: sending || error != null ? null : send,
                    tooltip: tr(context, 'Send message', 'സന്ദേശം അയയ്ക്കുക'),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
