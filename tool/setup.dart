// Platform izinlerini ekler. "flutter create" sonrası bir kez çalıştırın:
//   dart run tool/setup.dart
import 'dart:io';

void main() {
  _android();
  _ios();
  stdout.writeln('Tamam. Şimdi: flutter pub get');
}

void _android() {
  final f = File('android/app/src/main/AndroidManifest.xml');
  if (!f.existsSync()) {
    stderr.writeln('AndroidManifest.xml yok. Önce: flutter create . --org edu.ytu.cdtp --platforms android,ios');
    exit(1);
  }
  var s = f.readAsStringSync();
  const perms = [
    '<uses-permission android:name="android.permission.CAMERA" />',
    '<uses-permission android:name="android.permission.INTERNET" />',
    '<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />',
    '<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />',
    '<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />',
    '<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />',
    '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30" />',
    '<uses-feature android:name="android.hardware.bluetooth_le" android:required="false" />',
  ];
  final add = perms.where((p) => !s.contains(p.split(' ')[1])).join('\n    ');
  if (add.isNotEmpty) {
    s = s.replaceFirstMapped(RegExp(r'<manifest[^>]*>'), (m) => '${m[0]}\n    $add');
    f.writeAsStringSync(s);
  }
  stdout.writeln('Android izinleri eklendi.');
}

void _ios() {
  final f = File('ios/Runner/Info.plist');
  if (!f.existsSync()) return;
  var s = f.readAsStringSync();
  const keys = {
    'NSLocalNetworkUsageDescription': 'Robota yerel Wi-Fi üzerinden bağlanıp eğim bilgisini almak ve robotu sürmek için kullanılır.',
    'NSCameraUsageDescription': 'Robotun hareketini ölçmek ve test videosunu kaydetmek için kamera kullanılır.',
    'NSBluetoothAlwaysUsageDescription': 'Robottan şarj ve eğim bilgisini almak için Bluetooth kullanılır.',
    'NSMicrophoneUsageDescription': 'Ses kaydedilmez; yalnızca video kaydı için sistem bu izni isteyebilir.',
  };
  final add = StringBuffer();
  keys.forEach((k, v) {
    if (!s.contains(k)) add.write('\t<key>$k</key>\n\t<string>$v</string>\n');
  });
  if (add.isNotEmpty) {
    s = s.replaceFirst('<dict>', '<dict>\n$add');
    f.writeAsStringSync(s);
  }
  stdout.writeln('iOS izin açıklamaları eklendi.');
}
