import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/core/theme.dart';

void main() {
  test('Neon Noir uses the MIXVY logo palette', () {
    expect(VelvetNoir.surface, const Color(0xFF0B0D14));
    expect(VelvetNoir.primary, const Color(0xFF00E5FF));
    expect(VelvetNoir.neonViolet, const Color(0xFF7B61FF));
    expect(VelvetNoir.secondary, const Color(0xFFFF2E93));
    expect(VelvetNoir.onSurface, const Color(0xFFF8FAFC));
    expect(VelvetNoir.liveGlow, const Color(0xFF22C55E));
  });
}
