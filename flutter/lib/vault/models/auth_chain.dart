enum StepKind {
  password,
  totp;

  static StepKind fromString(String s) => switch (s) {
        'password' => StepKind.password,
        'totp' => StepKind.totp,
        // 'passkey'/'security_key' covers vaults created before that
        // step kind was removed (see AuthProvider's doc comment) --
        // falls back to 'password' rather than throwing on old data.
        // Those old steps were created with an empty hash/salt, so
        // they'll correctly always reject until reconfigured, not
        // silently pass.
        _ => StepKind.password,
      };
}

class AuthStep {
  final StepKind kind;
  final String question;
  final String hash;
  final String saltHex;

  const AuthStep({
    required this.kind,
    required this.question,
    required this.hash,
    required this.saltHex,
  });

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        'question': question,
        'hash': hash,
        'salt_hex': saltHex,
      };

  factory AuthStep.fromJson(Map<String, dynamic> json) => AuthStep(
        kind: StepKind.fromString(json['kind'] as String),
        question: json['question'] as String? ?? '',
        hash: json['hash'] as String,
        saltHex: json['salt_hex'] as String,
      );
}

class AuthChain {
  final List<AuthStep> steps;

  const AuthChain({this.steps = const []});

  Map<String, dynamic> toJson() => {
        'steps': steps.map((s) => s.toJson()).toList(),
      };

  factory AuthChain.fromJson(Map<String, dynamic> json) => AuthChain(
        steps: (json['steps'] as List<dynamic>?)
                ?.map((s) => AuthStep.fromJson(s as Map<String, dynamic>))
                .toList() ??
            [],
      );
}

class EmergencyBlob {
  final Map<String, dynamic> encMasterKey;
  final String recoveryKeyHash;
  final String recoveryKeySalt;
  final int threshold;
  final int total;

  const EmergencyBlob({
    required this.encMasterKey,
    required this.recoveryKeyHash,
    required this.recoveryKeySalt,
    required this.threshold,
    required this.total,
  });

  Map<String, dynamic> toJson() => {
        'enc_master_key': encMasterKey,
        'recovery_key_hash': recoveryKeyHash,
        'recovery_key_salt': recoveryKeySalt,
        'threshold': threshold,
        'total': total,
      };

  factory EmergencyBlob.fromJson(Map<String, dynamic> json) => EmergencyBlob(
        encMasterKey: json['enc_master_key'] as Map<String, dynamic>,
        recoveryKeyHash: json['recovery_key_hash'] as String,
        recoveryKeySalt: json['recovery_key_salt'] as String,
        threshold: (json['threshold'] as num).toInt(),
        total: (json['total'] as num).toInt(),
      );
}

class StepInfo {
  final int index;
  final StepKind kind;
  final String question;

  const StepInfo({required this.index, required this.kind, required this.question});
}
