enum Tier {
  low(1),
  mid(2),
  high(3);

  final int value;
  const Tier(this.value);

  int get tierIndex => value - 1;

  static Tier fromValue(int v) => switch (v) {
        1 => Tier.low,
        2 => Tier.mid,
        3 => Tier.high,
        _ => Tier.low,
      };

  String get label => switch (this) {
        Tier.low => 'Low',
        Tier.mid => 'Mid',
        Tier.high => 'High',
      };
}

class TierConfig {
  final List<int> salt;
  final String unlockHint;

  const TierConfig({required this.salt, required this.unlockHint});

  Map<String, dynamic> toJson() => {
        'salt': salt,
        'unlock_hint': unlockHint,
      };

  factory TierConfig.fromJson(Map<String, dynamic> json) => TierConfig(
        salt: List<int>.from(json['salt'] as List),
        unlockHint: json['unlock_hint'] as String,
      );
}
