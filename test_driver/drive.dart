import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() => integrationDriver(
      onScreenshot: (name, bytes, [args]) async {
        final f = await File('shots/$name.png').create(recursive: true);
        f.writeAsBytesSync(bytes);
        return true;
      },
    );
