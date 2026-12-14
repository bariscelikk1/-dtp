/// Monotonik saat. Testlerde sahte saat verilebilir.
abstract class Clock {
  int ms();
}

class SysClock implements Clock {
  final _sw = Stopwatch()..start();
  @override
  int ms() => _sw.elapsedMilliseconds;
}

class FakeClock implements Clock {
  int t = 0;
  @override
  int ms() => t;
}

/// Uygulama genelinde tek saat.
Clock clock = SysClock();
