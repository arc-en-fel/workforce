import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/errors/app_error.dart';
import '../features/auth/application/session_controller.dart';
import '../features/workspace/domain/models.dart';
import 'theme.dart';

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    super.key,
    required this.session,
    required this.child,
    required this.location,
  });
  final SessionController session;
  final Widget child;
  final String location;
  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  bool _signingOut = false;
  List<({String label, IconData icon, String path})> _destinations(
    Membership membership,
  ) => [
    (label: 'Home', icon: Icons.space_dashboard_outlined, path: '/home'),
    (
      label: 'Attendance',
      icon: Icons.calendar_month_outlined,
      path: '/attendance',
    ),
    (label: 'Geo', icon: Icons.my_location, path: '/geo'),
    (label: 'Settings', icon: Icons.settings_outlined, path: '/settings'),
  ];

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.session.signOut();
    } on Object catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(failure))));
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final membership = widget.session.membership;
    // Logout/account changes clear access before GoRouter removes this shell.
    // Never render the previous private workspace during that transition.
    if (membership == null || widget.session.status != SessionStatus.ready) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final destinations = _destinations(membership);
    var selected = destinations.indexWhere(
      (item) =>
          widget.location == item.path ||
          widget.location.startsWith('${item.path}/'),
    );
    if (selected < 0) selected = 3;
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final content = Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              membership.companyName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              '${membership.role.label} workspace',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
        actions: [
          const Tooltip(
            message: 'Notifications are not enabled yet',
            child: IconButton(
              onPressed: null,
              icon: Icon(Icons.notifications_outlined),
            ),
          ),
          IconButton(
            tooltip: 'View my profile',
            onPressed: () => context.go('/profile'),
            icon: const Icon(Icons.person_outline),
          ),
          PopupMenuButton<String>(
            tooltip: 'Account options',
            enabled: !_signingOut,
            icon: const Icon(Icons.account_circle_outlined),
            onSelected: (value) async {
              if (value == 'logout') {
                await _signOut();
              } else if (value == 'password') {
                context.go('/set-password');
              } else if (value.startsWith('company:')) {
                widget.session.selectMembership(value.substring(8));
                if (context.mounted) context.go('/home');
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'password',
                child: Text('Change password'),
              ),
              if (widget.session.memberships.length > 1) ...[
                const PopupMenuDivider(),
                for (final company in widget.session.memberships)
                  PopupMenuItem(
                    value: 'company:${company.id}',
                    child: Text(company.companyName),
                  ),
              ],
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'logout', child: Text('Sign out')),
            ],
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(top: false, child: widget.child),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: selected,
              onDestinationSelected: (index) =>
                  context.go(destinations[index].path),
              destinations: [
                for (final item in destinations)
                  NavigationDestination(
                    icon: Icon(item.icon),
                    label: item.label,
                  ),
              ],
            ),
    );
    if (!wide) return content;
    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 240,
            color: AppColors.navy,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),
                    const Row(
                      children: [
                        Icon(
                          Icons.workspaces_rounded,
                          color: Color(0xFF80ABFF),
                          size: 30,
                        ),
                        SizedBox(width: 12),
                        Text(
                          'Workforce',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 46),
                    const Padding(
                      padding: EdgeInsets.only(left: 12, bottom: 12),
                      child: Text(
                        'WORKSPACE',
                        style: TextStyle(
                          color: Color(0xFF8DA2BD),
                          letterSpacing: 1.4,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    for (var index = 0; index < destinations.length; index++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          selected: selected == index,
                          selectedTileColor: const Color(0xFF263F5E),
                          iconColor: const Color(0xFFBCCADD),
                          textColor: const Color(0xFFBCCADD),
                          selectedColor: Colors.white,
                          leading: Icon(destinations[index].icon),
                          title: Text(destinations[index].label),
                          onTap: () => context.go(destinations[index].path),
                        ),
                      ),
                    const Spacer(),
                    Text(
                      membership.displayName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      membership.role.label,
                      style: const TextStyle(color: Color(0xFF8DA2BD)),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
          Expanded(child: content),
        ],
      ),
    );
  }
}
