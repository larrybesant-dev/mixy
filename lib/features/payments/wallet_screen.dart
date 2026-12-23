import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme.dart';
import '../../presentation/providers/wallet_provider.dart';
import '../../shared/widgets/app_page_scaffold.dart';
import '../../shared/widgets/async_state_view.dart';

class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallet = ref.watch(walletDetailsProvider);
    return AppPageScaffold(
      appBar: AppBar(title: const Text('Wallet')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Wallet',
            style: GoogleFonts.playfairDisplay(
              color: VelvetNoir.primary,
              fontSize: 28,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text('Your coins and creator earnings in one place.'),
          const SizedBox(height: 20),
          wallet.when(
            loading: () => const AppBoundedLoadingView(
              fallbackContext: 'your wallet',
              label: 'Loading wallet',
            ),
            error: (error, _) => AppErrorView(
              error: error,
              fallbackContext: 'Wallet unavailable.',
            ),
            data: (value) => Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${value.coinBalance} coins',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text('Cash balance: ${value.cashBalance.toStringAsFixed(2)}'),
                    Text(
                      'Room earnings: ${value.roomEarnings.toStringAsFixed(2)}',
                    ),
                    Text(
                      'Referral earnings: ${value.referralEarnings.toStringAsFixed(2)}',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
