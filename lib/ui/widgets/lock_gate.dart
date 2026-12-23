import 'package:material_ui/material_ui.dart';

import '../../data/google_backup.dart';
import '../../data/phone_lock.dart';
import '../theme.dart';
import 'common.dart';

/// Covers the whole app until the phone's owner unlocks it.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child, this.ask = PhoneLock.ask});

  final Widget child;
  final Future<UnlockResult> Function(String reason) ask;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  /// Long enough to pick a backup file or share an export without locking.
  static const _grace = Duration(seconds: 30);

  late final _google = GoogleBackup(Money.read(context));
  late bool _locked;
  bool _asking = false;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = Money.read(context).lockEnabled;
    PhoneLock.hideFromRecents(_locked);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_locked) _unlock();
      _google.backUpIfDue();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _leftAt ??= DateTime.now();
    if (state != AppLifecycleState.resumed) return;

    final store = Money.read(context)..postDueRecurring();
    _google.backUpIfDue();
    final away = _leftAt == null
        ? Duration.zero
        : DateTime.now().difference(_leftAt!);
    _leftAt = null;
    // A clock set back while away must not keep the app open.
    if (store.lockEnabled && !_asking && (away > _grace || away.isNegative)) {
      setState(() => _locked = true);
      _unlock();
    }
  }

  Future<void> _unlock() async {
    if (_asking) return;
    _asking = true;
    final result = await widget.ask('Unlock Wallet Wise');
    _asking = false;
    if (!mounted) return;
    if (result == UnlockResult.noScreenLock) {
      // Removing the phone's screen lock already took knowing it. Without one
      // there is nothing left to ask for, and staying shut would trap the data.
      Money.read(context).setSetting('lock', '0');
      PhoneLock.hideFromRecents(false);
    }
    if (result != UnlockResult.refused) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ExcludeSemantics(
        excluding: _locked,
        child: ExcludeFocus(
          excluding: _locked,
          child: TickerMode(enabled: !_locked, child: widget.child),
        ),
      ),
      if (_locked)
        Positioned.fill(
          child: Material(
            color: context.shades.accent.base,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: context.shades.accent.horizon,
              ),
              child: SafeArea(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_outline,
                        color: context.shades.accent.soft,
                        size: 48,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Wallet Wise is locked',
                        style: context.text.titleLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: context.shades.accent.strong,
                          foregroundColor: Brand.midnight,
                        ),
                        onPressed: _unlock,
                        child: const Text('Unlock'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
