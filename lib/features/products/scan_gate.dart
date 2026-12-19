/// A stationary label must never count as several physical items.
/// Different labels can continue automatically; an identical label needs rearming.
class ScanGate {
  String? last;
  bool busy = false;
  bool accept(String code) {
    if (busy || code.isEmpty || code == last) return false;
    last = code;
    busy = true;
    return true;
  }

  void complete() => busy = false;
  void rearm() {
    if (!busy) last = null;
  }
}
