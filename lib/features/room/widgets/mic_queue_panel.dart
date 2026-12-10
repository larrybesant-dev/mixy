import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/mic_access_request_model.dart';
import '../providers/mic_access_provider.dart';
import 'room_rank_diamond_badge_row.dart';

/// Paltalk-style mic queue panel.
/// Shows the pending hand-raise queue with position numbers, requester names,
/// a time-remaining countdown per request, and approve/deny buttons for hosts.
class MicQueuePanel extends ConsumerStatefulWidget {
  const MicQueuePanel({
    super.key,
    required this.roomId,
    required this.currentUserId,
    required this.isHost,
    required this.displayNameById,
    this.rankTierById = const <String, int>{},
    this.diamondLevelById = const <String, int>{},
    this.onJoinQueue,
    this.onLeaveQueue,
    this.onApprove,
    this.onDeny,
    this.onPromote,
    this.onDemote,
    this.onDismiss,
    this.onWithdraw,
  });

  final String roomId;
  final String currentUserId;

  /// Whether the viewer is a host/cohost/moderator.
  final bool isHost;

  /// Display names keyed by userId (same map used by UserListPanel).
  final Map<String, String> displayNameById;
  final Map<String, int> rankTierById;
  final Map<String, int> diamondLevelById;

  /// Called when the user taps "Join Queue to Talk".
  final VoidCallback? onJoinQueue;

  /// Called when the user taps "Leave Queue".
  final ValueChanged<MicAccessRequestModel>? onLeaveQueue;

  /// Called when the host taps Approve on a request.
  final Future<void> Function(MicAccessRequestModel request)? onApprove;

  /// Called when the host taps Deny on a request.
  final Future<void> Function(MicAccessRequestModel request)? onDeny;

  /// Called when the host promotes a requester in queue.
  final Future<void> Function(MicAccessRequestModel request)? onPromote;

  /// Called when the host demotes a requester in queue.
  final Future<void> Function(MicAccessRequestModel request)? onDemote;

  /// Called when the host dismisses a requester from queue.
  final Future<void> Function(MicAccessRequestModel request)? onDismiss;

  /// Called when the requester lowers their own hand.
  final Future<void> Function(MicAccessRequestModel request)? onWithdraw;

  @override
  ConsumerState<MicQueuePanel> createState() => _MicQueuePanelState();
}

class _MicQueuePanelState extends ConsumerState<MicQueuePanel> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Tick every second to update countdown displays.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _countdownLabel(DateTime expiresAt) {
    final remaining = expiresAt.difference(DateTime.now());
    if (remaining.isNegative) return 'expired';
    final s = remaining.inSeconds.remainder(60).toString().padLeft(2, '0');
    final m = remaining.inMinutes.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Color _countdownColor(DateTime expiresAt) {
    final seconds = expiresAt.difference(DateTime.now()).inSeconds;
    if (seconds <= 30) return const Color(0xFFFF6E84);
    if (seconds <= 90) return const Color(0xFFFFA040);
    return const Color(0xFFFF2E93);
  }

  @override
  Widget build(BuildContext context) {
    const npSurfaceContainer = Color(0xFF161A21);
    const npSurfaceHigh = Color(0xFF241820);
    const npPrimary = Color(0xFF00E5FF);
    const npOnVariant = Color(0xFFA8B0C2);

    final requestsAsync = ref.watch(
      roomMicAccessRequestsProvider(widget.roomId),
    );

    return requestsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, e) => const Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          'Could not load the mic queue.',
          style: TextStyle(color: Color(0xFFFF6E84), fontSize: 12),
          textAlign: TextAlign.center,
        ),
      ),
      data: (requests) {
        final pending = requests
            .where((r) => r.status == 'pending' && !r.isExpired)
            .toList(growable: false);

        final myPending = pending
            .where((r) => r.requesterId == widget.currentUserId)
            .toList(growable: false);
        final hasMyPending = myPending.isNotEmpty;

        if (pending.isEmpty && widget.isHost) return const SizedBox.shrink();

        return DecoratedBox(
          decoration: BoxDecoration(
            color: npSurfaceContainer,
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                height: 28,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF140E22), Color(0xFF0B0A12)],
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.waving_hand_outlined,
                      color: Color(0xFF00E5FF),
                      size: 13,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'WAITING TO SPEAK',
                        style: TextStyle(
                          color: Color(0xFF00E5FF),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x5000E5FF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${pending.length}',
                        style: const TextStyle(
                          color: Color(0xFF00E5FF),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Queue list (max 5 visible, scrollable)
              if (!widget.isHost)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: hasMyPending
                          ? widget.onLeaveQueue == null
                              ? null
                              : () => widget.onLeaveQueue!(myPending.first)
                          : widget.onJoinQueue,
                      icon: Icon(
                        hasMyPending
                            ? Icons.exit_to_app_rounded
                            : Icons.record_voice_over_rounded,
                      ),
                      label: Text(
                        hasMyPending
                            ? 'Leave Queue (#${pending.indexWhere((r) => r.requesterId == widget.currentUserId) + 1})'
                            : 'Join Queue to Talk',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            hasMyPending ? const Color(0xFF8C2E3B) : npPrimary,
                        foregroundColor:
                            hasMyPending ? Colors.white : Colors.black,
                      ),
                    ),
                  ),
                ),
              if (pending.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: ListView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    itemCount: pending.length,
                    itemBuilder: (context, index) {
                      final req = pending[index];
                      final name = widget.displayNameById[req.requesterId] ??
                          req.requesterDisplayName.ifEmpty(req.requesterId);
                      final isMe = req.requesterId == widget.currentUserId;
                      final rankTier = req.requesterRankTier > 0
                          ? req.requesterRankTier
                          : (widget.rankTierById[req.requesterId] ?? 0);
                      final diamondLevel = req.requesterDiamondLevel > 0
                          ? req.requesterDiamondLevel
                          : (widget.diamondLevelById[req.requesterId] ?? 0);

                      return Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: isMe
                              ? npPrimary.withValues(alpha: 0.08)
                              : Colors.transparent,
                          border: Border(
                            bottom: BorderSide(
                              color: Colors.white.withValues(alpha: 0.05),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: npSurfaceHigh,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  color: npOnVariant,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.pan_tool_outlined,
                              color: Color(0xFFFFA040),
                              size: 13,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isMe ? '$name (you)' : name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isMe ? npPrimary : Colors.white,
                                      fontSize: 12,
                                      fontWeight: isMe
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                  RoomRankDiamondBadgeRow(
                                    rankTier: rankTier,
                                    diamondLevel: diamondLevel,
                                    compact: true,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              _countdownLabel(req.expiresAt),
                              style: TextStyle(
                                color: _countdownColor(req.expiresAt),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (isMe && !widget.isHost) ...[
                              const SizedBox(width: 8),
                              _IconBtn(
                                icon: Icons.pan_tool_alt_outlined,
                                color: const Color(0xFFFFD166),
                                tooltip: 'Lower hand',
                                onTap: () async {
                                  await widget.onWithdraw?.call(req);
                                },
                              ),
                            ] else if (widget.isHost) ...[
                              const SizedBox(width: 8),
                              _IconBtn(
                                icon: Icons.keyboard_arrow_up_rounded,
                                color: const Color(0xFF00E5FF),
                                tooltip: 'Promote in queue',
                                onTap: () async {
                                  await widget.onPromote?.call(req);
                                },
                              ),
                              const SizedBox(width: 2),
                              _IconBtn(
                                icon: Icons.keyboard_arrow_down_rounded,
                                color: const Color(0xFFA8B0C2),
                                tooltip: 'Demote in queue',
                                onTap: () async {
                                  await widget.onDemote?.call(req);
                                },
                              ),
                              const SizedBox(width: 2),
                              _IconBtn(
                                icon: Icons.check,
                                color: const Color(0xFF4CAF50),
                                tooltip: 'Approve',
                                onTap: () async {
                                  await widget.onApprove?.call(req);
                                },
                              ),
                              const SizedBox(width: 4),
                              _IconBtn(
                                icon: Icons.close,
                                color: const Color(0xFFFF6E84),
                                tooltip: 'Deny',
                                onTap: () async {
                                  await widget.onDeny?.call(req);
                                },
                              ),
                              const SizedBox(width: 2),
                              _IconBtn(
                                icon: Icons.delete_outline,
                                color: const Color(0xFF7D6D63),
                                tooltip: 'Dismiss',
                                onTap: () async {
                                  await widget.onDismiss?.call(req);
                                },
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => trim().isEmpty ? fallback : this;
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () async {
          await onTap();
        },
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Icon(icon, color: color, size: 15),
        ),
      ),
    );
  }
}
