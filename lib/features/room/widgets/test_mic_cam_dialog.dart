import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Local-only camera and microphone preview so visitors can check their setup
/// before going live. Nothing is sent to a room; the stream is released on close.
class TestMicCamDialog extends StatefulWidget {
  const TestMicCamDialog({super.key});

  @override
  State<TestMicCamDialog> createState() => _TestMicCamDialogState();
}

class _TestMicCamDialogState extends State<TestMicCamDialog> {
  final RTCVideoRenderer _renderer = RTCVideoRenderer();
  MediaStream? _stream;
  String? _error;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _renderer.initialize();
      final stream =
          await navigator.mediaDevices.getUserMedia(<String, dynamic>{
        'audio': true,
        'video': true,
      });
      if (_disposed) {
        await _releaseStream(stream);
        return;
      }
      _stream = stream;
      _renderer.srcObject = stream;
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'Allow camera and microphone access to preview.');
      }
    }
  }

  Future<void> _releaseStream(MediaStream stream) async {
    for (final track in stream.getTracks()) {
      await track.stop();
    }
    await stream.dispose();
  }

  @override
  void dispose() {
    _disposed = true;
    final stream = _stream;
    _stream = null;
    _renderer.srcObject = null;
    if (stream != null) {
      unawaited(_releaseStream(stream));
    }
    unawaited(_renderer.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _stream != null;
    return AlertDialog(
      title: const Text('Test Mic & Cam'),
      content: SizedBox(
        width: 360,
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ColoredBox(
              color: const Color(0xFF0B0D14),
              child: Center(
                child: _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(_error!, textAlign: TextAlign.center),
                      )
                    : ready
                        ? RTCVideoView(
                            _renderer,
                            mirror: true,
                            objectFit: RTCVideoViewObjectFit
                                .RTCVideoViewObjectFitCover,
                          )
                        : const CircularProgressIndicator(),
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
