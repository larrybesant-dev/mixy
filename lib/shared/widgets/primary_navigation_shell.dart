import 'package:flutter/material.dart';

import '../../core/layout/app_layout.dart';
import '../../core/theme.dart';
import '../../features/messaging/widgets/messenger_desktop_overlay.dart';

class PrimaryNavigationShell extends StatelessWidget {
  const PrimaryNavigationShell({
    super.key,
    required this.currentIndex,
    required this.onSelected,
    required this.onFriendsSelected,
    required this.onDiscoverSelected,
    required this.showBetaFeedback,
    required this.onBetaFeedbackSelected,
    required this.child,
    this.activeRoomId,
    this.activeRoomName,
    this.onLeaveRoom,
    this.isLeavingRoom = false,
    this.onReturnToRoom,
  });

  static const desktopNavigationKey =
      ValueKey<String>('primary-desktop-navigation');
  static const mobileNavigationKey =
      ValueKey<String>('primary-mobile-navigation');

  final int currentIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onFriendsSelected;
  final VoidCallback onDiscoverSelected;
  final bool showBetaFeedback;
  final VoidCallback onBetaFeedbackSelected;
  final Widget child;
  final String? activeRoomId;
  final String? activeRoomName;
  final VoidCallback? onLeaveRoom;
  final bool isLeavingRoom;
  final VoidCallback? onReturnToRoom;

  static const _items = <({IconData icon, String label})>[
    (icon: Icons.home_rounded, label: 'Home'),
    (icon: Icons.forum_rounded, label: 'Inbox'),
    (icon: Icons.groups_rounded, label: 'Rooms'),
    (icon: Icons.favorite_rounded, label: 'Dating'),
    (icon: Icons.account_circle_rounded, label: 'Profile'),
    (icon: Icons.settings_rounded, label: 'Settings'),
  ];

  static const _friendsDesktopIndex = 4;
  static const _discoverDesktopIndex = 5;
  static const _betaFeedbackDesktopIndex = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useDesktopNavigation =
            constraints.maxWidth >= AppBreakpoints.desktop;
        final shellChild = _buildShellChild(
          useCompactActions: !useDesktopNavigation,
        );

        return MessengerDesktopOverlay(
          child: Scaffold(
            backgroundColor: VelvetNoir.surface,
            body: useDesktopNavigation
                ? Row(
                    children: [
                      NavigationRail(
                        key: desktopNavigationKey,
                        backgroundColor: VelvetNoir.surface,
                        selectedIndex: currentIndex == 6
                            ? showBetaFeedback
                                ? _betaFeedbackDesktopIndex
                                : null
                            : currentIndex >= _friendsDesktopIndex
                                ? currentIndex + 2
                                : currentIndex,
                        onDestinationSelected: (index) {
                          if (index == _friendsDesktopIndex) {
                            onFriendsSelected();
                            return;
                          }
                          if (index == _discoverDesktopIndex) {
                            onDiscoverSelected();
                            return;
                          }
                          if (index == _betaFeedbackDesktopIndex) {
                            onBetaFeedbackSelected();
                            return;
                          }
                          onSelected(
                            index > _discoverDesktopIndex ? index - 2 : index,
                          );
                        },
                        extended: true,
                        minExtendedWidth: 196,
                        labelType: NavigationRailLabelType.none,
                        indicatorColor:
                            VelvetNoir.primary.withValues(alpha: 0.2),
                        selectedIconTheme: const IconThemeData(
                          color: VelvetNoir.primary,
                          size: 26,
                        ),
                        unselectedIconTheme: const IconThemeData(
                          color: VelvetNoir.onSurfaceVariant,
                          size: 23,
                        ),
                        selectedLabelTextStyle: const TextStyle(
                          color: VelvetNoir.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        unselectedLabelTextStyle: const TextStyle(
                          color: VelvetNoir.onSurfaceVariant,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                        leading: const Padding(
                          padding: EdgeInsets.fromLTRB(20, 20, 20, 28),
                          child: Text(
                            'MIXVY',
                            style: TextStyle(
                              color: VelvetNoir.primary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2,
                            ),
                          ),
                        ),
                        destinations: [
                          for (final item in [
                            ..._items.take(_friendsDesktopIndex),
                            (
                              icon: Icons.forum_outlined,
                              label: 'Quick Chat',
                            ),
                            (
                              icon: Icons.person_search_outlined,
                              label: 'Find People',
                            ),
                            ..._items.skip(_friendsDesktopIndex),
                          ])
                            NavigationRailDestination(
                              icon: Icon(item.icon),
                              label: Text(item.label),
                            ),
                          if (showBetaFeedback)
                            const NavigationRailDestination(
                              icon: Icon(Icons.science_outlined),
                              label: Text('Beta Feedback'),
                            ),
                        ],
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: Color(0x33232942),
                      ),
                      Expanded(child: shellChild),
                    ],
                  )
                : shellChild,
            bottomNavigationBar: useDesktopNavigation
                ? null
                : _VelvetBottomNav(
                    key: mobileNavigationKey,
                    currentIndex: currentIndex,
                    onSelected: onSelected,
                  ),
          ),
        );
      },
    );
  }

  Widget _buildShellChild({required bool useCompactActions}) {
    if ((activeRoomId ?? '').trim().isEmpty || onReturnToRoom == null) {
      return child;
    }
    final normalizedRoomName = activeRoomName?.trim() ?? '';
    final connectedRoomLabel = normalizedRoomName.isEmpty
        ? 'You are still connected to a room'
        : 'You are still connected to $normalizedRoomName';

    return Column(
      children: [
        Material(
          color: VelvetNoir.surfaceHigh,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.graphic_eq_rounded,
                      color: VelvetNoir.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        connectedRoomLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: VelvetNoir.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (useCompactActions)
                      IconButton(
                        key: const ValueKey<String>(
                          'leave-active-room-button',
                        ),
                        tooltip: isLeavingRoom ? 'Leaving room' : 'Leave room',
                        onPressed: onLeaveRoom,
                        color: const Color(0xFFFF8A8A),
                        icon: isLeavingRoom
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.logout_rounded),
                      )
                    else
                      OutlinedButton.icon(
                        key: const ValueKey<String>(
                          'leave-active-room-button',
                        ),
                        onPressed: onLeaveRoom,
                        icon: isLeavingRoom
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.logout_rounded, size: 18),
                        label: Text(isLeavingRoom ? 'Leaving...' : 'Leave'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFF8A8A),
                          side: const BorderSide(color: Color(0x99FF5C5C)),
                        ),
                      ),
                    const SizedBox(width: 8),
                    if (useCompactActions)
                      IconButton.filled(
                        key: const ValueKey<String>('return-to-room-button'),
                        tooltip: 'Return to room',
                        onPressed: onReturnToRoom,
                        style: IconButton.styleFrom(
                          backgroundColor: VelvetNoir.primary,
                          foregroundColor: VelvetNoir.ink,
                        ),
                        icon: const Icon(Icons.login_rounded),
                      )
                    else
                      FilledButton.icon(
                        key: const ValueKey<String>('return-to-room-button'),
                        onPressed: onReturnToRoom,
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Return to Room'),
                        style: FilledButton.styleFrom(
                          backgroundColor: VelvetNoir.primary,
                          foregroundColor: VelvetNoir.ink,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _VelvetBottomNav extends StatelessWidget {
  const _VelvetBottomNav({
    super.key,
    required this.currentIndex,
    required this.onSelected,
  });

  final int currentIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final selectedIndex = currentIndex >= 4 ? 4 : currentIndex;
    final items = PrimaryNavigationShell._items.take(5).toList(growable: false);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: VelvetNoir.surface,
        border: Border(top: BorderSide(color: VelvetNoir.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 74,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _VelvetNavItem(
                    icon: items[i].icon,
                    label: items[i].label,
                    selected: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VelvetNavItem extends StatelessWidget {
  const _VelvetNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const activeColor = VelvetNoir.primary;
    const inactiveColor = VelvetNoir.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 38,
                height: 24,
                decoration: BoxDecoration(
                  gradient: selected ? VelvetNoir.primaryGradient : null,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: selected ? 22 : 20,
                  color: selected ? VelvetNoir.ink : inactiveColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? activeColor : inactiveColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
