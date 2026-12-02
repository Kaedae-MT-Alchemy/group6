import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend.dart';
import '../../data/brand_data.dart';
import '../../state/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/contact_links.dart';
import '../../widgets/common.dart';

class ContactScreen extends ConsumerStatefulWidget {
  const ContactScreen({super.key});

  @override
  ConsumerState<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends ConsumerState<ContactScreen> {
  final _enquiryForm = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _org = TextEditingController();
  final _message = TextEditingController();
  String? _type = Brand.enquiryTypes.first;
  bool _consent = false;
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _org.dispose();
    _message.dispose();
    super.dispose();
  }

  bool _prefilled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final type = '${args['type'] ?? ''}';
      if (Brand.enquiryTypes.contains(type)) _type = type;
      final topic = '${args['topic'] ?? ''}';
      if (topic.isNotEmpty) {
        _message.text = 'Hi MT Alchemy, I am interested in: $topic.\n\n';
      }
    }
  }

  Future<void> _submit() async {
    final ok = _enquiryForm.currentState!.validate();
    if (!ok) return;
    if (!_consent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Please consent to the privacy notice first.')),
      );
      return;
    }
    setState(() => _sending = true);
    final result = await ref.read(enquiryRepositoryProvider).submit(
          name: _name.text.trim(),
          email: _email.text.trim(),
          type: _type ?? Brand.enquiryTypes.first,
          message: _message.text.trim(),
          consent: true,
        );
    if (!mounted) return;
    setState(() => _sending = false);
    result.when(
      success: (_) {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: AppColors.success),
                SizedBox(width: 10),
                Text('Enquiry received'),
              ],
            ),
            content: Text(
              'Thank you, ${_name.text.trim()}. Your $_type enquiry has been stored. We aim to reply within 1 working day.',
              style: const TextStyle(height: 1.6),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _clear();
                },
                child: const Text('Done'),
              ),
            ],
          ),
        );
      },
      failure: (f) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(f.message)));
      },
    );
  }

  void _clear() {
    _enquiryForm.currentState!.reset();
    _name.clear();
    _email.clear();
    _phone.clear();
    _org.clear();
    _message.clear();
    setState(() => _type = Brand.enquiryTypes.first);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: AppColors.deepBlue,
          child: PageWidth(
            padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('CONTACT',
                    style: TextStyle(
                        color: AppColors.softYellow,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2,
                        fontSize: 12)),
                const SizedBox(height: 14),
                Text(
                  'Let’s build a thriving workplace together.',
                  style: Theme.of(context)
                      .textTheme
                      .displayMedium
                      ?.copyWith(color: Colors.white, fontSize: 42),
                ),
                const SizedBox(height: 14),
                Text(
                  'Tell us about your team, your challenge and your timeline — we will come back with a proposed outline.',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: .84),
                      fontSize: 16,
                      height: 1.6),
                ),
              ],
            ),
          ),
        ),
        Band(
          color: AppColors.surface,
          padding: const EdgeInsets.symmetric(vertical: 60),
          child: ResponsiveBuilder(
            builder: (context, type) {
              final form = _enquiryFormCard();
              final info = _contactCard();

              if (type == ScreenType.mobile) {
                return Column(children: [form, const SizedBox(height: 26), info]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: form),
                  const SizedBox(width: 32),
                  Expanded(flex: 5, child: info),
                ],
              );
            },
          ),
        ),
        const _QuickSignup(),
      ],
    );
  }

  Widget _enquiryFormCard() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Form(
        key: _enquiryForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Send an enquiry',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Fields marked * are required.',
                style: TextStyle(fontSize: 13.5)),
            const SizedBox(height: 22),
            ResponsiveBuilder(
              builder: (context, ts) {
                final half = ts != ScreenType.mobile;
                Widget row(List<Widget> children) => half
                    ? Row(
                        children: [
                          for (var i = 0; i < children.length; i++) ...[
                            if (i > 0) const SizedBox(width: 16),
                            Expanded(child: children[i]),
                          ],
                        ],
                      )
                    : Column(children: children);

                return Column(
                  children: [
                    row([
                      TextFormField(
                        controller: _name,
                        decoration: const InputDecoration(
                            labelText: 'Full name *',
                            prefixIcon: Icon(Icons.person_outline_rounded)),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Full name is required'
                            : null,
                      ),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                            labelText: 'Email address *',
                            prefixIcon: Icon(Icons.mail_outline_rounded)),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Email address is required';
                          }
                          if (!RegExp(r'^[\w\.\-]+@([\w\-]+\.)+[\w\-]{2,4}$')
                              .hasMatch(v.trim())) {
                            return 'Invalid email format';
                          }
                          return null;
                        },
                      ),
                    ]),
                    const SizedBox(height: 16),
                    row([
                      TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                            labelText: 'Phone number',
                            prefixIcon: Icon(Icons.phone_outlined)),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          if (v.trim().length < 8) {
                            return 'Enter a valid phone number';
                          }
                          return null;
                        },
                      ),
                      TextFormField(
                        controller: _org,
                        decoration: const InputDecoration(
                            labelText: 'Organization',
                            prefixIcon: Icon(Icons.business_outlined)),
                      ),
                    ]),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _type,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Enquiry type *',
                          prefixIcon: Icon(Icons.category_outlined)),
                      items: [
                        for (final t in Brand.enquiryTypes)
                          DropdownMenuItem(value: t, child: Text(t)),
                      ],
                      onChanged: (v) => setState(() => _type = v),
                      validator: (v) =>
                          v == null ? 'Please select an enquiry type' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _message,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'How can we help? *',
                        alignLabelWithHint: true,
                        prefixIcon: Icon(Icons.message_outlined),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Message is required';
                        }
                        if (v.trim().length < 15) {
                          return 'Please give us at least 15 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    CheckboxListTile(
                      value: _consent,
                      onChanged: (v) => setState(() => _consent = v ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'I consent to MT Alchemy storing these details to respond to my enquiry (PDPA).',
                        style: TextStyle(fontSize: 13, height: 1.45),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 14,
                      runSpacing: 12,
                      children: [
                        PrimaryButton(
                          label: _sending ? 'Sending…' : 'Submit enquiry',
                          icon: Icons.send_rounded,
                          onPressed: _sending ? null : _submit,
                        ),
                        GhostButton(
                          label: 'Clear',
                          compact: true,
                          onPressed: _sending ? null : _clear,
                        ),
                      ],
                    ),
                    if (!Backend.isConfigured) ...[
                      const SizedBox(height: 12),
                      Text(
                        Backend.diagnosticMessage,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 500.ms);
  }

  Widget _contactCard() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.deepBlue, AppColors.indigo],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Talk to us directly',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 18),
              _ContactLine(
                  icon: Icons.chat_rounded,
                  label: 'WhatsApp',
                  value: Brand.phone,
                  onTap: () => ContactLinks.openWhatsApp(
                        context,
                        Brand.phone,
                        message:
                            'Hello MT Alchemy, I would like to enquire about your programmes.',
                      ),
                  actionHint: 'Tap to chat on WhatsApp',
                  trailingAction: IconButton(
                    tooltip: 'Call ${Brand.phone}',
                    onPressed: () => ContactLinks.call(context, Brand.phone),
                    icon: const Icon(Icons.phone_outlined,
                        size: 18, color: Colors.white70),
                  )),
              _ContactLine(
                  icon: Icons.mail_outline_rounded,
                  label: 'Gmail',
                  value: Brand.hasContactEmail
                      ? Brand.email
                      : 'Compose via Gmail',
                  onTap: () => ContactLinks.contact(context,
                      subject: 'MT Alchemy Enquiry'),
                  actionHint: 'Open Gmail compose'),
              const _ContactLine(
                  icon: Icons.place_outlined,
                  label: 'Base',
                  value: Brand.address),
              const _ContactLine(
                  icon: Icons.schedule_rounded,
                  label: 'Hours',
                  value: 'Mon–Fri, 9:00–18:00 (MYT)',
                  tapDisabled: true),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('What happens next',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              for (final s in const [
                'We aim to acknowledge your enquiry within 1 working day.',
                'A 30-minute discovery call to understand your goals.',
                'You receive a proposed programme outline and quote.',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_rounded,
                          size: 18, color: AppColors.success),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(s,
                            style: const TextStyle(fontSize: 14, height: 1.5)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              colors: [Color(0xFFE8EEF7), Color(0xFFF6F8FC)],
            ),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.map_rounded, size: 40, color: AppColors.indigo),
              const SizedBox(height: 8),
              const Text('Nilai, Negeri Sembilan, Malaysia',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.ink)),
              const Text('Serving clients across Malaysia & Singapore',
                  style: TextStyle(fontSize: 13)),
              const SizedBox(height: 12),
              GhostButton(
                label: 'Copy address',
                compact: true,
                onPressed: () async {
                  await Clipboard.setData(
                      const ClipboardData(text: Brand.address));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Address copied to clipboard')),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ContactLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final String actionHint;
  final bool tapDisabled;
  final Widget? trailingAction;

  const _ContactLine({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.actionHint = 'Tap to copy',
    this.tapDisabled = false,
    this.trailingAction,
  });

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: AppColors.softYellow),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label.toUpperCase(),
                  style: TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w800,
                      color: Colors.white.withValues(alpha: .7))),
              const SizedBox(height: 3),
              Text(value,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600)),
              if (!tapDisabled)
                Text(actionHint,
                    style:
                        const TextStyle(color: Colors.white60, fontSize: 11)),
            ],
          ),
        ),
        if (!tapDisabled) ...[
          ?trailingAction,
          Icon(
              onTap == null
                  ? Icons.copy_rounded
                  : Icons.open_in_new_rounded,
              size: 15,
              color: Colors.white54),
        ],
      ],
    );

    if (tapDisabled) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: row,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap ??
            () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$label copied to clipboard')),
                );
              }
            },
        child: row,
      ),
    );
  }
}

class _QuickSignup extends ConsumerStatefulWidget {
  const _QuickSignup();

  @override
  ConsumerState<_QuickSignup> createState() => _QuickSignupState();
}

class _QuickSignupState extends ConsumerState<_QuickSignup> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Band(
      color: AppColors.bg,
      padding: const EdgeInsets.symmetric(vertical: 54),
      child: ResponsiveBuilder(
        builder: (context, type) {
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Not ready to talk yet?',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text(
                'Join the monthly insight digest — practical tools for emotional intelligence at work.',
                style: TextStyle(height: 1.6),
              ),
            ],
          );

          final form = Form(
            key: _formKey,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final field = TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Work email',
                    hintText: 'you@company.com',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Email address is required';
                    }
                    if (!RegExp(r'^[\w\.\-]+@([\w\-]+\.)+[\w\-]{2,4}$')
                        .hasMatch(v.trim())) {
                      return 'Invalid email format';
                    }
                    return null;
                  },
                );
                final join = PrimaryButton(
                  label: 'Join',
                  onPressed: () async {
                    if (!_formKey.currentState!.validate()) return;
                    final email = _email.text.trim();
                    if (!Backend.isConfigured) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(Backend.diagnosticMessage)),
                      );
                      return;
                    }
                    final result = await ref
                        .read(enquiryRepositoryProvider)
                        .subscribe(email, consent: true);
                    if (!context.mounted) return;
                    result.when(
                      success: (_) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Subscribed — thank you!')),
                        );
                        _email.clear();
                      },
                      failure: (f) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(f.message)));
                      },
                    );
                  },
                );
                if (constraints.maxWidth < 420) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      field,
                      const SizedBox(height: 12),
                      join,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: field),
                    const SizedBox(width: 12),
                    join,
                  ],
                );
              },
            ),
          );

          if (type == ScreenType.mobile) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [copy, const SizedBox(height: 18), form],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(flex: 5, child: copy),
              const SizedBox(width: 40),
              Expanded(flex: 7, child: form),
            ],
          );
        },
      ),
    );
  }
}
