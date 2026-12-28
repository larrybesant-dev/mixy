import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mixvy/core/layout/app_layout.dart';
import 'package:mixvy/features/auth/controllers/auth_controller.dart';
import 'package:mixvy/models/room_model.dart';
import 'package:mixvy/services/analytics_service.dart';
import 'package:mixvy/services/room_service.dart';
import 'package:mixvy/shared/widgets/app_page_scaffold.dart';
import 'package:mixvy/widgets/brand_ui_kit.dart';

const _surface = Color(0xFF0B0D14);
const _surfaceHigh = Color(0xFF121622);
const _surfaceCard = Color(0xFF171C2A);
const _primary = Color(0xFF00E5FF);
const _primaryDim = Color(0xFF7B61FF);
const _gold = Color(0xFFFFC857);
const _onSurface = Color(0xFFF3F4F6);
const _onVariant = Color(0xFFA8B0C2);
const _success = Color(0xFF22C55E);
const _border = Color(0x26FFFFFF);

@visibleForTesting
Stream<List<RoomModel>> authLandingRoomStream({
  required String? uid,
  required Stream<List<RoomModel>> Function() authenticatedStream,
}) {
  if (uid == null || uid.isEmpty) {
    return Stream.value(const <RoomModel>[]);
  }
  return authenticatedStream();
}

final _authLiveRoomsProvider =
    StreamProvider.autoDispose<List<RoomModel>>((ref) {
  final uid = ref.watch(authControllerProvider.select((state) => state.uid));
  return authLandingRoomStream(
    uid: uid,
    authenticatedStream: () =>
        ref.watch(roomServiceProvider).watchLiveRooms(limit: 10),
  );
});

final _authUpcomingRoomsProvider =
    StreamProvider.autoDispose<List<RoomModel>>((ref) {
  final uid = ref.watch(authControllerProvider.select((state) => state.uid));
  return authLandingRoomStream(
    uid: uid,
    authenticatedStream: () =>
        ref.watch(roomServiceProvider).watchUpcomingRooms(limit: 4),
  );
});

class MixVyLoginScreen extends ConsumerStatefulWidget {
  const MixVyLoginScreen({super.key});

  @override
  ConsumerState<MixVyLoginScreen> createState() => _MixVyLoginScreenState();
}

class _MixVyLoginScreenState extends ConsumerState<MixVyLoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  bool _obscurePassword = true;
  late final AnimationController _animationController;
  late final Animation<double> _fadeAnimation;
  ProviderSubscription<AuthState>? _authStateSubscription;
  Timer? _countdownTimer;
  DateTime _now = DateTime.now();
  String? _pendingRoute;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );
    _animationController.forward();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _authStateSubscription = ref.listenManual<AuthState>(
      authControllerProvider,
      (previous, next) async {
        if (!mounted) return;
        if (previous?.uid == null && next.uid != null) {
          await AnalyticsService().logLogin(method: 'email_password');
          final destination = _pendingRoute;
          _pendingRoute = null;
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
          if (mounted && destination != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) context.go(destination);
            });
          }
        }
        final hasNewError = next.error != null && previous?.error != next.error;
        if (hasNewError) {
          _showMessage(next.error!, isError: true);
        }
      },
    );
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _authStateSubscription?.close();
    _animationController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final authState = ref.read(authControllerProvider);
    if (authState.isLoading || _formKey.currentState?.validate() != true) {
      return;
    }
    FocusScope.of(context).unfocus();
    await ref.read(authControllerProvider.notifier).login(
          _emailController.text.trim(),
          _passwordController.text.trim(),
        );
  }

  Future<void> _signInWithGoogle() async {
    if (ref.read(authControllerProvider).isLoading) return;
    FocusScope.of(context).unfocus();
    await ref.read(authControllerProvider.notifier).signInWithGoogle();
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFFF6E84) : _surfaceCard,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showAuthSheet({
    bool startWithSignUp = false,
    String? afterAuthRoute,
  }) async {
    if (startWithSignUp) {
      context.push('/register');
      return;
    }
    _pendingRoute = afterAuthRoute;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Consumer(
        builder: (context, sheetRef, _) {
          final authState = sheetRef.watch(authControllerProvider);
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Material(
                  color: _surfaceCard,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(28)),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                    child: _authForm(authState, sheetContext),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    if (mounted && ref.read(authControllerProvider).uid == null) {
      _pendingRoute = null;
    }
  }

  void _openPreview(RoomModel room) {
    if (room.isAdult || !room.allowGuestAccess) {
      _showAuthSheet();
      return;
    }
    context.push(
      '/rooms/room/${Uri.encodeComponent(room.id)}?preview=1',
      extra: room,
    );
  }

  String? _validateEmail(String? value) {
    final input = value?.trim() ?? '';
    if (input.isEmpty) return 'Enter your email';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(input)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    return (value ?? '').isEmpty ? 'Enter your password' : null;
  }

  @override
  Widget build(BuildContext context) {
    final liveRooms = ref.watch(_authLiveRoomsProvider);
    final upcomingRooms = ref.watch(_authUpcomingRoomsProvider);

    return AppPageScaffold(
      backgroundColor: _surface,
      safeArea: false,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Stack(
          children: [
            Positioned(
              top: -150,
              right: -80,
              child: _ambientBlob(_primaryDim.withAlpha(28), 330),
            ),
            Positioned(
              top: 280,
              left: -180,
              child: _ambientBlob(_primary.withAlpha(18), 360),
            ),
            SafeArea(
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: _header()),
                  SliverToBoxAdapter(child: _hero()),
                  SliverToBoxAdapter(
                    child: _contentSection(
                      child: _nextRoomBanner(upcomingRooms, liveRooms),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _contentSection(
                      title: 'LIVE PREVIEW LOUNGE',
                      trailing: _liveBadge(),
                      child: _livePreviewStrip(liveRooms),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _contentSection(child: _quickAccessBar()),
                  ),
                  SliverToBoxAdapter(
                    child: _contentSection(
                      title: 'CHOOSE YOUR VIBE',
                      child: _categoryGrid(),
                    ),
                  ),
                  SliverToBoxAdapter(child: _footerNavigation()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ambientBlob(Color color, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _header() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 420;
        final horizontalPadding =
            compact ? 12.0 : context.pageHorizontalPadding;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            compact ? 10 : 16,
            horizontalPadding,
            8,
          ),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: MixvyLogoFull(size: compact ? 28 : 34),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _showAuthSheet,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _onSurface,
                  side: const BorderSide(color: _border),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 11 : 16,
                    vertical: compact ? 7 : 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: const StadiumBorder(),
                ),
                child: const Text('Log In'),
              ),
              const SizedBox(width: 6),
              _gradientButton(
                label: 'Sign Up',
                compact: true,
                tight: compact,
                onPressed: () => _showAuthSheet(startWithSignUp: true),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _hero() {
    return _contentSection(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              key: const Key('login-heading'),
              label: 'Where chemistry meets connection.',
              header: true,
              headingLevel: 1,
              excludeSemantics: true,
              child: Text(
                'Where chemistry meets connection.',
                style: GoogleFonts.playfairDisplay(
                  color: _onSurface,
                  fontSize: context.isExpandedLayout ? 52 : 34,
                  fontWeight: FontWeight.w700,
                  height: 1.04,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Your VIP lounge, live mixers, and real connection.',
              style: GoogleFonts.raleway(
                color: _onVariant,
                fontSize: context.isExpandedLayout ? 18 : 15,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contentSection({
    String? title,
    Widget? trailing,
    required Widget child,
  }) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.pageHorizontalPadding,
            title == null ? 12 : 20,
            context.pageHorizontalPadding,
            8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.raleway(
                          color: _onVariant,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.8,
                        ),
                      ),
                    ),
                    if (trailing != null) trailing,
                  ],
                ),
                const SizedBox(height: 10),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }

  Widget _nextRoomBanner(
    AsyncValue<List<RoomModel>> upcoming,
    AsyncValue<List<RoomModel>> live,
  ) {
    final nextRoom = upcoming.valueOrNull
        ?.where((room) => room.allowGuestAccess && !room.isTestRoom)
        .firstOrNull;
    final previewRoom = live.valueOrNull
        ?.where((room) => room.allowGuestAccess && !room.isTestRoom)
        .firstOrNull;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold.withAlpha(55)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NEXT LIVE ROOM',
                style: GoogleFonts.raleway(
                  color: _gold,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                nextRoom?.name ?? 'No room is scheduled yet',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.playfairDisplay(
                  color: _onSurface,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                nextRoom == null
                    ? 'Live mixers will appear here as hosts schedule them.'
                    : _countdownLabel(nextRoom.scheduledAt?.toDate()),
                style: GoogleFonts.raleway(
                  color: nextRoom == null ? _onVariant : _primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          );
          final actions = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: nextRoom == null ? null : _showAuthSheet,
                icon: const Icon(Icons.notifications_none_rounded, size: 17),
                label: const Text('Remind Me'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _gold,
                  side: BorderSide(
                    color: nextRoom == null ? _border : _gold,
                  ),
                  shape: const StadiumBorder(),
                ),
              ),
              _gradientButton(
                label: 'Join Preview Room',
                icon: Icons.play_arrow_rounded,
                onPressed: previewRoom == null
                    ? null
                    : () => _openPreview(previewRoom),
              ),
            ],
          );
          if (constraints.maxWidth >= 720) {
            return Row(
              children: [
                Expanded(child: details),
                const SizedBox(width: 20),
                actions,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              details,
              const SizedBox(height: 14),
              actions,
            ],
          );
        },
      ),
    );
  }

  String _countdownLabel(DateTime? scheduledAt) {
    if (scheduledAt == null) return 'Scheduled time coming soon';
    final remaining = scheduledAt.difference(_now);
    if (remaining.isNegative) return 'Starting now';
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes.remainder(60);
    final seconds = remaining.inSeconds.remainder(60);
    if (hours >= 24) {
      final days = remaining.inDays;
      return 'Starts in ${days}d ${hours.remainder(24)}h';
    }
    return 'Starts in ${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  Widget _livePreviewStrip(AsyncValue<List<RoomModel>> roomsAsync) {
    return roomsAsync.when(
      loading: () => const SizedBox(
        height: 210,
        child: Center(child: CircularProgressIndicator(color: _primary)),
      ),
      error: (_, __) => _dataUnavailable(
        'Live rooms are temporarily unavailable.',
        () => ref.invalidate(_authLiveRoomsProvider),
      ),
      data: (rooms) {
        final guestRooms = rooms
            .where(
              (room) =>
                  room.allowGuestAccess && !room.isAdult && !room.isTestRoom,
            )
            .take(8)
            .toList(growable: false);
        return SizedBox(
          height: 210,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: guestRooms.length + 2,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              if (index < guestRooms.length) {
                return _roomTile(guestRooms[index]);
              }
              if (index == guestRooms.length) return _openSeatTile();
              return _createJoinTile();
            },
          ),
        );
      },
    );
  }

  Widget _roomTile(RoomModel room) {
    final imageUrl = (room.thumbnailUrl ?? room.hostAvatarUrl ?? '').trim();
    return Semantics(
      button: true,
      label: 'Watch ${room.name} in preview mode',
      child: InkWell(
        onTap: () => _openPreview(room),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: 160,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: _surfaceCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _primary.withAlpha(55)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (imageUrl.isNotEmpty)
                      Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _roomFallback(room),
                      )
                    else
                      _roomFallback(room),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0x00000000), Color(0xB3000000)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    Positioned(top: 10, left: 10, child: _liveBadge()),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _surface.withAlpha(210),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Host',
                          style: GoogleFonts.raleway(
                            color: _gold,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.raleway(
                        color: _onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${room.liveListenerCount} watching',
                      style: GoogleFonts.raleway(
                        color: _onVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _roomFallback(RoomModel room) {
    final initial = room.name.trim().isEmpty ? 'M' : room.name.trim()[0];
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_primaryDim, _surfaceHigh],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          initial.toUpperCase(),
          style: GoogleFonts.playfairDisplay(
            color: _onSurface,
            fontSize: 42,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _openSeatTile() {
    return _actionTile(
      icon: Icons.event_seat_outlined,
      title: 'Seat Open',
      subtitle: 'Tap to Join',
      dashed: true,
      onTap: () => _showAuthSheet(afterAuthRoute: '/rooms'),
    );
  }

  Widget _createJoinTile() {
    return _actionTile(
      icon: Icons.add_rounded,
      title: '+ Create / Join',
      subtitle: 'Enter the lounge',
      onTap: () => _showAuthSheet(afterAuthRoute: '/rooms/create'),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool dashed = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: CustomPaint(
        painter: dashed ? _DashedBorderPainter() : null,
        child: Container(
          width: 150,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _surfaceHigh.withAlpha(220),
            borderRadius: BorderRadius.circular(18),
            border: dashed ? null : Border.all(color: _border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: dashed ? _gold : _primary, size: 30),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: GoogleFonts.raleway(
                  color: _onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: GoogleFonts.raleway(color: _onVariant, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickAccessBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.visibility_outlined, color: _primary, size: 18),
              const SizedBox(width: 8),
              Text(
                'Watch Live Rooms (Instant Guest Mode)',
                style: GoogleFonts.raleway(
                  color: _onSurface,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 4,
            children: [
              _quickAuthButton('Google', _signInWithGoogle),
              _quickAuthButton('Email', _showAuthSheet),
              _quickAuthButton(
                'Phone',
                () => _showMessage(
                  'Phone sign-in is not enabled. Use Google or email.',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quickAuthButton(String label, VoidCallback onPressed) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: label == 'Google' ? _primary : _onVariant,
        visualDensity: VisualDensity.compact,
      ),
      child: Text(label),
    );
  }

  Widget _categoryGrid() {
    const items = [
      (label: 'Lounge & Mixers', icon: Icons.weekend_outlined, route: '/rooms'),
      (
        label: 'Speed Dating',
        icon: Icons.favorite_border_rounded,
        route: '/speed-dating'
      ),
      (
        label: 'Events Calendar',
        icon: Icons.calendar_month_outlined,
        route: '/home'
      ),
      (
        label: 'Coin Shop & Gifts',
        icon: Icons.card_giftcard_rounded,
        route: '/profile/wallet'
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900
            ? 4
            : constraints.maxWidth >= 520
                ? 2
                : 1;
        final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: _categoryCard(
                  label: item.label,
                  icon: item.icon,
                  onTap: () => _showAuthSheet(afterAuthRoute: item.route),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _categoryCard({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: _surfaceCard,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: _primary, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.raleway(
                    color: _onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                color: _onVariant,
                size: 13,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footerNavigation() {
    const items = [
      (label: 'Live', icon: Icons.live_tv_outlined, route: '/rooms'),
      (label: 'Events', icon: Icons.calendar_today_outlined, route: '/home'),
      (label: 'Rooms', icon: Icons.forum_outlined, route: '/rooms'),
      (
        label: 'Gifts',
        icon: Icons.card_giftcard_outlined,
        route: '/profile/wallet'
      ),
      (label: 'Profile', icon: Icons.person_outline_rounded, route: '/profile'),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.pageHorizontalPadding,
        24,
        context.pageHorizontalPadding,
        20,
      ),
      child: Column(
        children: [
          _systemLiveIndicator(),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: _surfaceHigh,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                for (final item in items)
                  Expanded(
                    child: InkWell(
                      onTap: () => _showAuthSheet(afterAuthRoute: item.route),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              item.icon,
                              color:
                                  item.label == 'Live' ? _primary : _onVariant,
                              size: 20,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.label,
                              maxLines: 1,
                              style: GoogleFonts.raleway(
                                color: item.label == 'Live'
                                    ? _primary
                                    : _onVariant,
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            children: [
              _footerLink('Terms', '/legal/terms'),
              _footerLink('Privacy', '/legal/privacy'),
              _footerLink('Support', '/support'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _liveBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF7C245F),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(color: _primary.withAlpha(45), blurRadius: 10),
        ],
      ),
      child: Text(
        '● LIVE',
        style: GoogleFonts.raleway(
          color: _onSurface,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _systemLiveIndicator() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: _success,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: _success.withAlpha(90), blurRadius: 8),
            ],
          ),
        ),
        const SizedBox(width: 7),
        Text(
          'SYSTEM STATUS: LIVE',
          style: GoogleFonts.raleway(
            color: _success,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _gradientButton({
    required String label,
    required VoidCallback? onPressed,
    IconData? icon,
    bool compact = false,
    bool tight = false,
  }) {
    final style = TextButton.styleFrom(
      foregroundColor: _surface,
      padding: EdgeInsets.symmetric(
        horizontal: tight ? 11 : (compact ? 16 : 18),
        vertical: tight ? 7 : (compact ? 8 : 11),
      ),
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      textStyle: GoogleFonts.raleway(
        fontSize: 12,
        fontWeight: FontWeight.w800,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: onPressed == null
            ? null
            : const LinearGradient(colors: [_primaryDim, _primary]),
        color: onPressed == null ? _surfaceHigh : null,
        borderRadius: BorderRadius.circular(999),
      ),
      child: icon == null
          ? TextButton(
              onPressed: onPressed,
              style: style,
              child: Text(label),
            )
          : TextButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: 18),
              label: Text(label),
              style: style,
            ),
    );
  }

  Widget _dataUnavailable(String message, VoidCallback onRetry) {
    return Container(
      height: 120,
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Center(
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(message, style: const TextStyle(color: _onVariant)),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }

  Widget _authForm(AuthState authState, BuildContext sheetContext) {
    final isLoading = authState.isLoading;
    final supportsGoogleSignIn =
        ref.read(authControllerProvider.notifier).supportsGoogleSignIn;
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: _onVariant.withAlpha(100),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Welcome to the lounge',
            style: GoogleFonts.playfairDisplay(
              color: _onSurface,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Log in to chat, tip, create a room, or join the mic queue.',
            style: GoogleFonts.raleway(color: _onVariant, fontSize: 13),
          ),
          const SizedBox(height: 22),
          _brandInput(
            controller: _emailController,
            focusNode: _emailFocusNode,
            enabled: !isLoading,
            hint: 'Email address',
            prefixIcon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: _validateEmail,
            onFieldSubmitted: (_) => _passwordFocusNode.requestFocus(),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _passwordController,
            focusNode: _passwordFocusNode,
            enabled: !isLoading,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _login(),
            validator: _validatePassword,
            style: GoogleFonts.raleway(color: _onSurface),
            decoration: _inputDecoration(
              hint: 'Password',
              icon: Icons.lock_outline_rounded,
              suffix: IconButton(
                onPressed: isLoading
                    ? null
                    : () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: _onVariant,
                  size: 19,
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: isLoading
                  ? null
                  : () {
                      Navigator.of(sheetContext).pop();
                      context.push('/forgot-password');
                    },
              child: const Text('Forgot password?'),
            ),
          ),
          FilledButton(
            onPressed: isLoading ? null : _login,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              backgroundColor: _primary,
              foregroundColor: _surface,
              shape: const StadiumBorder(),
            ),
            child: isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: _surface,
                      strokeWidth: 2,
                    ),
                  )
                : const Text('LOG IN'),
          ),
          if (supportsGoogleSignIn) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: isLoading ? null : _signInWithGoogle,
              style: OutlinedButton.styleFrom(
                foregroundColor: _onSurface,
                minimumSize: const Size.fromHeight(48),
                side: const BorderSide(color: _border),
                shape: const StadiumBorder(),
              ),
              child: const Text('CONTINUE WITH GOOGLE'),
            ),
          ],
          const SizedBox(height: 8),
          TextButton(
            onPressed: isLoading
                ? null
                : () {
                    Navigator.of(sheetContext).pop();
                    context.push('/register');
                  },
            child: const Text('New here? Create an account'),
          ),
        ],
      ),
    );
  }

  Widget _brandInput({
    required TextEditingController controller,
    required FocusNode focusNode,
    required bool enabled,
    required String hint,
    required IconData prefixIcon,
    TextInputType keyboardType = TextInputType.text,
    TextInputAction textInputAction = TextInputAction.next,
    String? Function(String?)? validator,
    void Function(String)? onFieldSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onFieldSubmitted: onFieldSubmitted,
      validator: validator,
      style: GoogleFonts.raleway(color: _onSurface),
      decoration: _inputDecoration(hint: hint, icon: prefixIcon),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.raleway(color: _onVariant),
      prefixIcon: Icon(icon, color: _onVariant, size: 19),
      suffixIcon: suffix,
      filled: true,
      fillColor: _surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: _primary),
      ),
    );
  }

  Widget _footerLink(String label, String route) {
    return TextButton(
      onPressed: () => context.push(route),
      child: Text(
        label,
        style: GoogleFonts.raleway(color: _onVariant, fontSize: 11),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _gold.withAlpha(130)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(18),
        ),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, distance + 7),
          paint,
        );
        distance += 12;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
