import 'dart:convert';
import 'access_policy.dart';
import 'auth_chain.dart';
import 'chaos.dart';
import 'entry.dart';
import 'tier.dart';

class TieredVault {
  final List<List<Entry>> slots;
  final List<Tier> slotMap;
  final List<TierConfig> tierCfg;
  final ChaosEngine chaos;
  final List<int> masterSalt;
  final AuthChain authChain;
  final EmergencyBlob? emergencyBlob;
  final List<int> seedB;
  final AccessPolicy accessPolicy;
  final List<int> passwordSalt;
  final List<int> passwordHash;
  final String chaosSuffix;

  TieredVault({
    required this.slots,
    required this.slotMap,
    required this.tierCfg,
    ChaosEngine? chaos,
    required this.masterSalt,
    this.authChain = const AuthChain(),
    this.emergencyBlob,
    required this.seedB,
    this.accessPolicy = const AccessPolicy(tiers: [
      TierPolicy(),
      TierPolicy(),
      TierPolicy(),
    ]),
    this.passwordSalt = const [],
    this.passwordHash = const [],
    this.chaosSuffix = '',
  }) : chaos = chaos ?? ChaosEngine();

  TieredVault copyWith({
    List<List<Entry>>? slots,
    List<Tier>? slotMap,
    List<TierConfig>? tierCfg,
    ChaosEngine? chaos,
    List<int>? masterSalt,
    AuthChain? authChain,
    EmergencyBlob? emergencyBlob,
    List<int>? seedB,
    AccessPolicy? accessPolicy,
    List<int>? passwordSalt,
    List<int>? passwordHash,
    String? chaosSuffix,
  }) => TieredVault(
        slots: slots ?? this.slots,
        slotMap: slotMap ?? this.slotMap,
        tierCfg: tierCfg ?? this.tierCfg,
        chaos: chaos ?? this.chaos,
        masterSalt: masterSalt ?? this.masterSalt,
        authChain: authChain ?? this.authChain,
        emergencyBlob: emergencyBlob ?? this.emergencyBlob,
        seedB: seedB ?? this.seedB,
        accessPolicy: accessPolicy ?? this.accessPolicy,
        passwordSalt: passwordSalt ?? this.passwordSalt,
        passwordHash: passwordHash ?? this.passwordHash,
        chaosSuffix: chaosSuffix ?? this.chaosSuffix,
      );

  List<Entry> get lowSlot => slots.isNotEmpty ? slots[0] : [];
  List<Entry> get midSlot => slots.length > 1 ? slots[1] : [];
  List<Entry> get highSlot => slots.length > 2 ? slots[2] : [];

  List<Entry> entriesForTier(Tier tier) {
    final idx = tier.tierIndex;
    if (idx >= 0 && idx < slots.length) return slots[idx];
    return [];
  }

      Map<String, dynamic> toJson() => {
        'slots': slots
            .map((slot) => slot.map((e) => e.toJson()).toList())
            .toList(),
        'slot_map': slotMap.map((t) => t.value).toList(),
        'tier_cfg': tierCfg.map((c) => c.toJson()).toList(),
        'chaos': chaos.toJson(),
        'master_salt': masterSalt,
        'auth_chain': authChain.toJson(),
        'emergency_blob': emergencyBlob?.toJson(),
        'seed_b': seedB,
        'access_policy': accessPolicy.toJson(),
        'password_salt': passwordSalt,
        'password_hash': passwordHash,
        'chaos_suffix': chaosSuffix,
      };

  factory TieredVault.fromJson(Map<String, dynamic> json) {
    final slots = (json['slots'] as List<dynamic>)
        .map((slot) => (slot as List<dynamic>)
            .map((e) => Entry.fromJson(e as Map<String, dynamic>))
            .toList())
        .toList();

      return TieredVault(
        slots: slots,
        slotMap: (json['slot_map'] as List<dynamic>)
            .map((v) => Tier.fromValue(v as int))
            .toList(),
        tierCfg: (json['tier_cfg'] as List<dynamic>)
            .map((c) => TierConfig.fromJson(c as Map<String, dynamic>))
            .toList(),
        chaos: json['chaos'] != null
            ? ChaosEngine.fromJson(json['chaos'] as Map<String, dynamic>)
            : ChaosEngine(),
        masterSalt: List<int>.from(json['master_salt'] as List),
        authChain: json['auth_chain'] != null
            ? AuthChain.fromJson(json['auth_chain'] as Map<String, dynamic>)
            : const AuthChain(),
        emergencyBlob: json['emergency_blob'] != null
            ? EmergencyBlob.fromJson(json['emergency_blob'] as Map<String, dynamic>)
            : null,
        seedB: List<int>.from(json['seed_b'] as List),
        accessPolicy: json['access_policy'] != null
            ? AccessPolicy.fromJson(json['access_policy'] as Map<String, dynamic>)
            : const AccessPolicy(tiers: [TierPolicy(), TierPolicy(), TierPolicy()]),
        passwordSalt: json['password_salt'] != null
            ? List<int>.from(json['password_salt'] as List)
            : const [],
        passwordHash: json['password_hash'] != null
            ? List<int>.from(json['password_hash'] as List)
            : const [],
        chaosSuffix: json['chaos_suffix'] as String? ?? '',
      );
  }

  String toJsonString() => jsonEncode(toJson());

  factory TieredVault.fromJsonString(String s) =>
      TieredVault.fromJson(jsonDecode(s) as Map<String, dynamic>);
}
