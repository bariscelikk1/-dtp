#!/bin/sh
(while true; do adb shell pm grant edu.ytu.cdtp.cdtp_eval android.permission.CAMERA 2>/dev/null; sleep 1; done) &
P=$!
flutter drive --profile --driver=test_driver/drive.dart --target=integration_test/ekran_test.dart -d emulator-5554
R=$?
kill $P
exit $R
