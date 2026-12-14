import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/models.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class _OnboardingPoint {
  const _OnboardingPoint({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;
}

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.previewBuilder,
    required this.points,
  });

  final String badge;
  final String title;
  final String subtitle;
  final Color accentColor;
  final Widget Function(BuildContext context) previewBuilder;
  final List<_OnboardingPoint> points;
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageController = PageController();
  int _currentPage = 0;

  late final List<_OnboardingSlide> _slides = [
    _OnboardingSlide(
      badge: 'HOME & PERSONAL LEDGER',
      title: 'All Your Cashflow in One Clear View',
      subtitle:
          'Monitor personal spending alongside confirmed group settlements—with zero double-counting.',
      accentColor: HisaabColors.primary,
      previewBuilder: (context) => _CashflowPreviewCard(),
      points: const [
        _OnboardingPoint(
          icon: Icons.bolt_rounded,
          title: '3-Tap Personal Tracking',
          description:
              'Log daily income and expenses in seconds with smart and custom categories.',
        ),
        _OnboardingPoint(
          icon: Icons.account_balance_rounded,
          title: 'True Home Income & Expenses',
          description:
              'Total Income includes confirmed settlement receipts; Total Expenses counts actual paid bills once.',
        ),
        _OnboardingPoint(
          icon: Icons.pie_chart_rounded,
          title: 'Visual Analytics & CSV/JSON Exports',
          description:
              'Explore spending donuts, 6-month trends, and export formula-safe backups anytime.',
        ),
      ],
    ),
    _OnboardingSlide(
      badge: 'GROUP & TRIP SPLITTING',
      title: 'Split Bills Fair to the Exact Paisa',
      subtitle:
          'Built for roommates, friends, and trips—every split sums cleanly with zero rounding drift.',
      accentColor: HisaabColors.positive,
      previewBuilder: (context) => _SplitPreviewCard(),
      points: const [
        _OnboardingPoint(
          icon: Icons.phone_android_rounded,
          title: 'Find Friends by Phone or Invite Link',
          description:
              'Search registered Hisaab users directly by mobile number or share secure invite links.',
        ),
        _OnboardingPoint(
          icon: Icons.tune_rounded,
          title: '4 Flexible Split Modes + Multi-Payer',
          description:
              'Divide bills by Equal, Exact, Percentage, or Shares—even when multiple friends paid.',
        ),
        _OnboardingPoint(
          icon: Icons.calculate_rounded,
          title: 'Integer-Paise Precision',
          description:
              'All calculations use integer paise (1 INR = 100 paise) so group ledgers always balance to ₹0.00.',
        ),
      ],
    ),
    _OnboardingSlide(
      badge: 'VERIFIED SETTLEMENTS',
      title: 'Settle Calmly—Only After Payer Confirms',
      subtitle:
          'No accidental balance changes: every settlement request requires explicit confirmation.',
      accentColor: const Color(0xFF835CE6),
      previewBuilder: (context) => _SettlementPreviewCard(),
      points: const [
        _OnboardingPoint(
          icon: Icons.swap_horiz_rounded,
          title: 'Smart Debt Simplification',
          description:
              'Automatically minimizes cross-member debts into the fewest transfers possible.',
        ),
        _OnboardingPoint(
          icon: Icons.verified_user_rounded,
          title: 'Confirm or Reject Requests',
          description:
              'Receivers send a request; balances and income update only after the payer confirms it.',
        ),
        _OnboardingPoint(
          icon: Icons.history_rounded,
          title: 'Live Group Activities & Notifications',
          description:
              'Track expenses, pending requests, confirmations, and rejections right on your Home tab.',
        ),
      ],
    ),
    _OnboardingSlide(
      badge: 'PRIVACY, SPEED & INTEGRITY',
      title: 'Fast Startup. Atomic Financial Safety.',
      subtitle:
          'Engineered to keep your personal and shared ledgers protected, fast, and consistent.',
      accentColor: HisaabColors.textPrimary,
      previewBuilder: (context) => _SecurityPreviewCard(),
      points: const [
        _OnboardingPoint(
          icon: Icons.mark_email_read_outlined,
          title: 'Email OTP & Unique Identity Checks',
          description:
              'Email verification, strong password policy, and duplicate email/phone protection.',
        ),
        _OnboardingPoint(
          icon: Icons.lock_clock_rounded,
          title: 'ACID Transactions & Idempotency',
          description:
              'Multi-document updates, duplicate-write guards, and version locks protect every write.',
        ),
        _OnboardingPoint(
          icon: Icons.offline_bolt_rounded,
          title: 'Local Cache with Instant Tab Sync',
          description:
              'Cached data opens immediately on launch while tabs refresh live changes seamlessly.',
        ),
      ],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish({String destination = '/'}) async {
    await ref.read(onboardingCompletedProvider.notifier).markCompleted();
    if (!mounted) return;
    context.go(destination);
  }

  void _nextPage() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finish();
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _currentPage == _slides.length - 1;
    final ext = context.hisaab;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const HisaabLogoMark(size: 36, radius: 11),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                'Hisaab',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isLast)
                        TextButton(
                          onPressed: () => _finish(),
                          child: const Text('Skip'),
                        )
                      else
                        TextButton(
                          onPressed: () => _finish(destination: '/login'),
                          child: const Text('Sign in'),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _slides.length,
                    onPageChanged: (index) =>
                        setState(() => _currentPage = index),
                    itemBuilder: (context, index) {
                      final slide = _slides[index];
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: PillBadge(
                                label: slide.badge,
                                backgroundColor: slide.accentColor.withValues(
                                  alpha: 0.12,
                                ),
                                textColor: slide.accentColor,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              slide.title,
                              style: Theme.of(context)
                                  .textTheme
                                  .displayMedium
                                  ?.copyWith(height: 1.15),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              slide.subtitle,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: ext.mutedText,
                                    height: 1.45,
                                  ),
                            ),
                            const SizedBox(height: 18),
                            slide.previewBuilder(context),
                            const SizedBox(height: 18),
                            SoftCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                children: [
                                  for (var i = 0;
                                      i < slide.points.length;
                                      i++) ...[
                                    if (i > 0)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        child: Divider(height: 1),
                                      ),
                                    _KeyPointTile(
                                      point: slide.points[i],
                                      accentColor: slide.accentColor,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < _slides.length; i++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              width: i == _currentPage ? 28 : 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: i == _currentPage
                                    ? HisaabColors.primary
                                    : HisaabColors.secondary,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          if (_currentPage > 0) ...[
                            Expanded(
                              flex: 2,
                              child: OutlinedButton(
                                onPressed: _previousPage,
                                child: const Text('Back'),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            flex: 3,
                            child: FilledButton.icon(
                              onPressed: _nextPage,
                              icon: Icon(
                                isLast
                                    ? Icons.rocket_launch_rounded
                                    : Icons.arrow_forward_rounded,
                                size: 18,
                              ),
                              label: Text(isLast ? 'Get Started' : 'Next'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyPointTile extends StatelessWidget {
  const _KeyPointTile({
    required this.point,
    required this.accentColor,
  });

  final _OnboardingPoint point;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Icon(point.icon, size: 20, color: accentColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                point.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                point.description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: ext.mutedText,
                      height: 1.4,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CashflowPreviewCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return HeroGradientCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Monthly Cashflow Snapshot',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '+₹24,500.00',
            style: tabularStyle(
              const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total Income',
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '₹42,000',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total Expenses',
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '₹17,500',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SplitPreviewCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return SoftCard(
      color: ext.softSurface,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Goa Villa · ₹8,400.00',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              const PillBadge(label: '4 Splits'),
            ],
          ),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              PillBadge(label: 'Equal', icon: Icons.balance_rounded),
              PillBadge(label: 'Exact ₹'),
              PillBadge(label: 'Percentage %'),
              PillBadge(label: 'Shares'),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettlementPreviewCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return SoftCard(
      color: ext.warningSurface,
      borderColor: ext.warningColor.withValues(alpha: 0.35),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Asha requested ₹1,000.00',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              const SettlementStatusBadge(status: SettlementStatus.pending),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Balances & Total Income update only after you tap Confirm.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _SecurityPreviewCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ext = context.hisaab;
    return SoftCard(
      color: ext.positiveSurface,
      borderColor: ext.positiveColor.withValues(alpha: 0.35),
      padding: const EdgeInsets.all(16),
      child: const Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          PillBadge(label: 'Email OTP', icon: Icons.verified_rounded),
          PillBadge(label: 'Phone Uniqueness', icon: Icons.phone_locked_rounded),
          PillBadge(label: 'MongoDB ACID', icon: Icons.shield_rounded),
          PillBadge(label: 'Instant Cache', icon: Icons.bolt_rounded),
        ],
      ),
    );
  }
}
