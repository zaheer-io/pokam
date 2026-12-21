import 'package:material_ui/material_ui.dart';

import '../core/location_service.dart';
import '../core/ui.dart';
import '../data/repository.dart';
import 'discover.dart';
import 'location_picker.dart';

class QuickPlan extends StatefulWidget {
  const QuickPlan({super.key, required this.repo, this.discoveryArea});
  final PokamRepository repo;
  final LocationResult? discoveryArea;
  @override
  State<QuickPlan> createState() => _QuickPlanState();
}

class _QuickPlanState extends State<QuickPlan> {
  final venue = TextEditingController();
  LocationResult? area;
  String category = 'chai', cost = 'free';
  int minutes = 30;
  bool busy = false;

  @override
  void dispose() {
    venue.dispose();
    super.dispose();
  }

  Future<void> pickArea() async {
    final result = await Navigator.push<LocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initial: area ?? widget.discoveryArea,
          meetupSpots: true,
          titleEn: 'Meetup area',
          titleMl: 'കൂടുന്ന പ്രദേശം',
        ),
      ),
    );
    if (mounted && result != null) setState(() => area = result);
  }

  Future<void> publish() async {
    final location = area;
    final meetingPoint = venue.text.trim();
    if (busy || location == null || meetingPoint.isEmpty) return;
    setState(() => busy = true);
    await guard(context, () async {
      final locality = location.locality.isNotEmpty
          ? location.locality
          : location.city;
      await widget.repo.run('create', {
        'title': categoryName(context, category),
        'category': category,
        'area_name': (locality.isEmpty ? location.displayName : locality)
            .characters
            .take(80)
            .toString(),
        'exact_place': meetingPoint,
        'starts_at': DateTime.now()
            .add(Duration(minutes: minutes))
            .toUtc()
            .toIso8601String(),
        'duration_minutes': 60,
        'max_spots': 4,
        'min_participants': 2,
        'join_mode': 'open',
        'plan_type': 'open',
        'visibility': 'public',
        'estimated_cost': cost,
        'lat': coarseCoordinate(location.lat),
        'lng': coarseCoordinate(location.lng),
      });
      if (mounted) Navigator.pop(context, true);
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SecondaryAppBar(
      title: tr(context, 'Quick plan', 'പെട്ടെന്നൊരു പ്ലാൻ'),
    ),
    body: Content(
      children: [
        ScreenIntro(
          icon: Icons.bolt_rounded,
          title: tr(
            context,
            'Make a quick plan',
            'പെട്ടെന്നൊരു പ്ലാൻ ഉണ്ടാക്കുക',
          ),
          subtitle: tr(
            context,
            'Open to 4 people, including you.',
            'നിങ്ങളുൾപ്പെടെ 4 പേർക്ക് ചേരാം.',
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final key in ['chai', 'turf', 'study', 'indoor', 'beach'])
              ChoiceChip(
                label: Text(categoryName(context, key)),
                selected: category == key,
                onSelected: busy ? null : (_) => setState(() => category = key),
              ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: busy ? null : pickArea,
          icon: const Icon(Icons.place_outlined),
          label: Text(
            area?.displayName ??
                tr(
                  context,
                  'Choose a public area',
                  'പൊതു പ്രദേശം തിരഞ്ഞെടുക്കുക',
                ),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: venue,
          maxLength: 150,
          enabled: !busy,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: tr(
              context,
              'Exact meeting spot',
              'കൃത്യമായ കൂടുന്ന സ്ഥലം',
            ),
            helperText: tr(
              context,
              'Visible only after joining.',
              'ചേർന്നതിന് ശേഷം മാത്രം കാണാം.',
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final value in [15, 30, 60])
              ChoiceChip(
                selected: value == minutes,
                label: Text(tr(context, 'In $value min', '$value മിനിറ്റിൽ')),
                onSelected: busy
                    ? null
                    : (_) => setState(() => minutes = value),
              ),
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: cost,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: tr(
              context,
              'Estimated expense per person',
              'ഒരാൾക്കുള്ള ഏകദേശ ചെലവ്',
            ),
          ),
          items: [
            for (final value in ['free', 'under_100', '100_300', '300_plus'])
              DropdownMenuItem(
                value: value,
                child: Text(costLabel(context, value)),
              ),
          ],
          onChanged: busy
              ? null
              : (value) {
                  if (value != null) setState(() => cost = value);
                },
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: busy || area == null || venue.text.trim().isEmpty
              ? null
              : publish,
          child: Text(tr(context, 'Publish plan', 'പ്ലാൻ പ്രസിദ്ധീകരിക്കുക')),
        ),
      ],
    ),
  );
}
