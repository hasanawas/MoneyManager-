import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/wasm.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/store.dart';
import 'preview/sample.dart';
import 'ui/theme.dart';

/// The app in a web page, to look around in. It holds made-up data in memory
/// and forgets everything when the page is closed.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sqlite = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3mc.wasm'));
  sqlite.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
  final store = MoneyStore(MoneyDatabase.over(sqlite.openInMemory()));
  addSampleData(store);
  runApp(Preview(store: store));
}

class Preview extends StatelessWidget {
  const Preview({super.key, required this.store});

  final MoneyStore store;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xFFDCE3EA),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: Brand.mint,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: const Text(
              'Preview with made-up data. Nothing you type is saved.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Figtree',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Brand.midnight,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: LayoutBuilder(
                  builder: (context, box) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(size: box.biggest),
                    child: ClipRect(child: WalletWiseApp(store: store)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
