#!/bin/sh
(while true; do adb shell pm grant edu.ytu.cdtp.cdtp_eval android.permission.CAMERA 2>/dev/null; for f in v.mp4 log.csv; do adb pull /sdcard/Android/data/edu.ytu.cdtp.cdtp_eval/files/$f shots/$f >/dev/null 2>&1; done; sleep 2; done) &
P=$!
R=0
for T in kumanda_test ekran_test; do
flutter drive --profile --driver=test_driver/drive.dart --target=integration_test/$T.dart -d emulator-5554 || R=1
done
kill $P
exit $R
