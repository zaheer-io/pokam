import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/ui.dart';
import '../data/repository.dart';
import '../core/location_service.dart';
import 'location_picker.dart';

String? normalizePhone(String input) {
  final compact = input.trim().replaceAll(RegExp(r'[ ()-]'), '');
  final number = RegExp(r'^[6-9][0-9]{9}$').hasMatch(compact)
      ? '+91$compact'
      : compact;
  return RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(number) ? number : null;
}

class PhoneVerification extends StatefulWidget {
  const PhoneVerification({
    super.key,
    required this.repo,
    required this.done,
    this.link = false,
  });
  final PokamRepository repo;
  final Future<void> Function() done;
  final bool link;

  @override
  State<PhoneVerification> createState() => _PhoneVerificationState();
}

class _PhoneVerificationState extends State<PhoneVerification> {
  final field = TextEditingController();
  String? number;
  String? notice;
  bool busy = false;
  DateTime? sentAt;

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  Future<void> submit({bool resend = false}) async {
    if (busy) return;
    final address = number ?? normalizePhone(field.text);
    if (address == null ||
        (!resend &&
            number != null &&
            !RegExp(r'^[0-9]{6}$').hasMatch(field.text.trim()))) {
      setState(
        () => notice = number == null
            ? tr(
                context,
                'Enter a valid mobile number with your country code.',
                'രാജ്യ കോഡോടുകൂടിയ മൊബൈൽ നമ്പർ നൽകുക.',
              )
            : tr(context, 'Enter the six-digit code.', 'ആറക്ക കോഡ് നൽകുക.'),
      );
      return;
    }
    if (resend &&
        sentAt != null &&
        DateTime.now().difference(sentAt!) < const Duration(seconds: 60)) {
      setState(
        () => notice = tr(
          context,
          'Wait one minute before resending.',
          'വീണ്ടും അയയ്ക്കാൻ ഒരു മിനിറ്റ് കാത്തിരിക്കുക.',
        ),
      );
      return;
    }
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      if (number == null || resend) {
        await widget.repo.sendPhoneCode(address, link: widget.link);
        if (mounted) {
          setState(() {
            number = address;
            sentAt = DateTime.now();
            field.clear();
          });
        }
      } else {
        await widget.repo.verifyPhoneCode(
          address,
          field.text.trim(),
          link: widget.link,
        );
        if (mounted) await widget.done();
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(
          () => notice = switch (error.code) {
            'phone_provider_disabled' || 'sms_send_failed' => tr(
              context,
              'SMS sign-in is unavailable right now.',
              'എസ്എംഎസ് പ്രവേശനം ഇപ്പോൾ ലഭ്യമല്ല.',
            ),
            'over_sms_send_rate_limit' || 'over_request_rate_limit' => tr(
              context,
              'Too many attempts. Try again shortly.',
              'നിരവധി ശ്രമങ്ങൾ നടത്തി. പിന്നീട് വീണ്ടും ശ്രമിക്കുക.',
            ),
            'otp_expired' => tr(
              context,
              'This code is invalid or expired. Request a new code.',
              'കോഡ് അസാധുവാണ് അല്ലെങ്കിൽ കാലഹരണപ്പെട്ടു. പുതിയ കോഡ് ആവശ്യപ്പെടുക.',
            ),
            _ => tr(
              context,
              'Verification failed. Check your details and try again.',
              'സ്ഥിരീകരിക്കാനായില്ല. വിവരങ്ങൾ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
            ),
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => notice = tr(
            context,
            'Could not verify. Try again.',
            'സ്ഥിരീകരിക്കാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final verifying = number != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          verifying
              ? tr(context, 'Enter your code', 'കോഡ് നൽകുക')
              : widget.link
              ? tr(
                  context,
                  'Verify your mobile number',
                  'മൊബൈൽ നമ്പർ സ്ഥിരീകരിക്കുക',
                )
              : tr(
                  context,
                  'Continue with your phone',
                  'ഫോൺ നമ്പർ ഉപയോഗിച്ച് തുടരുക',
                ),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          verifying
              ? tr(
                  context,
                  'Code sent to $number',
                  '$number എന്ന നമ്പറിലേക്ക് കോഡ് അയച്ചു',
                )
              : tr(
                  context,
                  'Use the same number to return to your account.',
                  'അക്കൗണ്ടിലേക്ക് മടങ്ങാൻ അതേ നമ്പർ ഉപയോഗിക്കുക.',
                ),
        ),
        const SizedBox(height: 14),
        TextField(
          key: ValueKey(verifying),
          controller: field,
          enabled: !busy,
          keyboardType: verifying ? TextInputType.number : TextInputType.phone,
          autofillHints: verifying
              ? const [AutofillHints.oneTimeCode]
              : const [AutofillHints.telephoneNumber],
          maxLength: verifying ? 6 : null,
          onSubmitted: (_) => submit(),
          decoration: InputDecoration(
            prefixIcon: Icon(
              verifying ? Icons.password_rounded : Icons.phone_outlined,
            ),
            labelText: verifying
                ? tr(context, 'SMS code', 'എസ്എംഎസ് കോഡ്')
                : tr(context, 'Mobile number', 'മൊബൈൽ നമ്പർ'),
            hintText: verifying ? '000000' : '+91 98765 43210',
          ),
        ),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(notice!, style: const TextStyle(color: danger)),
            ),
          ),
        if (widget.repo.demo && verifying) const Text('Demo code: 123456'),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(
            busy
                ? tr(context, 'Please wait…', 'കാത്തിരിക്കുക…')
                : verifying
                ? tr(context, 'Verify code', 'കോഡ് സ്ഥിരീകരിക്കുക')
                : tr(context, 'Send code', 'കോഡ് അയയ്ക്കുക'),
          ),
        ),
        if (verifying)
          Wrap(
            children: [
              TextButton(
                onPressed: busy ? null : () => submit(resend: true),
                child: Text(tr(context, 'Resend', 'വീണ്ടും അയയ്ക്കുക')),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        field.text = number!;
                        number = null;
                        notice = null;
                      }),
                child: Text(tr(context, 'Change number', 'നമ്പർ മാറ്റുക')),
              ),
            ],
          ),
      ],
    );
  }
}

class Onboarding extends StatefulWidget {
  const Onboarding({
    super.key,
    required this.repo,
    required this.done,
    required this.toggleLanguage,
  });
  final PokamRepository repo;
  final Future<void> Function() done;
  final VoidCallback toggleLanguage;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  bool consent = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Brand(),
      actions: [
        TextButton(
          onPressed: widget.toggleLanguage,
          child: Text(tr(context, 'മലയാളം', 'English')),
        ),
      ],
    ),
    body: Content(
      width: 440,
      children: [
        if (!widget.repo.signedIn) ...[
          PhotoBanner(
            title: tr(
              context,
              'Small plans.\nReal company.',
              'ചെറിയ പ്ലാനുകൾ.\nനല്ല കൂട്ടുകാർ.',
            ),
            subtitle: tr(
              context,
              'Chai, turf, walks & spontaneous meetups around Kochi.',
              'ചായ, ടർഫ്, നടത്തം — നിങ്ങളുടെ അടുത്തുള്ള കൂട്ടായ്മകൾ.',
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              children: [
                _Highlight(
                  icon: Icons.bolt_outlined,
                  text: tr(
                    context,
                    'Join open plans nearby instantly until spots fill',
                    'ഇടമുണ്ടെങ്കിൽ സമീപത്തുള്ള പ്ലാനുകളിൽ നേരിട്ട് ചേരാം',
                  ),
                ),
                const SizedBox(height: 6),
                _Highlight(
                  icon: Icons.place_outlined,
                  text: tr(
                    context,
                    'Exact meeting spot unlocks once you join',
                    'ചേർന്നതിന് ശേഷമേ കൃത്യമായ സ്ഥലം കാണൂ',
                  ),
                ),
                const SizedBox(height: 6),
                _Highlight(
                  icon: Icons.groups_outlined,
                  text: tr(
                    context,
                    'Meet in public spots with people who share your vibe',
                    'പൊതുസ്ഥലങ്ങളിൽ സമാന താൽപ്പര്യമുള്ളവരെ കാണാം',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Panel(
            child: PhoneVerification(repo: widget.repo, done: widget.done),
          ),
        ] else if (!consent) ...[
          ScreenIntro(
            icon: Icons.shield_outlined,
            tone: mint,
            title: tr(context, 'Privacy and consent', 'സ്വകാര്യതയും സമ്മതവും'),
          ),
          const SizedBox(height: 12),
          Panel(
            child: Text(
              tr(
                context,
                'Pokam uses your number for sign-in. Other members cannot see it. You can choose an area for nearby plans using GPS, search, or a map pin. Meet in public, respect boundaries, and report harassment, discrimination or scams from plan details. You can delete your account from Settings.',
                'പ്രവേശനത്തിനായി നിങ്ങളുടെ നമ്പർ ഉപയോഗിക്കും. മറ്റ് അംഗങ്ങൾക്ക് അത് കാണാനാകില്ല. അടുത്തുള്ള പ്ലാനുകൾക്കായി ജിപിഎസ്, തിരയൽ അല്ലെങ്കിൽ മാപ്പ് ഉപയോഗിക്കാം. പൊതുസ്ഥലത്ത് കാണുക, മറ്റുള്ളവരെ മാനിക്കുക, പ്രശ്നങ്ങൾ റിപ്പോർട്ട് ചെയ്യുക. ക്രമീകരണങ്ങളിൽ അക്കൗണ്ട് ഇല്ലാതാക്കാം.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => setState(() => consent = true),
            child: Text(tr(context, 'Agree and continue', 'സമ്മതിച്ച് തുടരുക')),
          ),
          TextButton(
            onPressed: () => guard(context, () async {
              await widget.repo.signOut();
              await widget.done();
            }),
            child: Text(tr(context, 'Sign out', 'പുറത്തുകടക്കുക')),
          ),
        ] else
          ProfileEditor(repo: widget.repo, done: widget.done),
      ],
    ),
  );
}

class _Highlight extends StatelessWidget {
  const _Highlight({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: green, size: 18),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

class ProfileEditor extends StatefulWidget {
  const ProfileEditor({
    super.key,
    this.profile,
    required this.repo,
    required this.done,
  });
  final PokamData? profile;
  final PokamRepository repo;
  final Future<void> Function() done;
  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  late final name = TextEditingController(
    text: widget.profile?['name'] as String?,
  );
  late final city = TextEditingController(
    text: widget.profile?['city'] as String?,
  );
  late LocationResult? location = widget.profile == null
      ? null
      : LocationResult.fromPayload({
          'lat': widget.profile!['location_lat'],
          'lng': widget.profile!['location_lng'],
          'city': widget.profile!['city'],
          'locality': widget.profile!['locality'],
          'state': widget.profile!['state'],
          'country': widget.profile!['country'],
        });
  late String gender = widget.profile?['gender'] as String? ?? 'unspecified';
  late final interests = Set<String>.from(
    widget.profile?['interests'] as List? ?? [],
  );
  XFile? photo;
  Uint8List? preview;
  bool busy = false;
  int step = 0;

  bool get isOnboarding => widget.profile == null;

  @override
  void dispose() {
    name.dispose();
    city.dispose();
    super.dispose();
  }

  Future<void> pickPhoto() => guard(context, () async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 84,
    );
    if (file == null) return;
    if (await file.length() > 4 * 1024 * 1024) {
      throw StateError('Choose a photo under 4 MiB.');
    }
    final bytes = await file.readAsBytes();
    if (mounted) {
      setState(() {
        photo = file;
        preview = bytes;
      });
    }
  });

  Future<void> save() async {
    if (busy) return;
    setState(() => busy = true);
    await guard(context, () async {
      final data = {
        'name': name.text.trim(),
        'city': city.text.trim(),
        'gender': gender,
        'interests': interests.toList(),
      };
      validateProfile(data);
      if (photo case final file?) await widget.repo.uploadPhoto(file);
      await widget.repo.run('save_profile', data);
      if (location case final choice?) {
        await widget.repo.run('save_location', choice.toPayload());
      }
      if (mounted) await widget.done();
    });
    if (mounted) setState(() => busy = false);
  }

  void nextStep() {
    if (step == 0) {
      if (name.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, 'Enter your name.', 'പേര് നൽകുക.'))),
        );
        return;
      }
      setState(() => step = 1);
      return;
    }
    if (step == 1) {
      if (city.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'Pick your area or enter your city.',
                'പ്രദേശം അല്ലെങ്കിൽ നഗരം നൽകുക.',
              ),
            ),
          ),
        );
        return;
      }
      setState(() => step = 2);
      return;
    }
    save();
  }

  Widget _photoAndName() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (preview != null)
        Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CircleAvatar(
              radius: 42,
              backgroundImage: MemoryImage(preview!),
            ),
          ),
        ),
      OutlinedButton.icon(
        onPressed: busy ? null : pickPhoto,
        icon: const Icon(Icons.add_a_photo_outlined),
        label: Text(
          photo?.name ??
              tr(
                context,
                'Add a photo (optional)',
                'ചിത്രം ചേർക്കുക (നിർബന്ധമില്ല)',
              ),
        ),
      ),
      if (photo != null)
        TextButton(
          onPressed: busy
              ? null
              : () => setState(() {
                  photo = null;
                  preview = null;
                }),
          child: Text(
            tr(context, 'Remove selected photo', 'തിരഞ്ഞെടുത്ത ചിത്രം നീക്കുക'),
          ),
        ),
      const SizedBox(height: 12),
      TextField(
        controller: name,
        maxLength: 60,
        decoration: InputDecoration(
          labelText: tr(context, 'What should we call you?', 'നിങ്ങളുടെ പേര്'),
        ),
      ),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        initialValue: gender,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: tr(context, 'Gender (optional)', 'ലിംഗം (നിർബന്ധമില്ല)'),
        ),
        items: [
          DropdownMenuItem(
            value: 'unspecified',
            child: Text(
              tr(context, 'Prefer not to say', 'വെളിപ്പെടുത്താൻ താൽപ്പര്യമില്ല'),
            ),
          ),
          DropdownMenuItem(
            value: 'female',
            child: Text(tr(context, 'Woman', 'സ്ത്രീ')),
          ),
          DropdownMenuItem(
            value: 'male',
            child: Text(tr(context, 'Man', 'പുരുഷൻ')),
          ),
          DropdownMenuItem(
            value: 'other',
            child: Text(tr(context, 'Other', 'മറ്റുള്ളവ')),
          ),
        ],
        onChanged: (value) => setState(() => gender = value!),
      ),
    ],
  );

  Widget _areaSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        icon: const Icon(Icons.add_location_alt_outlined),
        onPressed: busy
            ? null
            : () async {
                final picked = await Navigator.push<LocationResult>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LocationPickerScreen(initial: location),
                  ),
                );
                if (mounted && picked != null) {
                  setState(() {
                    location = picked;
                    city.text = picked.city.isNotEmpty
                        ? picked.city
                        : picked.displayName;
                  });
                }
              },
        label: Text(
          location?.displayName ??
              tr(context, 'Search or pick on map', 'മാപ്പിൽ തിരയുക'),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: city,
        maxLength: 80,
        decoration: InputDecoration(
          labelText: tr(context, 'City or area', 'നഗരം അല്ലെങ്കിൽ പ്രദേശം'),
        ),
      ),
    ],
  );

  Widget _interestsSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        tr(
          context,
          'Pick 3 vibes you enjoy (${interests.length}/3)',
          '3 താൽപ്പര്യങ്ങൾ തിരഞ്ഞെടുക്കുക (${interests.length}/3)',
        ),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final key in categories.keys)
            FilterChip(
              avatar: Icon(categories[key]!.$3, size: 16),
              label: Text(categoryName(context, key)),
              selected: interests.contains(key),
              onSelected: !interests.contains(key) && interests.length == 3
                  ? null
                  : (selected) => setState(() {
                      if (selected) {
                        interests.add(key);
                      } else {
                        interests.remove(key);
                      }
                    }),
            ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (!isOnboarding) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _photoAndName(),
          const SizedBox(height: 12),
          _areaSection(),
          const SizedBox(height: 12),
          _interestsSection(),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(tr(context, 'Save profile', 'പ്രൊഫൈൽ സൂക്ഷിക്കുക')),
          ),
        ],
      );
    }

    final titles = [
      tr(context, 'About you', 'നിങ്ങളെക്കുറിച്ച്'),
      tr(context, 'Your area', 'നിങ്ങളുടെ പ്രദേശം'),
      tr(context, 'Pick your vibes', 'താൽപ്പര്യങ്ങൾ'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: (step + 1) / 3,
          minHeight: 4,
          backgroundColor: line,
          color: green,
        ),
        const SizedBox(height: 12),
        Text(
          '${tr(context, 'Step', 'ഘട്ടം')} ${step + 1}/3 · ${titles[step]}',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 14),
        if (step == 0) _photoAndName(),
        if (step == 1) _areaSection(),
        if (step == 2) _interestsSection(),
        const SizedBox(height: 20),
        Row(
          children: [
            if (step > 0) ...[
              OutlinedButton(
                onPressed: busy ? null : () => setState(() => step--),
                child: Text(tr(context, 'Back', 'മടങ്ങുക')),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: FilledButton(
                onPressed: busy ? null : nextStep,
                child: Text(
                  step < 2
                      ? tr(context, 'Continue', 'തുടരുക')
                      : tr(context, 'Start exploring', 'തുടങ്ങാം'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
