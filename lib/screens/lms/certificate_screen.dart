import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend.dart';
import '../../data/brand_data.dart';
import '../../data/models.dart';
import '../../state/cart_provider.dart';
import '../../state/learning_providers.dart';
import '../../state/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/contact_links.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/common.dart';

class CertificateScreen extends ConsumerStatefulWidget {
  const CertificateScreen({super.key});

  @override
  ConsumerState<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends ConsumerState<CertificateScreen> {
  Certificate? _issuedCert;
  bool _loading = false;
  String? _error;
  final _verifyCode = TextEditingController();
  Certificate? _verifiedLookup;
  String? _verifyMsg;
  bool _verifying = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadLatest);
  }

  @override
  void dispose() {
    _verifyCode.dispose();
    super.dispose();
  }

  Future<void> _loadLatest() async {
    if (!Backend.isConfigured) return;
    final courseId = ref.read(activeCourseIdProvider);
    final res =
        await ref.read(certificateRepositoryProvider).latestForCourse(courseId);
    if (!mounted) return;
    final cert = res.dataOrNull;
    if (cert != null) {
      setState(() => _issuedCert = cert);
    }
  }

  Future<void> _issue(String courseId) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res =
        await ref.read(certificateRepositoryProvider).issueForCourse(courseId);
    if (!mounted) return;
    res.when(
      success: (cert) => setState(() {
        _loading = false;
        _issuedCert = cert;
      }),
      failure: (f) => setState(() {
        _loading = false;
        _error = f.message;
      }),
    );
  }

  Future<void> _verify() async {
    final code = _verifyCode.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _verifying = true;
      _verifyMsg = null;
      _verifiedLookup = null;
    });
    final res =
        await ref.read(certificateRepositoryProvider).verifyByCode(code);
    if (!mounted) return;
    res.when(
      success: (cert) => setState(() {
        _verifying = false;
        _verifiedLookup = cert;
        _verifyMsg = cert == null ? 'No certificate found for $code.' : null;
      }),
      failure: (f) => setState(() {
        _verifying = false;
        _verifyMsg = f.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final enrol = ref.watch(enrolmentProvider);
    final quiz = ref.watch(quizProvider);
    final activeId = quiz.courseId.isNotEmpty
        ? quiz.courseId
        : ref.watch(activeCourseIdProvider);
    final catalog =
        ref.watch(coursesProvider).valueOrNull?.dataOrNull ?? Content.courses;
    final course = catalog.firstWhere(
      (c) => c.id == activeId,
      orElse: () => catalog.first,
    );

    final learner = _issuedCert?.learnerName ??
        profile?.displayName ??
        'Learner';
    final passed = quiz.attempt?.passed ?? quiz.passed;
    final progress = enrol.progressOf(course.id);
    final eligible = progress >= 1 && (passed || _issuedCert != null);
    final issued = _issuedCert != null;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [AppColors.deepBlue, Color(0xFF2A2F63)]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: ResponsiveBuilder(
                  builder: (context, type) {
                    final txt = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          issued
                              ? 'Certificate Issued'
                              : eligible
                                  ? 'Ready to Issue'
                                  : 'Certificate Preview',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          issued
                              ? 'Code ${_issuedCert!.code} is recorded on the server and publicly verifiable.'
                              : eligible
                                  ? 'You completed the lessons and passed the assessment. Issue your verifiable certificate below.'
                                  : 'Complete all lessons (100%) and pass the assessment (4/5) to unlock certificate issuance.',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: .82),
                              fontSize: 15,
                              height: 1.6),
                        ),
                      ],
                    );
                    final btns = Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        if (Backend.isConfigured && !issued)
                          PrimaryButton(
                            label: _loading
                                ? 'Issuing…'
                                : 'Issue Certificate',
                            icon: Icons.workspace_premium_rounded,
                            onPressed: eligible && !_loading
                                ? () => _issue(course.id)
                                : null,
                          ),
                        if (issued)
                          PrimaryButton(
                            label: 'Copy Verification Code',
                            icon: Icons.copy_rounded,
                            onPressed: () async {
                              final text = _issuedCert!.verifyUrl.isNotEmpty
                                  ? '${_issuedCert!.code} · ${_issuedCert!.verifyUrl}'
                                  : _issuedCert!.code;
                              await Clipboard.setData(
                                  ClipboardData(text: text));
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Certificate verification details copied')),
                              );
                            },
                          ),
                      ],
                    );
                    if (type == ScreenType.mobile) {
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [txt, const SizedBox(height: 18), btns]);
                    }
                    return Row(children: [
                      Expanded(child: txt),
                      const SizedBox(width: 24),
                      btns
                    ]);
                  },
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_error!,
                      style: const TextStyle(color: AppColors.danger)),
                ),
              ],
              const SizedBox(height: 26),
              _certificateCard(
                learner: learner,
                course: _issuedCert?.courseTitle ?? course.title,
                instructor: course.instructor,
                issued: issued,
                cert: _issuedCert,
              ),
              const SizedBox(height: 20),
              Panel(
                title: 'Verify a certificate',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _verifyCode,
                            decoration: const InputDecoration(
                              hintText: 'Enter certificate code (e.g. MTA-...)',
                              prefixIcon: Icon(Icons.verified_user_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        PrimaryButton(
                          label: _verifying ? 'Checking…' : 'Verify',
                          compact: true,
                          onPressed: _verifying ? () {} : _verify,
                        ),
                      ],
                    ),
                    if (_verifyMsg != null) ...[
                      const SizedBox(height: 12),
                      Text(_verifyMsg!,
                          style: const TextStyle(color: AppColors.muted)),
                    ],
                    if (_verifiedLookup != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: AppColors.success.withValues(alpha: .4)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.verified_rounded,
                                color: AppColors.success),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Valid certificate ${_verifiedLookup!.code} issued to ${_verifiedLookup!.learnerName} for ${_verifiedLookup!.courseTitle}.',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                children: [
                  GhostButton(
                    label: 'Back to dashboard',
                    onPressed: () =>
                        Navigator.pushNamed(context, '/dashboard'),
                  ),
                  GhostButton(
                    label: 'Browse more courses',
                    onPressed: () =>
                        Navigator.pushNamed(context, '/upskilling'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _certificateCard({
    required String learner,
    required String course,
    required String instructor,
    required bool issued,
    required Certificate? cert,
  }) {
    final codeLabel = cert?.code ?? 'PREVIEW-NOT-ISSUED';
    final dateLabel = cert != null && cert.issuedAt.isNotEmpty
        ? cert.issuedAt.split('T').first
        : 'Pending completion';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(34),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.softYellow, width: 3),
      ),
      child: Column(
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppLogoMark(size: 52, radius: 14),
              SizedBox(width: 14),
              Text('MT ALCHEMY',
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2,
                      color: AppColors.deepBlue)),
            ],
          ),
          const SizedBox(height: 8),
          const Text('CERTIFICATE OF COMPLETION',
              style: TextStyle(
                  fontSize: 13,
                  letterSpacing: 3.2,
                  fontWeight: FontWeight.w800,
                  color: AppColors.purple)),
          const SizedBox(height: 26),
          Text('This is to certify that',
              style: TextStyle(
                  color: AppColors.muted.withValues(alpha: .9), fontSize: 14)),
          const SizedBox(height: 12),
          Text(learner,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink)),
          const SizedBox(height: 14),
          const Text('has successfully completed the programme',
              style: TextStyle(color: AppColors.muted, fontSize: 14)),
          const SizedBox(height: 12),
          Text(course,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: AppColors.deepBlue)),
          const SizedBox(height: 30),
          ResponsiveBuilder(
            builder: (context, type) {
              final meta = Column(
                children: [
                  _Meta(label: 'Completion date', value: dateLabel),
                  const SizedBox(height: 18),
                  _Meta(label: 'Certificate ID', value: codeLabel),
                ],
              );
              final trainer = Column(
                children: [
                  _Meta(label: 'Trainer / Instructor', value: instructor),
                  const SizedBox(height: 18),
                  const _Meta(
                      label: 'Issuing organisation', value: 'MT Alchemy'),
                ],
              );
              if (type == ScreenType.mobile) {
                return Column(
                    children: [meta, const SizedBox(height: 18), trainer]);
              }
              return Row(children: [
                Expanded(child: meta),
                const SizedBox(width: 24),
                Expanded(child: trainer),
              ]);
            },
          ),
          const SizedBox(height: 26),
          const Divider(color: AppColors.border),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: () => ContactLinks.contact(
                  context,
                  subject: 'Certificate Verification (${cert?.code ?? 'Preview'})',
                ),
                child: Text(
                    Brand.hasContactEmail ? Brand.email : 'Contact via Gmail',
                    style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.deepBlue,
                        decoration: TextDecoration.underline)),
              ),
              Text(
                  issued
                      ? 'Verified server record'
                      : 'Preview only — issue after passing assessment',
                  style: TextStyle(
                      fontSize: 12,
                      color: issued ? AppColors.success : AppColors.muted,
                      fontWeight: FontWeight.w600)),
              const Text('www.mtalchemy.my',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  final String label;
  final String value;
  const _Meta({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label.toUpperCase(),
            style: const TextStyle(
                fontSize: 10.5,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w800,
                color: AppColors.muted)),
        const SizedBox(height: 6),
        Text(value,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.ink)),
      ],
    );
  }
}
