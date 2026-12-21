import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/area_map.dart';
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
    this.onVerifyingChanged,
  });
  final PokamRepository repo;
  final Future<void> Function() done;
  final bool link;
  final ValueChanged<bool>? onVerifyingChanged;

  @override
  State<PhoneVerification> createState() => _PhoneVerificationState();
}

class _OtpBoxes extends StatefulWidget {
  const _OtpBoxes({
    required this.controller,
    required this.enabled,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onSubmitted;

  @override
  State<_OtpBoxes> createState() => _OtpBoxesState();
}

class _OtpBoxesState extends State<_OtpBoxes> {
  final focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
    focusNode.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.enabled) focusNode.requestFocus();
    });
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _OtpBoxes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    focusNode
      ..removeListener(_refresh)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.controller.text;
    return GestureDetector(
      onTap: () {
        if (widget.enabled) focusNode.requestFocus();
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Real invisible TextField for keyboard input, paste, autofill & tests.
          Opacity(
            opacity: 0.0,
            child: SizedBox(
              height: 58,
              child: TextField(
                key: const ValueKey('otp-input'),
                controller: widget.controller,
                focusNode: focusNode,
                enabled: widget.enabled,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: 6,
                enableSuggestions: false,
                autocorrect: false,
                onChanged: (value) {
                  final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
                  if (digits != value) {
                    widget.controller.value = TextEditingValue(
                      text: digits,
                      selection: TextSelection.collapsed(offset: digits.length),
                    );
                  }
                },
                onSubmitted: (_) => widget.onSubmitted(),
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 6; i++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i < 5 ? 7 : 0),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        height: 56,
                        decoration: BoxDecoration(
                          color: i < code.length ? mint : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color:
                                (focusNode.hasFocus && i == code.length) ||
                                    i < code.length
                                ? green
                                : line,
                            width:
                                (focusNode.hasFocus && i == code.length) ||
                                    i < code.length
                                ? 1.8
                                : 1.1,
                          ),
                          boxShadow: focusNode.hasFocus && i == code.length
                              ? [
                                  BoxShadow(
                                    color: green.withValues(alpha: 0.14),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: AnimatedScale(
                          scale: i < code.length ? 1.0 : 0.4,
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutBack,
                          child: Text(
                            i < code.length ? code[i] : '',
                            style: const TextStyle(
                              fontFamily: displayFont,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneVerificationState extends State<PhoneVerification> {
  final field = TextEditingController();
  String? number;
  String? notice;
  bool busy = false;
  bool verified = false;
  DateTime? sentAt;

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  Future<void> submit({bool resend = false}) async {
    if (busy || verified) return;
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
          widget.onVerifyingChanged?.call(true);
        }
      } else {
        await widget.repo.verifyPhoneCode(
          address,
          field.text.trim(),
          link: widget.link,
        );
        if (mounted) {
          setState(() => verified = true);
          await Future<void>.delayed(const Duration(milliseconds: 520));
          if (mounted) await widget.done();
        }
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
      if (mounted && !verified) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final verifying = number != null;
    final stateKey = verified
        ? 'verified'
        : verifying
        ? 'otp'
        : 'phone';
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 360),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey(stateKey),
        child: verified
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.4, end: 1.0),
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.elasticOut,
                      builder: (_, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(
                          color: green,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          color: lime,
                          size: 36,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      tr(context, 'You’re in!', 'സ്ഥിരീകരിച്ചു!'),
                      style: const TextStyle(
                        fontFamily: displayFont,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              )
            : Column(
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
                        : tr(context, 'Let’s get going', 'തുടങ്ങാം'),
                    style: const TextStyle(
                      fontFamily: displayFont,
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    verifying
                        ? tr(
                            context,
                            'Code sent to $number',
                            '$number എന്ന നമ്പറിലേക്ക് കോഡ് അയച്ചു',
                          )
                        : tr(
                            context,
                            'Enter your number to get a verification code.',
                            'സ്ഥിരീകരണ കോഡിനായി നിങ്ങളുടെ നമ്പർ നൽകുക.',
                          ),
                    style: const TextStyle(fontSize: 13.5, color: muted),
                  ),
                  const SizedBox(height: 14),
                  if (!verifying)
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: ink, width: 1.25),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.phone_outlined,
                            color: green,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            '+91',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                          Container(
                            height: 22,
                            width: 1,
                            color: line,
                            margin: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          Expanded(
                            child: TextField(
                              key: const ValueKey('phone-input'),
                              controller: field,
                              enabled: !busy,
                              keyboardType: TextInputType.phone,
                              autofillHints: const [
                                AutofillHints.telephoneNumber,
                              ],
                              onSubmitted: (_) => submit(),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                hintText: tr(
                                  context,
                                  'Mobile number',
                                  'മൊബൈൽ നമ്പർ',
                                ),
                                hintStyle: const TextStyle(color: muted),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _OtpBoxes(
                      controller: field,
                      enabled: !busy,
                      onSubmitted: submit,
                    ),
                  if (notice != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          notice!,
                          style: const TextStyle(color: danger, fontSize: 12.5),
                        ),
                      ),
                    ),
                  if (widget.repo.demo && verifying)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Demo code: 123456',
                        style: TextStyle(
                          fontSize: 12,
                          color: muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: green,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: busy ? null : submit,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            busy
                                ? tr(context, 'Please wait…', 'കാത്തിരിക്കുക…')
                                : verifying
                                ? tr(
                                    context,
                                    'Verify code',
                                    'കോഡ് സ്ഥിരീകരിക്കുക',
                                  )
                                : tr(context, 'Send code', 'കോഡ് അയയ്ക്കുക'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (!busy) ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward_rounded, size: 19),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (verifying)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          TextButton(
                            onPressed: busy ? null : () => submit(resend: true),
                            child: Text(
                              tr(context, 'Resend', 'വീണ്ടും അയയ്ക്കുക'),
                            ),
                          ),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () {
                                    setState(() {
                                      field.text = number!.replaceFirst(
                                        '+91',
                                        '',
                                      );
                                      number = null;
                                      notice = null;
                                    });
                                    widget.onVerifyingChanged?.call(false);
                                  },
                            child: Text(
                              tr(context, 'Change number', 'നമ്പർ മാറ്റുക'),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (!widget.link) ...[
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.lock_outline_rounded,
                          size: 14,
                          color: muted,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          tr(
                            context,
                            'Your number stays private.',
                            'നിങ്ങളുടെ നമ്പർ സ്വകാര്യമായിരിക്കും.',
                          ),
                          style: const TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr(
                        context,
                        'By continuing, you agree to our Terms & Privacy Policy.',
                        'തുടരുന്നതിലൂടെ നിബന്ധനകളും സ്വകാര്യതാ നയവും അംഗീകരിക്കുന്നു.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11.5, color: muted),
                    ),
                  ],
                  if (!verifying && !widget.link)
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        for (final (url, label) in [
                          (
                            const String.fromEnvironment('POKAM_PRIVACY_URL'),
                            tr(context, 'Privacy policy', 'സ്വകാര്യതാ നയം'),
                          ),
                          (
                            const String.fromEnvironment('POKAM_TERMS_URL'),
                            tr(context, 'Terms of use', 'ഉപയോഗ നിബന്ധനകൾ'),
                          ),
                        ])
                          if (Uri.tryParse(url) case final Uri uri
                              when uri.scheme == 'https' && uri.hasAuthority)
                            TextButton(
                              onPressed: () {
                                final error = tr(
                                  context,
                                  'Could not open the link.',
                                  'ലിങ്ക് തുറക്കാനായില്ല.',
                                );
                                guard(context, () async {
                                  if (!await launchUrl(
                                    uri,
                                    mode: LaunchMode.externalApplication,
                                  )) {
                                    throw StateError(error);
                                  }
                                });
                              },
                              child: Text(label),
                            ),
                      ],
                    ),
                ],
              ),
      ),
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
  bool verifyingOtp = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: true,
    appBar: AppBar(title: const Brand()),
    body: Content(
      width: 440,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: !widget.repo.signedIn
              ? Column(
                  key: const ValueKey('login'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedSize(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: verifyingOtp
                          ? const SizedBox.shrink()
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  tr(
                                    context,
                                    'Small plans.\nReal company.',
                                    'ചെറിയ പ്ലാനുകൾ.\nനല്ല കൂട്ടുകാർ.',
                                  ),
                                  style: const TextStyle(
                                    fontFamily: displayFont,
                                    fontSize: 38,
                                    fontWeight: FontWeight.w800,
                                    height: 1.04,
                                    letterSpacing: -0.9,
                                    color: ink,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  tr(
                                    context,
                                    'Chai, turf, walks & spontaneous meetups near you.',
                                    'ചായ, ടർഫ്, നടത്തം — നിങ്ങളുടെ അടുത്തുള്ള കൂട്ടായ്മകൾ.',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    height: 1.32,
                                    color: muted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(22),
                                  child: Stack(
                                    children: [
                                      AspectRatio(
                                        aspectRatio: 16 / 10,
                                        child: Image.asset(
                                          'assets/pokam/meetup_hero.png',
                                          fit: BoxFit.cover,
                                          excludeFromSemantics: true,
                                        ),
                                      ),
                                      Positioned(
                                        left: 12,
                                        bottom: 12,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: lime,
                                            borderRadius: BorderRadius.circular(
                                              99,
                                            ),
                                          ),
                                          child: Text(
                                            tr(
                                              context,
                                              'Made for real life.',
                                              'യഥാർത്ഥ സൗഹൃദങ്ങൾക്ക്.',
                                            ),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: ink,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    _MiniTrust(
                                      icon: Icons.location_on_outlined,
                                      label: tr(
                                        context,
                                        'Join nearby',
                                        'സമീപത്തുള്ളവ',
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 18,
                                      color: line,
                                    ),
                                    _MiniTrust(
                                      icon: Icons.groups_outlined,
                                      label: tr(
                                        context,
                                        'Meet in public',
                                        'പൊതുസ്ഥലത്ത്',
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 18,
                                      color: line,
                                    ),
                                    _MiniTrust(
                                      icon: Icons.lock_outline_rounded,
                                      label: tr(
                                        context,
                                        'Private',
                                        'സ്വകാര്യം',
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                              ],
                            ),
                    ),
                    if (verifyingOtp) const SizedBox(height: 12),
                    PhoneVerification(
                      repo: widget.repo,
                      done: widget.done,
                      onVerifyingChanged: (v) {
                        if (mounted) setState(() => verifyingOtp = v);
                      },
                    ),
                  ],
                )
              : !consent
              ? Column(
                  key: const ValueKey('consent'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        context,
                        'Your safety &\nprivacy first.',
                        'സുരക്ഷയും\nസ്വകാര്യതയും.',
                      ),
                      style: const TextStyle(
                        fontFamily: displayFont,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        height: 1.06,
                        letterSpacing: -0.7,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        context,
                        'Before you jump in, here is how Pokam protects you.',
                        'തുടങ്ങുന്നതിന് മുമ്പ് നിങ്ങളുടെ സുരക്ഷയ്ക്കായി ചില കാര്യങ്ങൾ.',
                      ),
                      style: const TextStyle(
                        fontSize: 15,
                        color: muted,
                        height: 1.32,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Panel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _ConsentRow(
                            icon: Icons.lock_outline_rounded,
                            tone: mint,
                            title: tr(
                              context,
                              'Your number stays private',
                              'നിങ്ങളുടെ നമ്പർ സ്വകാര്യമാണ്',
                            ),
                            subtitle: tr(
                              context,
                              'Used only for sign-in. Never shown to other members.',
                              'പ്രവേശനത്തിന് മാത്രം. മറ്റുള്ളവർക്ക് കാണാനാകില്ല.',
                            ),
                          ),
                          const Divider(height: 22, color: line),
                          _ConsentRow(
                            icon: Icons.place_outlined,
                            tone: lime,
                            title: tr(
                              context,
                              'Public meetups only',
                              'പൊതുസ്ഥലങ്ങളിൽ മാത്രം',
                            ),
                            subtitle: tr(
                              context,
                              'Exact venue unlocks after joining. Choose your area by GPS, search, or pin.',
                              'ചേർന്നതിന് ശേഷമേ കൃത്യമായ സ്ഥലം കാണൂ.',
                            ),
                          ),
                          const Divider(height: 22, color: line),
                          _ConsentRow(
                            icon: Icons.shield_outlined,
                            tone: lilac,
                            title: tr(
                              context,
                              'You are always in control',
                              'പൂർണ്ണ നിയന്ത്രണം നിങ്ങൾക്ക്',
                            ),
                            subtitle: tr(
                              context,
                              'Respect boundaries, report concerns, or delete your account anytime from Settings.',
                              'പ്രശ്നങ്ങൾ റിപ്പോർട്ട് ചെയ്യാം, അക്കൗണ്ട് എപ്പോൾ വേണമെങ്കിലും ഇല്ലാതാക്കാം.',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: green,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () => setState(() => consent = true),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              tr(
                                context,
                                'Agree and continue',
                                'സമ്മതിച്ച് തുടരുക',
                              ),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward_rounded, size: 19),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () => guard(context, () async {
                        await widget.repo.signOut();
                        await widget.done();
                      }),
                      child: Text(
                        tr(context, 'Sign out', 'പുറത്തുകടക്കുക'),
                        style: const TextStyle(color: muted),
                      ),
                    ),
                  ],
                )
              : KeyedSubtree(
                  key: const ValueKey('profile-editor'),
                  child: ProfileEditor(repo: widget.repo, done: widget.done),
                ),
        ),
      ],
    ),
  );
}

class _ConsentRow extends StatelessWidget {
  const _ConsentRow({
    required this.icon,
    required this.tone,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final Color tone;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      IconTile(icon, tone: tone, size: 42),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 12.5, color: muted, height: 1.3),
            ),
          ],
        ),
      ),
    ],
  );
}

class _MiniTrust extends StatelessWidget {
  const _MiniTrust({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Flexible(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: ink),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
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
  late final bio = TextEditingController(
    text: widget.profile?['bio'] as String?,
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
  late String gender = switch (widget.profile?['gender'] as String?) {
    'female' => 'female',
    'male' => 'male',
    'other' => 'other',
    _ => '',
  };
  late bool ageConfirmed = widget.profile != null;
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
    bio.dispose();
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
        'bio': bio.text.trim(),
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
          SnackBar(
            content: Text(tr(context, 'Enter your name.', 'പേര് നൽകുക.')),
          ),
        );
        return;
      }
      if (gender.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(context, 'Select your gender.', 'ലിംഗം തിരഞ്ഞെടുക്കുക.'),
            ),
          ),
        );
        return;
      }
      if (!ageConfirmed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'Confirm you are 18 years or older to continue.',
                'തുടരാൻ നിങ്ങൾക്ക് 18 വയസ്സോ അതിൽ കൂടുതലോ ആണെന്ന് ഉറപ്പിക്കുക.',
              ),
            ),
          ),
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
      Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              InkWell(
                onTap: busy ? null : pickPhoto,
                customBorder: const CircleBorder(),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: preview != null ? green : line,
                      width: 1.5,
                    ),
                  ),
                  child: CircleAvatar(
                    radius: 48,
                    backgroundColor: mint,
                    backgroundImage: preview == null
                        ? const AssetImage(
                            'assets/pokam/avatar_placeholder.png',
                          )
                        : MemoryImage(preview!) as ImageProvider,
                  ),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: InkWell(
                  onTap: busy ? null : pickPhoto,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: lime,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                    ),
                    child: const Icon(
                      Icons.camera_alt_outlined,
                      size: 17,
                      color: ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 20),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: busy ? null : pickPhoto,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      photo != null
                          ? tr(context, 'Change photo', 'ചിത്രം മാറ്റുക')
                          : tr(context, 'Add a photo', 'ചിത്രം ചേർക്കുക'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr(context, 'Optional', 'നിർബന്ധമില്ല'),
                      style: const TextStyle(fontSize: 13.5, color: muted),
                    ),
                    if (photo != null)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 26),
                        ),
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                photo = null;
                                preview = null;
                              }),
                        child: Text(
                          tr(context, 'Remove photo', 'ചിത്രം നീക്കുക'),
                          style: const TextStyle(fontSize: 12, color: danger),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      Text(
        tr(context, 'Display name', 'പേര്'),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: name,
        maxLength: 60,
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: const Color(0xFFEFEEE5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          hintText: tr(context, 'What should we call you?', 'നിങ്ങളുടെ പേര്'),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        tr(context, 'Gender', 'ലിംഗം'),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          for (final option in [
            ('female', 'Woman', 'സ്ത്രീ', Icons.female_rounded),
            ('male', 'Man', 'പുരുഷൻ', Icons.male_rounded),
            ('other', 'Other', 'മറ്റുള്ളവ', Icons.transgender_rounded),
          ]) ...[
            if (option.$1 != 'female') const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: busy ? null : () => setState(() => gender = option.$1),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: gender == option.$1
                            ? lime.withValues(alpha: 0.72)
                            : const Color(0xFFF3F2E9),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: gender == option.$1 ? green : line,
                          width: gender == option.$1 ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(option.$4, size: 22, color: ink),
                          const SizedBox(height: 4),
                          Text(
                            tr(context, option.$2, option.$3),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: gender == option.$1
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (gender == option.$1)
                      const Positioned(
                        right: 6,
                        top: 6,
                        child: CircleAvatar(
                          radius: 9,
                          backgroundColor: green,
                          child: Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 16),
      Text(
        tr(
          context,
          'Short bio (optional)',
          'ചെറിയ പരിചയക്കുറിപ്പ് (നിർബന്ധമില്ല)',
        ),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: bio,
        maxLength: 160,
        maxLines: 3,
        decoration: InputDecoration(
          filled: true,
          fillColor: const Color(0xFFEFEEE5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          hintText: tr(
            context,
            'Tell people a little about yourself…',
            'നിങ്ങളെക്കുറിച്ച് ചെറിയൊരു കുറിപ്പ്…',
          ),
          helperText: tr(
            context,
            'Visible to people who can see your plans.',
            'നിങ്ങളുടെ പ്ലാനുകൾ കാണുന്നവർക്ക് ഇത് കാണാം.',
          ),
        ),
      ),
      if (isOnboarding) ...[
        const SizedBox(height: 10),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: busy
              ? null
              : () => setState(() => ageConfirmed = !ageConfirmed),
          child: Row(
            children: [
              Checkbox(
                value: ageConfirmed,
                activeColor: green,
                checkColor: lime,
                onChanged: busy
                    ? null
                    : (v) => setState(() => ageConfirmed = v ?? false),
              ),
              Expanded(
                child: Text(
                  tr(
                    context,
                    'I confirm I am 18 years or older',
                    'എനിക്ക് 18 വയസ്സോ അതിൽ കൂടുതലോ ആണെന്ന് ഉറപ്പിക്കുന്നു',
                  ),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );

  Widget _areaSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              height: 220,
              child: AbsorbPointer(
                child: AreaMap(
                  center: location == null
                      ? null
                      : (lat: location!.lat, lng: location!.lng),
                ),
              ),
            ),
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: lime.withValues(alpha: 0.45),
                shape: BoxShape.circle,
              ),
            ),
            Image.asset(
              'assets/pokam/location_pin.png',
              width: 32,
              height: 40,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Text(
        tr(context, 'Your selected area', 'തിരഞ്ഞെടുത്ത പ്രദേശം'),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      const SizedBox(height: 6),
      InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: busy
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
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: mint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: line),
          ),
          child: Row(
            children: [
              const Icon(Icons.location_on_outlined, color: green, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  location?.displayName ??
                      tr(context, 'Choose an area', 'പ്രദേശം തിരഞ്ഞെടുക്കുക'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
              Text(
                tr(context, 'Change area', 'മാറ്റുക'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: green,
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 18, color: green),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      Text(
        tr(context, 'City or area', 'നഗരം അല്ലെങ്കിൽ പ്രദേശം'),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: city,
        maxLength: 80,
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: const Color(0xFFEFEEE5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          hintText: tr(context, 'e.g. Ernakulam', 'ഉദാ: എറണാകുളം'),
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          const Icon(Icons.lock_outline_rounded, size: 15, color: muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              tr(
                context,
                'Your exact live location isn’t shared.',
                'നിങ്ങളുടെ കൃത്യമായ തത്സമയ സ്ഥാനം പങ്കിടില്ല.',
              ),
              style: const TextStyle(fontSize: 12.5, color: muted),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _interestsSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              tr(
                context,
                'Choose 3 activities',
                '3 താൽപ്പര്യങ്ങൾ തിരഞ്ഞെടുക്കുക',
              ),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: interests.length == 3 ? green : lime,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              '${interests.length}/3',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: interests.length == 3 ? lime : ink,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 2.55,
        children: [
          for (final key in categories.keys)
            Builder(
              builder: (ctx) {
                final selected = interests.contains(key);
                final disabled = !selected && interests.length == 3;
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: disabled
                      ? null
                      : () => setState(() {
                          if (selected) {
                            interests.remove(key);
                          } else {
                            interests.add(key);
                          }
                        }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: selected
                          ? lime
                          : disabled
                          ? const Color(0xFFF3F2E9).withValues(alpha: 0.6)
                          : categories[key]!.$4,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected ? green : line,
                        width: selected ? 1.6 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          categories[key]!.$3,
                          size: 20,
                          color: disabled ? muted : ink,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            categoryName(ctx, key),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: disabled ? muted : ink,
                            ),
                          ),
                        ),
                        if (selected) ...[
                          const SizedBox(width: 4),
                          const CircleAvatar(
                            radius: 9,
                            backgroundColor: green,
                            child: Icon(
                              Icons.check_rounded,
                              size: 12,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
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
          const SizedBox(height: 16),
          _areaSection(),
          const SizedBox(height: 16),
          _interestsSection(),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(tr(context, 'Save profile', 'പ്രൊഫൈൽ സൂക്ഷിക്കുക')),
          ),
        ],
      );
    }

    final titles = [
      tr(context, 'Make it yours.', 'നിങ്ങളുടെ പ്രൊഫൈൽ.'),
      tr(context, 'Find your people.', 'അടുത്തുള്ളവരെ കണ്ടെത്താം.'),
      tr(context, 'Pick your vibes.', 'താൽപ്പര്യങ്ങൾ.'),
    ];
    final subtitles = [
      tr(
        context,
        'A little about you helps people connect.',
        'നിങ്ങളെക്കുറിച്ച് ചെറിയൊരു പരിചയം.',
      ),
      tr(
        context,
        'Choose an area to discover plans nearby.',
        'അടുത്തുള്ള പ്ലാനുകൾ കാണാൻ പ്രദേശം തിരഞ്ഞെടുക്കുക.',
      ),
      tr(
        context,
        'Pick 3 activities so we can surface plans you’ll love.',
        'നിങ്ങൾക്ക് ഇഷ്ടപ്പെടുന്ന പ്ലാനുകൾ കാണാൻ 3 എണ്ണം തിരഞ്ഞെടുക്കുക.',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  height: 5,
                  margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                  decoration: BoxDecoration(
                    color: i <= step ? green : line,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            const SizedBox(width: 10),
            Text(
              '${step + 1} ${tr(context, 'of', '/')} 3',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          titles[step],
          style: const TextStyle(
            fontFamily: displayFont,
            fontSize: 32,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.7,
            height: 1.06,
            color: ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitles[step],
          style: const TextStyle(fontSize: 14.5, color: muted),
        ),
        const SizedBox(height: 18),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOutCubic,
          child: KeyedSubtree(
            key: ValueKey('step-$step'),
            child: step == 0
                ? _photoAndName()
                : step == 1
                ? _areaSection()
                : _interestsSection(),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            if (step > 0) ...[
              SizedBox(
                height: 52,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    side: const BorderSide(color: line),
                    backgroundColor: const Color(0xFFF3F2E9),
                    foregroundColor: ink,
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                  ),
                  onPressed: busy ? null : () => setState(() => step--),
                  child: Text(
                    tr(context, 'Back', 'മടങ്ങുക'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: SizedBox(
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: green,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: busy ? null : nextStep,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        step < 2
                            ? tr(context, 'Continue', 'തുടരുക')
                            : tr(context, 'Start exploring', 'തുടങ്ങാം'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward_rounded, size: 19),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
