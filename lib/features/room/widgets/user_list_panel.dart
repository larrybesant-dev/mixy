import 'package:flutter/material.dart';

import '../../../core/utils/avatar_url_resolver.dart';
import '../../../features/room/controllers/room_state.dart';
import '../../../features/room/providers/presence_provider.dart';
import '../../../models/room_participant_model.dart';
import 'room_user_tile.dart';

enum RoomRosterSection { onCam, micQueue, chatting }

@visibleForTesting
RoomRosterSection classifyRoomRosterParticipant({
  required RoomParticipantModel participant,
  required Set<String> micQueueUserIds,
}) {
  if (participant.micOn) return RoomRosterSection.onCam;
  if (micQueueUserIds.contains(participant.userId)) {
    return RoomRosterSection.micQueue;
  }
  if (participant.camOn) return RoomRosterSection.onCam;
  return RoomRosterSection.chatting;
}

/// Sidebar roster grouped into three distinct buckets:
/// - On Cam / Talking Now
/// - Mic Queue
/// - Chatting
class UserListPanel extends StatefulWidget {
  const UserListPanel({
    super.key,
    required this.participants,
    required this.currentUserId,
    required this.presenceList,
    required this.displayNameById,
    required this.avatarUrlById,
    this.viewerIds = const <String>{},
    this.micQueueUserIds = const <String>{},
    this.onTapUser,
    this.onWhisper,
    this.onGift,
    this.onSendMoney,
    this.canMuteParticipants = false,
    this.onMuteParticipant,
  });

  final List<RoomParticipantModel> participants;
  final String currentUserId;
  final List<RoomPresenceModel> presenceList;
  final Map<String, String> displayNameById;
  final Map<String, String?> avatarUrlById;
  final Set<String> viewerIds;
  final Set<String> micQueueUserIds;
  final void Function(RoomParticipantModel participant)? onTapUser;
  final void Function(RoomParticipantModel participant)? onWhisper;
  final void Function(RoomParticipantModel participant)? onGift;
  final void Function(RoomParticipantModel participant)? onSendMoney;
  final bool canMuteParticipants;
  final Future<void> Function(RoomParticipantModel participant)?
      onMuteParticipant;

  @override
  State<UserListPanel> createState() => _UserListPanelState();
}

class _UserListPanelState extends State<UserListPanel> {
  bool _onCamExpanded = true;
  bool _queueExpanded = true;
  bool _audienceExpanded = true;
  String? _hoveredUserId;

  @override
  Widget build(BuildContext context) {
    const surface = Color(0xFF161A21);

    final onlineIds = {
      for (final p in widget.presenceList)
        if (p.isOnline &&
            (p.lastHeartbeatAt == null ||
                DateTime.now().difference(p.lastHeartbeatAt!).inSeconds < 60))
          p.userId,
    };

    final normalizedQueueIds = widget.micQueueUserIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();

    final sortedParticipants = [...widget.participants]..sort((left, right) {
        final leftRole = _roleRank(left.role);
        final rightRole = _roleRank(right.role);
        if (leftRole != rightRole) return leftRole.compareTo(rightRole);
        return right.lastActiveAt.compareTo(left.lastActiveAt);
      });

    final onCam = <RoomParticipantModel>[];
    final micQueue = <RoomParticipantModel>[];
    final chatting = <RoomParticipantModel>[];

    for (final p in sortedParticipants) {
      switch (classifyRoomRosterParticipant(
        participant: p,
        micQueueUserIds: normalizedQueueIds,
      )) {
        case RoomRosterSection.onCam:
          onCam.add(p);
        case RoomRosterSection.micQueue:
          micQueue.add(p);
        case RoomRosterSection.chatting:
          chatting.add(p);
      }
    }

    return ColoredBox(
      color: surface,
      child: CustomScrollView(
        slivers: [
          _sectionHeader(
            label: 'ON CAM / TALKING NOW',
            count: onCam.length,
            color: const Color(0xFFFF2E93),
            icon: Icons.graphic_eq_rounded,
            expanded: _onCamExpanded,
            onToggle: () => setState(() => _onCamExpanded = !_onCamExpanded),
          ),
          if (_onCamExpanded) _sectionList(onCam, onlineIds),
          _sectionHeader(
            label: 'MIC QUEUE',
            count: micQueue.length,
            color: const Color(0xFF00E5FF),
            icon: Icons.queue_rounded,
            expanded: _queueExpanded,
            onToggle: () => setState(() => _queueExpanded = !_queueExpanded),
          ),
          if (_queueExpanded) _sectionList(micQueue, onlineIds),
          _sectionHeader(
            label: 'CHATTING / AUDIENCE',
            count: chatting.length,
            color: const Color(0xFFA8B0C2),
            icon: Icons.groups_2_outlined,
            expanded: _audienceExpanded,
            onToggle: () =>
                setState(() => _audienceExpanded = !_audienceExpanded),
          ),
          if (_audienceExpanded) _sectionList(chatting, onlineIds),
          const SliverToBoxAdapter(child: SizedBox(height: 10)),
        ],
      ),
    );
  }

  SliverToBoxAdapter _sectionHeader({
    required String label,
    required int count,
    required Color color,
    required IconData icon,
    required bool expanded,
    required VoidCallback onToggle,
  }) {
    return SliverToBoxAdapter(
      child: InkWell(
        onTap: onToggle,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF111519),
            border: Border(
              top: BorderSide(color: color.withValues(alpha: 0.18)),
              bottom: BorderSide(color: color.withValues(alpha: 0.10)),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: 13),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                color: color,
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }

  SliverList _sectionList(
      List<RoomParticipantModel> entries, Set<String> onlineIds) {
    if (entries.isEmpty) {
      return SliverList(
        delegate: SliverChildListDelegate.fixed([
          const SizedBox(
            height: 38,
            child: Center(
              child: Text(
                'No users',
                style: TextStyle(color: Color(0xFF7D6D63), fontSize: 11),
              ),
            ),
          ),
        ]),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate((context, index) {
        final p = entries[index];
        final displayName = widget.displayNameById[p.userId] ??
            (p.displayName?.trim().isNotEmpty == true
                ? p.displayName!.trim()
                : p.userId);
        final avatarUrl = resolveAvatarUrl(
          directAvatarUrl: widget.avatarUrlById[p.userId],
          persistedProfileAvatarUrl: p.photoUrl,
        );
        final isMe = p.userId == widget.currentUserId;
        final isOnline = onlineIds.contains(p.userId);

        final showActions = _hoveredUserId == p.userId && !isMe;

        return MouseRegion(
          onEnter: (_) => setState(() => _hoveredUserId = p.userId),
          onExit: (_) {
            if (_hoveredUserId == p.userId) {
              setState(() => _hoveredUserId = null);
            }
          },
          child: Stack(
            children: [
              RoomUserTile(
                displayName: displayName,
                avatarUrl: avatarUrl,
                role: p.role,
                isCamOn: p.camOn,
                isMicOn: p.micOn,
                isMuted: p.isMuted,
                isMe: isMe,
                rankTier: p.rankTier,
                diamondLevel: p.diamondLevel,
                isViewingMe: widget.viewerIds.contains(p.userId),
                layout: RoomUserTileLayout.list,
                onTap: widget.onTapUser == null
                    ? null
                    : () => widget.onTapUser!(p),
              ),
              Positioned(
                left: 34,
                top: 25,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isOnline
                        ? const Color(0xFF22C55E)
                        : const Color(0xFF6B7280),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              if (showActions)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF111519),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color:
                              const Color(0xFF00E5FF).withValues(alpha: 0.28),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.canMuteParticipants && !p.isMuted)
                            _hoverAction(
                              tooltip: 'Mute participant',
                              icon: Icons.mic_off_rounded,
                              onPressed: widget.onMuteParticipant == null
                                  ? null
                                  : () => widget.onMuteParticipant!(p),
                            ),
                          _hoverAction(
                            tooltip: 'Whisper',
                            icon: Icons.message_outlined,
                            onPressed: widget.onWhisper == null
                                ? null
                                : () => widget.onWhisper!(p),
                          ),
                          _hoverAction(
                            tooltip: 'Send Gift',
                            icon: Icons.card_giftcard_outlined,
                            onPressed: widget.onGift == null
                                ? null
                                : () => widget.onGift!(p),
                          ),
                          _hoverAction(
                            tooltip: 'Send Money',
                            icon: Icons.attach_money_rounded,
                            onPressed: widget.onSendMoney == null
                                ? null
                                : () => widget.onSendMoney!(p),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      }, childCount: entries.length),
    );
  }

  Widget _hoverAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
      padding: EdgeInsets.zero,
      icon: Icon(icon, size: 15),
      color: const Color(0xFF00E5FF),
      disabledColor: const Color(0xFF6B7280),
    );
  }

  static int _roleRank(String role) {
    final normalized = normalizeRoomRole(role, fallbackRole: '');
    switch (normalized) {
      case roomRoleHost:
      case roomRoleOwner:
        return 0;
      case roomRoleCohost:
        return 1;
      case roomRoleModerator:
        return 2;
      case roomRoleStage:
        return 3;
      default:
        return 4;
    }
  }
}
