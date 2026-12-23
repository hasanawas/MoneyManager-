import 'package:material_ui/material_ui.dart';

import '../../data/store.dart';
import '../theme.dart';
import 'logo.dart';

/// The person's picture, else their first letter, else the app's wallet.
class Avatar extends StatelessWidget {
  const Avatar(this.store, {super.key, required this.size});

  final MoneyStore store;
  final double size;

  @override
  Widget build(BuildContext context) {
    final photo = store.photo;
    final name = store.ownerName;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: context.shades.accent.horizon,
      ),
      child: photo != null
          ? Image.memory(
              photo,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            )
          : name.isEmpty
          ? WalletSymbol(size: size * .6)
          : ExcludeSemantics(
              child: Text(
                name.characters.first.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: context.shades.accent.soft,
                  fontSize: size * .45,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
    );
  }
}
