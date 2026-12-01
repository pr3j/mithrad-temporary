class TimeWindow {
  final int startMinute;
  final int endMinute;

  const TimeWindow({required this.startMinute, required this.endMinute});

  Map<String, dynamic> toJson() => {
        'start_minute': startMinute,
        'end_minute': endMinute,
      };

  factory TimeWindow.fromJson(Map<String, dynamic> json) => TimeWindow(
        startMinute: (json['start_minute'] as num).toInt(),
        endMinute: (json['end_minute'] as num).toInt(),
      );
}

class TierPolicy {
  final TimeWindow? timeWindow;
  final String? pinHash;
  final String? pinSalt;
  final bool travelHidden;

  /// Once a correct PIN is entered for this tier, stay unlocked for the
  /// rest of the current vault session (until the vault itself locks)
  /// instead of asking again on every entry open. Persisted as a user
  /// preference -- it's a UX setting, not a secret, unlike pinHash/pinSalt.
  final bool rememberForSession;

  const TierPolicy({
    this.timeWindow,
    this.pinHash,
    this.pinSalt,
    this.travelHidden = false,
    this.rememberForSession = false,
  });

  /// [clearPin] explicitly removes pinHash/pinSalt -- a plain copyWith
  /// can't distinguish "leave unchanged" from "set to null" for nullable
  /// fields, so callers that want to clear the PIN must pass this.
  TierPolicy copyWith({
    TimeWindow? timeWindow,
    bool clearTimeWindow = false,
    String? pinHash,
    String? pinSalt,
    bool clearPin = false,
    bool? travelHidden,
    bool? rememberForSession,
  }) =>
      TierPolicy(
        timeWindow: clearTimeWindow ? null : (timeWindow ?? this.timeWindow),
        pinHash: clearPin ? null : (pinHash ?? this.pinHash),
        pinSalt: clearPin ? null : (pinSalt ?? this.pinSalt),
        travelHidden: travelHidden ?? this.travelHidden,
        rememberForSession: rememberForSession ?? this.rememberForSession,
      );

  Map<String, dynamic> toJson() => {
        'time_window': timeWindow?.toJson(),
        'pin_hash': pinHash,
        'pin_salt': pinSalt,
        'travel_hidden': travelHidden,
        'remember_for_session': rememberForSession,
      };

  factory TierPolicy.fromJson(Map<String, dynamic> json) => TierPolicy(
        timeWindow: json['time_window'] != null
            ? TimeWindow.fromJson(json['time_window'] as Map<String, dynamic>)
            : null,
        pinHash: json['pin_hash'] as String?,
        pinSalt: json['pin_salt'] as String?,
        travelHidden: json['travel_hidden'] as bool? ?? false,
        rememberForSession: json['remember_for_session'] as bool? ?? false,
      );
}

class AccessPolicy {
  final List<TierPolicy> tiers;
  final int? travelModeUntil;

  const AccessPolicy({required this.tiers, this.travelModeUntil});

  /// Returns a new AccessPolicy with the policy at [tierIndex] replaced.
  /// Pads with default TierPolicy()s if [tierIndex] is beyond the current
  /// list length, rather than throwing -- vaults created before a given
  /// tier's policy existed shouldn't crash on first use of a new feature.
  AccessPolicy withTierAt(int tierIndex, TierPolicy policy) {
    final next = List<TierPolicy>.from(tiers);
    while (next.length <= tierIndex) {
      next.add(const TierPolicy());
    }
    next[tierIndex] = policy;
    return AccessPolicy(tiers: next, travelModeUntil: travelModeUntil);
  }

  Map<String, dynamic> toJson() => {
        'tiers': tiers.map((t) => t.toJson()).toList(),
        'travel_mode_until': travelModeUntil,
      };

  factory AccessPolicy.fromJson(Map<String, dynamic> json) => AccessPolicy(
        tiers: (json['tiers'] as List<dynamic>)
            .map((t) => TierPolicy.fromJson(t as Map<String, dynamic>))
            .toList(),
        travelModeUntil: (json['travel_mode_until'] as num?)?.toInt(),
      );
}
