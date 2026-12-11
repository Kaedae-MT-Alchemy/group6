import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../config/app_config.dart';
import '../core/backend.dart';
import '../data/brand_data.dart';
import '../main.dart' show BackendStatusBanner;
import '../repositories/auth_repository.dart';
import '../state/auth_controller.dart';
import '../state/cart_provider.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../utils/contact_links.dart';
import 'app_logo.dart';
import 'ai_assistant_sheet.dart';
import 'common.dart';
import 'live_updates.dart';

/// Public site chrome: adaptive top navigation (AppBar + Drawer) and footer.
class AppShell extends ConsumerStatefulWidget {
  final Widget child;
  final String route;
  final bool showFooter;

  const AppShell({
    super.key,
    required this.child,
    required this.route,
    this.showFooter = true,
  });

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  void _go(String route) {
    if (ModalRoute.of(context)?.settings.name == route) return;
    Navigator.pushNamed(context, route);
  }

  Future<void> _signOut() async {
    await ref.read(authControllerProvider).signOut();
    if (mounted) Navigator.pushNamedAndRemoveUntil(context, '/', (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final wide = !isMobile(context);
    final cartCount = ref.watch(cartProvider.select((c) => c.cartCount));

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.bg,
      drawer: wide
          ? null
          : _MobileDrawer(
              onGo: _go,
              onSignOut: _signOut,
              profile: profile,
              cartCount: cartCount,
            ),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(72),
        child: _TopBar(
          route: widget.route,
          profile: profile,
          wide: wide,
          cartCount: cartCount,
          onSignOut: _signOut,
          onMenu: () => _scaffoldKey.currentState?.openDrawer(),
          onGo: _go,
        ),
      ),
      floatingActionButton: AiAssistantFab(currentRoute: widget.route),
      body: RealtimeNotificationListener(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BackendStatusBanner(),
              widget.child,
              if (widget.showFooter) const AppFooter(),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String route;
  final UserProfile? profile;
  final bool wide;
  final int cartCount;
  final VoidCallback onSignOut;
  final VoidCallback onMenu;
  final ValueChanged<String> onGo;

  const _TopBar({
    required this.route,
    required this.profile,
    required this.wide,
    required this.cartCount,
    required this.onSignOut,
    required this.onMenu,
    required this.onGo,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: PageWidth(
        max: 1320,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: SizedBox(
          height: 72,
          child: Row(
            children: [
              _Logo(onTap: () => onGo('/'), compact: !wide),
              const SizedBox(width: 28),
              if (wide)
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < Brand.navLabels.length; i++)
                          _NavLink(
                            label: Brand.navLabels[i],
                            active: route == Brand.navRoutes[i],
                            onTap: () => onGo(Brand.navRoutes[i]),
                          ),
                      ],
                    ),
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: 12),
              _CartButton(onGo: onGo, count: cartCount),
              const SizedBox(width: 8),
              if (wide) ...[
                if (profile != null) ...[
                  const LiveStatusChip(compact: true),
                  const NotificationBellButton(),
                ],
                const SizedBox(width: 4),
                _AccountButton(
                    profile: profile, onGo: onGo, onSignOut: onSignOut),
              ] else
                IconButton(
                  onPressed: onMenu,
                  icon: const Icon(Icons.menu_rounded),
                  tooltip: 'Menu',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  final VoidCallback? onTap;
  final bool compact;
  const _Logo({required this.onTap, required this.compact});

  @override
  Widget build(BuildContext context) {
    return AppLogo(markSize: 40, onTap: onTap, compact: compact);
  }
}

class _NavLink extends StatefulWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _NavLink({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.active
        ? AppColors.deepBlue
        : _hover
            ? AppColors.indigo
            : AppColors.muted;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  color: color,
                  fontWeight: widget.active ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: 200.ms,
                height: 2.5,
                width: widget.active || _hover ? 26 : 0,
                decoration: BoxDecoration(
                  color: widget.active ? AppColors.softYellow : AppColors.purple,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartButton extends StatelessWidget {
  final int count;
  final ValueChanged<String> onGo;
  const _CartButton({required this.count, required this.onGo});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        IconButton(
          onPressed: () => onGo('/cart'),
          tooltip: 'Cart',
          icon: const Icon(Icons.shopping_bag_outlined, size: 23),
        ),
        if (count > 0)
          Positioned(
            right: 6,
            top: 6,
            child: AnimatedContainer(
              duration: 250.ms,
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.purple,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white, width: 1.6),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AccountButton extends StatelessWidget {
  final UserProfile? profile;
  final ValueChanged<String> onGo;
  final VoidCallback onSignOut;
  const _AccountButton({
    required this.profile,
    required this.onGo,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final signedIn = profile != null;
    final displayName = profile?.displayName ?? '';
    final roleLabel = profile?.role ?? '';

    return PopupMenuButton<String>(
      tooltip: 'Account',
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (v) {
        if (v == 'signin') {
          onGo('/login');
        } else if (v == 'signout') {
          onSignOut();
        } else {
          onGo(v);
        }
      },
      itemBuilder: (context) => [
        if (!signedIn) ...[
          const PopupMenuItem(
            value: 'signin',
            child: Row(children: [
              Icon(Icons.login_rounded, size: 18),
              SizedBox(width: 10),
              Text('Sign in / Register'),
            ]),
          ),
        ] else ...[
          PopupMenuItem(
            enabled: false,
            child: Text(
              '$displayName - $roleLabel',
              style: const TextStyle(
                  fontWeight: FontWeight.w700, color: AppColors.ink),
            ),
          ),
          const PopupMenuItem(
              value: '/dashboard', child: Text('Learner dashboard')),
          const PopupMenuItem(
              value: '/employer', child: Text('Employer dashboard')),
          const PopupMenuItem(value: '/admin', child: Text('Admin portal')),
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'signout',
            child: Row(children: [
              Icon(Icons.logout_rounded, size: 18),
              SizedBox(width: 10),
              Text('Sign out'),
            ]),
          ),
        ],
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.deepBlue,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.person_rounded, size: 17, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              signedIn ? displayName.split(' ').first : 'Login / Register',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
            const Icon(Icons.keyboard_arrow_down_rounded,
                size: 16, color: Colors.white),
          ],
        ),
      ),
    );
  }
}

class _MobileDrawer extends StatelessWidget {
  final ValueChanged<String> onGo;
  final VoidCallback onSignOut;
  final UserProfile? profile;
  final int cartCount;

  const _MobileDrawer({
    required this.onGo,
    required this.onSignOut,
    required this.profile,
    required this.cartCount,
  });

  @override
  Widget build(BuildContext context) {
    final signedIn = profile != null;
    return Drawer(
      backgroundColor: AppColors.surface,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const SizedBox(height: 6),
            _Logo(compact: false, onTap: () {
              Navigator.pop(context);
              onGo('/');
            }),
            const SizedBox(height: 18),
            const Divider(),
            const SizedBox(height: 6),
            if (signedIn)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    const LiveStatusChip(),
                    const Spacer(),
                    const NotificationBellButton(),
                  ],
                ),
              ),
            for (var i = 0; i < Brand.navLabels.length; i++)
              ListTile(
                selected:
                    Brand.navRoutes[i] == ModalRoute.of(context)?.settings.name,
                selectedColor: AppColors.deepBlue,
                title: Text(
                  Brand.navLabels[i],
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                onTap: () {
                  Navigator.pop(context);
                  onGo(Brand.navRoutes[i]);
                },
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.shopping_bag_outlined),
              title: const Text('Cart',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              trailing: cartCount > 0
                  ? Chip(label: Text('$cartCount'))
                  : null,
              onTap: () {
                Navigator.pop(context);
                onGo('/cart');
              },
            ),
            ListTile(
              leading: const Icon(Icons.dashboard_outlined),
              title: const Text('Learner Dashboard',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.pop(context);
                onGo('/dashboard');
              },
            ),
            ListTile(
              leading: const Icon(Icons.business_outlined),
              title: const Text('Employer Portal',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.pop(context);
                onGo('/employer');
              },
            ),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Admin Portal',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.pop(context);
                onGo('/admin');
              },
            ),
            const SizedBox(height: 10),
            PrimaryButton(
              label: signedIn ? 'Sign out' : 'Login / Register',
              wide: true,
              onPressed: () {
                Navigator.pop(context);
                if (signedIn) {
                  onSignOut();
                } else {
                  onGo('/login');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class AppFooter extends StatelessWidget {
  const AppFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.deepBlue,
      child: PageWidth(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 52),
        child: ResponsiveBuilder(
          builder: (context, type) {
            final stacked = type == ScreenType.mobile;
            final about = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MT ALCHEMY',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    letterSpacing: .8,
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: Text(
                    Brand.tagline,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .72),
                      height: 1.6,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                if (!Backend.isConfigured && !AppConfig.isProduction) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white.withValues(alpha: .35)),
                    ),
                    child: const Text(
                      'PREVIEW MODE - CONFIGURE SUPABASE FOR LIVE DATA',
                      style: TextStyle(
                        color: AppColors.softYellow,
                        fontSize: 10,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                _ContactRow(
                    icon: Icons.mail_outline_rounded,
                    text: Brand.hasContactEmail
                        ? Brand.email
                        : 'Message via Gmail',
                    onTap: () => ContactLinks.contact(context,
                        subject: 'MT Alchemy Enquiry')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Flexible(
                      child: _ContactRow(
                        icon: Icons.chat_bubble_outline_rounded,
                        text: '${Brand.phone} (WhatsApp)',
                        onTap: () => ContactLinks.openWhatsApp(
                          context,
                          Brand.phone,
                          message:
                              'Hello MT Alchemy, I would like to enquire about your programmes.',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Call ${Brand.phone}',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => ContactLinks.call(context, Brand.phone),
                      icon: const Icon(Icons.phone_outlined,
                          size: 16, color: AppColors.softYellow),
                    ),
                  ],
                ),
              ],
            );

            final links = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _FooterHeading('EXPLORE'),
                for (var i = 0; i < Brand.navLabels.length; i++)
                  _FooterLink(
                    label: Brand.navLabels[i],
                    onTap: () => Navigator.pushNamed(context, Brand.navRoutes[i]),
                  ),
              ],
            );

            final portals = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _FooterHeading('PORTALS'),
                _FooterLink(
                    label: 'Login / Register',
                    onTap: () => Navigator.pushNamed(context, '/login')),
                _FooterLink(
                    label: 'Learner Dashboard',
                    onTap: () => Navigator.pushNamed(context, '/dashboard')),
                _FooterLink(
                    label: 'Employer Portal',
                    onTap: () => Navigator.pushNamed(context, '/employer')),
                _FooterLink(
                    label: 'Trainer Space',
                    onTap: () => Navigator.pushNamed(context, '/trainer')),
                _FooterLink(
                    label: 'Admin Portal',
                    onTap: () => Navigator.pushNamed(context, '/admin')),
              ],
            );

            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  about,
                  const SizedBox(height: 32),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: links),
                      Expanded(child: portals),
                    ],
                  ),
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: about),
                const SizedBox(width: 40),
                Expanded(flex: 3, child: links),
                const SizedBox(width: 40),
                Expanded(flex: 3, child: portals),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FooterHeading extends StatelessWidget {
  final String text;
  const _FooterHeading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.softYellow,
            fontWeight: FontWeight.w800,
            fontSize: 12,
            letterSpacing: 1.6,
          ),
        ),
      );
}

class _FooterLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _FooterLink({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          onTap: onTap,
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .8),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
}

class _ContactRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  const _ContactRow({required this.icon, required this.text, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppColors.softYellow),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                text,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .8),
                  fontSize: 13.5,
                  decoration: onTap == null
                      ? TextDecoration.none
                      : TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      );
}