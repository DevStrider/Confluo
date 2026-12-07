import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../core/widgets/crew_icon.dart';
import '../core/widgets/waves.dart';
import '../state/accounts_controller.dart';

/// First screen when nothing is connected.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.onConnect});

  /// Called when the user wants to connect real accounts.
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Column(
        children: [
          Expanded(
            flex: 6,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(gradient: AppColors.seaGradient),
              child: SafeArea(
                bottom: false,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ConfluoLogo(size: 132),
                        SizedBox(height: 18),
                        Text(
                          'Confluo',
                          style: TextStyle(
                            color: AppColors.white,
                            fontSize: 40,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Every sea, every village. Believe it!',
                          style: TextStyle(color: AppColors.foam, fontSize: 16),
                        ),
                      ],
                    ),
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: AnimatedSea(
                        height: 70,
                        colors: [Color(0x55FFFFFF), Color(0x99EAF7FD), AppColors.white],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: SafeArea(
              top: false,
              // Scrolls on short screens, fills the space on tall ones.
              child: LayoutBuilder(
                builder:
                    (context, constraints) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight - 28),
                        child: IntrinsicHeight(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const _Feature(
                                icon: CrewIcons.shipWheel,
                                text: 'Twitch and Tumblr in one timeline',
                              ),
                              const _Feature(
                                icon: CrewIcons.kunai,
                                text: 'Filter by date, author or account',
                              ),
                              const _Feature(
                                icon: CrewIcons.strawHat,
                                text: 'Your logins stay on the Confluo server',
                              ),
                              const _Feature(
                                icon: CrewIcons.headband,
                                text: 'No shadow clones: every post shows up once',
                              ),
                              const Spacer(),
                              _HeadbandButton(onPressed: onConnect, label: 'Connect my accounts'),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                icon: const CrewIcon(CrewIcons.leafSwirl, size: 20, color: AppColors.deepSea),
                                label: const Text('Try the demo crew'),
                                onPressed: () => context.read<AccountsController>().setDemoMode(true),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Primary button with a thin orange stripe along the bottom, like the
/// cloth of a ninja headband.
class _HeadbandButton extends StatelessWidget {
  const _HeadbandButton({required this.onPressed, required this.label});

  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SizedBox(width: double.infinity, child: FilledButton(onPressed: onPressed, child: Text(label))),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Container(
              height: 4,
              decoration: const BoxDecoration(
                color: AppColors.ninjaOrange,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(14)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.text});

  final CrewIcons icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(color: AppColors.foam, shape: BoxShape.circle),
            child: CrewIcon(icon, size: 20, color: AppColors.sea),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
        ],
      ),
    );
  }
}
