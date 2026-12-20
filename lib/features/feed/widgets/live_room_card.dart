import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mixvy/models/room_model.dart';
import 'package:mixvy/core/utils/network_image_url.dart';
import '../../../core/theme.dart';
import '../../../core/providers/firebase_providers.dart';
import '../../profile/profile_view_providers.dart';
import '../../../presentation/providers/user_provider.dart';

class LiveRoomCard extends ConsumerWidget {
  final RoomModel room;
  final VoidCallback onTap;
  final String? recommendationReason;
  final String? recommendationTier;

  const LiveRoomCard({
    required this.room,
    required this.onTap,
    this.recommendationReason,
    this.recommendationTier,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thumbnailUrl = sanitizeNetworkImageUrl(room.thumbnailUrl);
    final liveHostName = room.hostId.isEmpty
        ? null
        : ref.watch(displayNameLiveProvider(room.hostId)).valueOrNull;
    final hostProfile = room.hostId.isEmpty
        ? null
        : ref.watch(userProfileFutureProvider(room.hostId)).valueOrNull;
    final hostName = getDisplayName(
      uid: room.hostId,
      resolvedDisplayName: liveHostName,
      profileUsername: hostProfile?.username,
      fallbackName: room.hostUsername,
    );
    final speakerCount = room.stageUserIds.length;
    final memberCount = room.memberCount > 0
        ? room.memberCount
        : room.stageUserIds.length + room.audienceUserIds.length;
    final category = room.category?.trim().toLowerCase() ?? '';
    final String activityLabel;
    if (speakerCount >= 2 && memberCount >= 8) {
      activityLabel = switch (category) {
        'music' => 'Stage is hot',
        'dating' => 'Chemistry flowing',
        'talk' => 'Real talk live',
        'gaming' => 'Squad locked in',
        _ => 'Conversation live',
      };
    } else if (speakerCount > 0) {
      activityLabel = switch (category) {
        'music' => 'Beats in motion',
        'dating' => 'Flirting energy',
        'chill' => 'Late night vibes',
        _ => 'Getting active',
      };
    } else if (memberCount >= 10) {
      activityLabel = 'Crowd building';
    } else if (memberCount >= 4) {
      activityLabel = 'Picking up';
    } else {
      activityLabel = 'Warming up';
    }

    return _InteractiveRoomCard(
      roomName: room.name,
      onTap: onTap,
      builder: (context, isActive) => AnimatedScale(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        scale: isActive ? 1.015 : 1.0,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          width: 160,
          decoration: BoxDecoration(
            color: VelvetNoir.surfaceHigh,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isActive ? VelvetNoir.primary : VelvetNoir.outlineVariant,
              width: isActive ? 1.4 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: VelvetNoir.primaryDim.withValues(
                  alpha: isActive ? 0.2 : (speakerCount > 0 ? 0.16 : 0.12),
                ),
                blurRadius: isActive ? 16 : (speakerCount > 0 ? 14 : 12),
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail / hero area
              Stack(
                children: [
                  if (thumbnailUrl != null)
                    CachedNetworkImage(
                      imageUrl: thumbnailUrl,
                      height: 68,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorWidget: (context, url, error) =>
                          _FallbackThumbnail(category: room.category),
                    )
                  else
                    _FallbackThumbnail(category: room.category),

                  // Host avatar bottom-left of thumbnail
                  if (room.hostAvatarUrl != null)
                    Positioned(
                      bottom: 4,
                      left: 4,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: VelvetNoir.surface,
                            width: 1.5,
                          ),
                        ),
                        child: ClipOval(
                          child: CachedNetworkImage(
                            imageUrl: room.hostAvatarUrl!,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),

                  // LIVE badge top-left
                  const Positioned(
                    top: 8,
                    left: 8,
                    child: _AnimatedLiveBadge(),
                  ),

                  // Member count top-right
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.people,
                            size: 11,
                            color: VelvetNoir.secondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '$memberCount',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: VelvetNoir.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // Info section
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.name.isNotEmpty ? room.name : 'Live Room',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: VelvetNoir.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'by $hostName',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: VelvetNoir.primary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (room.description?.isNotEmpty == true) ...[
                      const SizedBox(height: 3),
                      Text(
                        room.description!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: VelvetNoir.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 4),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: Text(
                        activityLabel,
                        key: ValueKey<String>(
                          'room-activity-${room.id}-$activityLabel',
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: speakerCount > 0
                              ? VelvetNoir.liveGlow
                              : VelvetNoir.onSurfaceVariant,
                        ),
                      ),
                    ),

                    // Category badge
                    if (room.category?.isNotEmpty == true) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: VelvetNoir.secondary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: VelvetNoir.secondary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          room.category!,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: VelvetNoir.secondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],

                    // Tier badge (optional)
                    if (recommendationTier?.isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: VelvetNoir.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          recommendationTier!,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: VelvetNoir.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InteractiveRoomCard extends StatefulWidget {
  const _InteractiveRoomCard({
    required this.roomName,
    required this.onTap,
    required this.builder,
  });

  final String roomName;
  final VoidCallback onTap;
  final Widget Function(BuildContext context, bool isActive) builder;

  @override
  State<_InteractiveRoomCard> createState() => _InteractiveRoomCardState();
}

class _InteractiveRoomCardState extends State<_InteractiveRoomCard> {
  final FocusNode _focusNode = FocusNode();
  bool _isHovered = false;
  bool _isFocused = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.space)) {
      widget.onTap();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final normalizedName = widget.roomName.trim();
    final roomLabel = normalizedName.isEmpty ? 'Live Room' : normalizedName;

    return Semantics(
      button: true,
      label: 'Join live room $roomLabel',
      onTap: widget.onTap,
      child: Focus(
        focusNode: _focusNode,
        onFocusChange: (value) => setState(() => _isFocused = value),
        onKeyEvent: _handleKeyEvent,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _focusNode.requestFocus();
              widget.onTap();
            },
            child: widget.builder(context, _isHovered || _isFocused),
          ),
        ),
      ),
    );
  }
}

// Fallback thumbnail when no image is set — gradient with category emoji
class _AnimatedLiveBadge extends StatefulWidget {
  const _AnimatedLiveBadge();

  @override
  State<_AnimatedLiveBadge> createState() => _AnimatedLiveBadgeState();
}

class _AnimatedLiveBadgeState extends State<_AnimatedLiveBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: VelvetNoir.error,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: VelvetNoir.liveGlow.withValues(
                  alpha: 0.28 + (_controller.value * 0.18),
                ),
                blurRadius: 10,
              ),
            ],
          ),
          child: const Text(
            '● LIVE',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 0.5,
            ),
          ),
        );
      },
    );
  }
}

class _FallbackThumbnail extends StatelessWidget {
  final String? category;

  const _FallbackThumbnail({this.category});

  @override
  Widget build(BuildContext context) {
    final normalized = category?.trim().toLowerCase() ?? '';
    final icon = switch (normalized) {
      'music' => '🎵',
      'dating' => '💕',
      'gaming' => '🎮',
      'talk' => '🎙️',
      'chill' => '✨',
      _ => '🎧',
    };

    return Container(
      height: 68,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VelvetNoir.primaryDim.withValues(alpha: 0.75),
            VelvetNoir.surface,
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(icon, style: const TextStyle(fontSize: 28)),
    );
  }
}
