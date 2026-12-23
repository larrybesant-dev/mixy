import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../presentation/providers/referral_provider.dart';
import '../../shared/widgets/app_page_scaffold.dart';
import '../../shared/widgets/async_state_view.dart';

class ReferralsScreen extends ConsumerWidget {
  const ReferralsScreen({super.key});

  Future<void> _generate(BuildContext context, WidgetRef ref) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await ref.read(referralServiceProvider).generateReferralCode(uid);
      ref.invalidate(referralCodeProvider);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not generate referral code: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(referralCodeProvider);
    final earnings = ref.watch(referralEarningsProvider);
    return AppPageScaffold(
      appBar: AppBar(title: const Text('Referrals')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Invite friends',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Share your MixVy referral code. Referral rewards are tracked separately from wallet transfers.',
          ),
          const SizedBox(height: 20),
          code.when(
            loading: () => const AppBoundedLoadingView(
              fallbackContext: 'your referral code',
              label: 'Loading referral code',
            ),
            error: (error, _) => AppErrorView(
              error: error,
              fallbackContext: 'Referral code unavailable.',
            ),
            data: (value) => Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: value == null
                    ? FilledButton.icon(
                        onPressed: () => _generate(context, ref),
                        icon: const Icon(Icons.qr_code_rounded),
                        label: const Text('Generate referral code'),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SelectableText(
                            value,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => Clipboard.setData(
                                  ClipboardData(text: value),
                                ),
                                icon: const Icon(Icons.copy_rounded),
                                label: const Text('Copy'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => Share.share(
                                  'Join me on MixVy and use my referral code: $value',
                                ),
                                icon: const Icon(Icons.share_rounded),
                                label: const Text('Share'),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          earnings.when(
            data: (value) =>
                Text('Referral earnings: ${value.toStringAsFixed(2)}'),
            loading: () => const SizedBox.shrink(),
            error: (error, stackTrace) =>
                const Text('Referral earnings unavailable.'),
          ),
        ],
      ),
    );
  }
}
