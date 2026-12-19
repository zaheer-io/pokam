import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/ui.dart';
import '../data/repository.dart';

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
  final email = TextEditingController();
  final password = TextEditingController();
  final form = GlobalKey<FormState>();
  _EmailAction action = _EmailAction.signIn;
  bool consent = false;
  bool busy = false;
  bool obscure = true;
  String? notice;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    final address = email.text.trim();
    final secret = password.text;
    final currentAction = action;
    final confirmation = tr(
      context,
      'Check your inbox to confirm your email, then return to sign in.',
      'ഇമെയിൽ സ്ഥിരീകരിക്കാൻ ഇൻബോക്സ് പരിശോധിക്കുക. ശേഷം മടങ്ങിവന്ന് പ്രവേശിക്കുക.',
    );
    final resetSent = tr(
      context,
      'If an account exists for this email, a reset link will arrive shortly.',
      'ഈ ഇമെയിലിൽ അക്കൗണ്ടുണ്ടെങ്കിൽ പാസ്‌വേഡ് മാറ്റാനുള്ള ലിങ്ക് ഉടൻ ലഭിക്കും.',
    );
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      switch (currentAction) {
        case _EmailAction.signIn:
          await widget.repo.signIn(address, secret);
          await widget.done();
        case _EmailAction.signUp:
          final signedIn = await widget.repo.signUp(address, secret);
          if (signedIn) {
            await widget.done();
          } else if (mounted) {
            setState(() {
              action = _EmailAction.signIn;
              notice = confirmation;
              password.clear();
            });
          }
        case _EmailAction.reset:
          await widget.repo.requestPasswordReset(address);
          if (mounted) {
            setState(() {
              action = _EmailAction.signIn;
              notice = resetSent;
            });
          }
      }
    } on AuthException catch (failure) {
      if (mounted) setState(() => notice = _authMessage(context, failure));
    } on StateError catch (failure) {
      if (mounted) setState(() => notice = failure.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => notice = tr(
            context,
            'Couldn’t reach Pokam. Try again.',
            'പോകാമുമായി ബന്ധപ്പെടാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void switchTo(_EmailAction next) {
    setState(() {
      action = next;
      notice = null;
      obscure = true;
      password.clear();
    });
  }

  String title(BuildContext context) => switch (action) {
    _EmailAction.signIn => tr(
      context,
      'Sign in to Pokam',
      'പോകാമിൽ പ്രവേശിക്കുക',
    ),
    _EmailAction.signUp => tr(
      context,
      'Create your account',
      'അക്കൗണ്ട് ഉണ്ടാക്കുക',
    ),
    _EmailAction.reset => tr(
      context,
      'Reset your password',
      'പാസ്‌വേഡ് മാറ്റുക',
    ),
  };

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
        if (!widget.repo.signedIn)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: green,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                const Icon(Icons.near_me_rounded, color: lime, size: 38),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    tr(
                      context,
                      'Small plans in Kakkanad',
                      'കാക്കനാട്ടിലെ ചെറിയ പ്ലാനുകൾ',
                    ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        if (!widget.repo.signedIn) ...[
          Text(
            title(context),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          Form(
            key: form,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: email,
                    enabled: !busy,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: action == _EmailAction.reset
                        ? TextInputAction.done
                        : TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: tr(context, 'Email address', 'ഇമെയിൽ വിലാസം'),
                    ),
                    validator: (value) =>
                        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                            .hasMatch(value?.trim() ?? '')
                        ? null
                        : tr(
                            context,
                            'Enter a valid email address.',
                            'ശരിയായ ഇമെയിൽ വിലാസം നൽകുക.',
                          ),
                    onFieldSubmitted: action == _EmailAction.reset
                        ? (_) => submit()
                        : null,
                  ),
                  if (action != _EmailAction.reset) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: password,
                      enabled: !busy,
                      obscureText: obscure,
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: [
                        action == _EmailAction.signUp
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      decoration: InputDecoration(
                        labelText: tr(context, 'Password', 'പാസ്‌വേഡ്'),
                        suffixIcon: IconButton(
                          tooltip: obscure
                              ? tr(
                                  context,
                                  'Show password',
                                  'പാസ്‌വേഡ് കാണിക്കുക',
                                )
                              : tr(
                                  context,
                                  'Hide password',
                                  'പാസ്‌വേഡ് മറയ്ക്കുക',
                                ),
                          icon: Icon(
                            obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(() => obscure = !obscure),
                        ),
                      ),
                      validator: (value) => _validatePassword(
                        context,
                        value,
                        newPassword: action == _EmailAction.signUp,
                      ),
                      onFieldSubmitted: (_) => submit(),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(notice!, style: const TextStyle(color: muted)),
              ),
            ),
          if (widget.repo.demo && action == _EmailAction.signIn)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Demo · demo@example.com / PokamDemo123!'),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : submit,
            child: Text(switch (action) {
              _EmailAction.signIn => tr(context, 'Sign in', 'പ്രവേശിക്കുക'),
              _EmailAction.signUp => tr(
                context,
                'Create account',
                'അക്കൗണ്ട് ഉണ്ടാക്കുക',
              ),
              _EmailAction.reset => tr(
                context,
                'Send reset link',
                'ലിങ്ക് അയയ്ക്കുക',
              ),
            }),
          ),
          if (action == _EmailAction.signIn) ...[
            OutlinedButton(
              onPressed: busy ? null : () => switchTo(_EmailAction.signUp),
              child: Text(
                tr(context, 'Create an account', 'പുതിയ അക്കൗണ്ട് ഉണ്ടാക്കുക'),
              ),
            ),
            if (!widget.repo.demo)
              TextButton(
                onPressed: busy ? null : () => switchTo(_EmailAction.reset),
                child: Text(
                  tr(context, 'Forgot password?', 'പാസ്‌വേഡ് മറന്നോ?'),
                ),
              ),
          ] else
            TextButton(
              onPressed: busy ? null : () => switchTo(_EmailAction.signIn),
              child: Text(
                tr(context, 'Back to sign in', 'പ്രവേശനത്തിലേക്ക് മടങ്ങുക'),
              ),
            ),
        ] else if (!consent) ...[
          Text(
            tr(context, 'Privacy and consent', 'സ്വകാര്യതയും സമ്മതവും'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          const Text(
            'Pokam uses your email to sign you in. Your name, profile and interests help you find and join plans. Only approved members and the host can see the exact meeting place. You can delete your account from Profile.',
          ),
          const SizedBox(height: 12),
          const Text(
            'പ്രവേശനത്തിനായി പോകാം നിങ്ങളുടെ ഇമെയിൽ ഉപയോഗിക്കുന്നു. പ്ലാനുകൾ കണ്ടെത്താനും ചേരാനും നിങ്ങളുടെ പ്രൊഫൈലും താൽപ്പര്യങ്ങളും ഉപയോഗിക്കുന്നു. അംഗീകൃത അംഗങ്ങൾക്കും ഹോസ്റ്റിനും മാത്രമേ കൃത്യമായ സ്ഥലം കാണാനാകൂ. പ്രൊഫൈലിൽ നിന്ന് അക്കൗണ്ട് ഇല്ലാതാക്കാം.',
          ),
          Text(
            tr(
              context,
              'Meet in public. Respect boundaries. Harassment, unwanted romantic attention, scams, discrimination and sharing private addresses are prohibited. Report concerns from plan details. Eligibility is self-declared.',
              'പൊതുസ്ഥലങ്ങളിൽ കൂടിക്കാഴ്ച നടത്തുക. വ്യക്തിപരമായ പരിധികളെ മാനിക്കുക. ഉപദ്രവം, അനാവശ്യ പ്രണയാഭ്യർത്ഥന, തട്ടിപ്പ്, വിവേചനം, സ്വകാര്യ വിലാസങ്ങൾ പങ്കിടൽ എന്നിവ അനുവദനീയമല്ല. പ്രശ്നങ്ങൾ പ്ലാനിൽ റിപ്പോർട്ട് ചെയ്യാം. യോഗ്യത സ്വയം അറിയിക്കുന്നതാണ്.',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => setState(() => consent = true),
            child: Text(
              tr(
                context,
                'I agree and want to continue',
                'സമ്മതിക്കുന്നു, തുടരുക',
              ),
            ),
          ),
          TextButton(
            onPressed: () => guard(context, () async {
              await widget.repo.signOut();
              await widget.done();
              if (mounted) {
                setState(() {
                  consent = false;
                  action = _EmailAction.signIn;
                  password.clear();
                });
              }
            }),
            child: Text(tr(context, 'Sign out', 'പുറത്തുകടക്കുക')),
          ),
        ] else
          ProfileEditor(repo: widget.repo, done: widget.done),
      ],
    ),
  );
}

enum _EmailAction { signIn, signUp, reset }

String? _validatePassword(
  BuildContext context,
  String? password, {
  required bool newPassword,
}) {
  if (password == null || password.isEmpty) {
    return tr(context, 'Enter your password.', 'പാസ്‌വേഡ് നൽകുക.');
  }
  if (newPassword && password.length < 8) {
    return tr(
      context,
      'Use at least 8 characters.',
      'കുറഞ്ഞത് 8 അക്ഷരങ്ങൾ ഉപയോഗിക്കുക.',
    );
  }
  return null;
}

String _authMessage(
  BuildContext context,
  AuthException failure,
) => switch (failure.code) {
  'email_not_confirmed' => tr(
    context,
    'Confirm your email before signing in.',
    'പ്രവേശിക്കുന്നതിന് മുമ്പ് ഇമെയിൽ സ്ഥിരീകരിക്കുക.',
  ),
  'invalid_credentials' => tr(
    context,
    'Check your email and password.',
    'ഇമെയിലും പാസ്‌വേഡും പരിശോധിക്കുക.',
  ),
  'over_email_send_rate_limit' || 'over_request_rate_limit' => tr(
    context,
    'Wait a moment and try again.',
    'അൽപ്പസമയം കാത്തിരുന്ന് വീണ്ടും ശ്രമിക്കുക.',
  ),
  'email_address_not_authorized' || 'unexpected_failure' => tr(
    context,
    'Pokam couldn’t send the email. Please try again later.',
    'ഇമെയിൽ അയയ്ക്കാനായില്ല. പിന്നീട് വീണ്ടും ശ്രമിക്കുക.',
  ),
  _ => tr(
    context,
    'Unable to complete this request. Check your details or try again later.',
    'അഭ്യർത്ഥന പൂർത്തിയാക്കാനായില്ല. വിവരങ്ങൾ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  ),
};

class PasswordRecovery extends StatefulWidget {
  const PasswordRecovery({super.key, required this.repo, required this.done});
  final PokamRepository repo;
  final Future<void> Function() done;
  @override
  State<PasswordRecovery> createState() => _PasswordRecoveryState();
}

class _PasswordRecoveryState extends State<PasswordRecovery> {
  final password = TextEditingController();
  final form = GlobalKey<FormState>();
  bool busy = false;
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() => busy = true);
    await guard(context, () async {
      await widget.repo.changePassword(password.text);
      await widget.done();
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Brand()),
    body: Content(
      width: 440,
      children: [
        Text(
          tr(context, 'Set your new password', 'പുതിയ പാസ്‌വേഡ് നൽകുക'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Form(
          key: form,
          child: TextFormField(
            controller: password,
            enabled: !busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: tr(context, 'New password', 'പുതിയ പാസ്‌വേഡ്'),
            ),
            validator: (value) =>
                _validatePassword(context, value, newPassword: true),
            onFieldSubmitted: (_) => submit(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(tr(context, 'Save password', 'പാസ്‌വേഡ് സൂക്ഷിക്കുക')),
        ),
        TextButton(
          onPressed: busy
              ? null
              : () => guard(context, () async {
                  await widget.repo.signOut();
                  await widget.done();
                }),
          child: Text(tr(context, 'Cancel', 'റദ്ദാക്കുക')),
        ),
      ],
    ),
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
    text: widget.profile?['city'] as String? ?? 'Kakkanad, Kochi',
  );
  DateTime? birthday;
  late int? year = widget.profile?['birth_year'] as int?;
  late String gender = widget.profile?['gender'] as String? ?? 'unspecified';
  late bool adult = widget.profile != null;
  late final interests = Set<String>.from(
    widget.profile?['interests'] as List? ?? [],
  );
  XFile? photo;
  Uint8List? preview;
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    city.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() => busy = true);
    await guard(context, () async {
      final data = {
        'name': name.text.trim(),
        'city': city.text.trim(),
        'gender': gender,
        'birth_year': year,
        if (year == indiaToday().year - 18 && birthday != null)
          'eligibility_date': birthday!.toIso8601String().substring(0, 10),
        'adult': adult,
        'interests': interests.toList(),
      };
      validateProfile(data);
      if (photo case final file?) await widget.repo.uploadPhoto(file);
      await widget.repo.run('save_profile', data);
      await widget.done();
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        tr(context, 'Your profile', 'നിങ്ങളുടെ പ്രൊഫൈൽ'),
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 12),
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
        onPressed: busy
            ? null
            : () => guard(context, () async {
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
              }),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: Text(
          photo?.name ??
              tr(
                context,
                'Choose a profile photo',
                'പ്രൊഫൈൽ ചിത്രം തിരഞ്ഞെടുക്കുക',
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
        decoration: InputDecoration(labelText: tr(context, 'Name', 'പേര്')),
      ),
      TextField(
        controller: city,
        maxLength: 80,
        decoration: InputDecoration(labelText: tr(context, 'City', 'നഗരം')),
      ),
      DropdownButtonFormField<int>(
        initialValue: year,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: tr(context, 'Birth year', 'ജനന വർഷം'),
        ),
        items: [
          for (var y = DateTime.now().year; y >= 1900; y--)
            DropdownMenuItem(value: y, child: Text('$y')),
        ],
        onChanged: (value) => setState(() {
          year = value;
          birthday = null;
        }),
      ),
      if (year == indiaToday().year - 18)
        OutlinedButton.icon(
          icon: const Icon(Icons.event),
          label: Text(
            birthday == null
                ? tr(
                    context,
                    'Check birthday (used only for eligibility)',
                    'പ്രായം പരിശോധിക്കാൻ ജനനത്തീയതി നൽകുക',
                  )
                : MaterialLocalizations.of(context).formatMediumDate(birthday!),
          ),
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: birthday ?? DateTime(year!, 1, 1),
              firstDate: DateTime(year!, 1, 1),
              lastDate: DateTime(year!, 12, 31),
            );
            if (mounted && picked != null) setState(() => birthday = picked);
          },
        ),
      if (widget.profile == null)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: adult,
          title: Text(
            tr(
              context,
              'I am 18 or older',
              'എനിക്ക് 18 വയസോ അതിൽ കൂടുതലോ ഉണ്ട്',
            ),
          ),
          onChanged: (value) => setState(() => adult = value ?? false),
        ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: gender,
        isExpanded: true,
        decoration: InputDecoration(labelText: tr(context, 'Gender', 'ലിംഗം')),
        items: [
          DropdownMenuItem(
            value: 'unspecified',
            child: Text(
              tr(
                context,
                'Prefer not to say',
                'വെളിപ്പെടുത്താൻ താൽപ്പര്യമില്ല',
              ),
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
      const SizedBox(height: 16),
      Text(
        tr(
          context,
          'Pick 3 interests (${interests.length}/3)',
          '3 താൽപ്പര്യങ്ങൾ തിരഞ്ഞെടുക്കുക (${interests.length}/3)',
        ),
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        children: [
          for (final key in categories.keys)
            FilterChip(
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
      const SizedBox(height: 14),
      FilledButton(
        onPressed: busy ? null : save,
        child: Text(tr(context, 'Save profile', 'പ്രൊഫൈൽ സൂക്ഷിക്കുക')),
      ),
    ],
  );
}
