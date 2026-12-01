abstract class CryptoService {
  Future<List<int>> deriveKey({
    required String password,
    required List<int> salt,
    int outputLength = 32,
  });

  Future<Map<String, List<int>>> encrypt({
    required List<int> key,
    required List<int> plaintext,
    List<int>? aad,
  });

  Future<List<int>> decrypt({
    required List<int> key,
    required List<int> nonce,
    required List<int> ciphertext,
    List<int>? aad,
  });

  Future<List<int>> sha256(List<int> data);

  Future<List<int>> hmacSha256({required List<int> key, required List<int> data});

  List<int> generateSalt({int length = 32});

  List<int> generateNonce();

  String generateUuid();

  String generatePassword({
    int length = 24,
    bool uppercase = true,
    bool lowercase = true,
    bool digits = true,
    bool symbols = true,
    bool excludeAmbiguous = false,
  });

  List<String> generateDiceware({int wordCount = 6});

  String generatePin({int length = 6});

  String generatePronounceable({int length = 16});

  String generateAppleStyle({int groups = 4});

  Future<String> totpCode({
    required List<int> secret,
    int digits = 6,
    int period = 30,
    String algorithm = 'SHA1',
  });

  Future<bool> verifyVaultHash({
    required List<int> vaultBytes,
    required List<int> expectedHash,
  });

  Future<List<int>> hashForVault(List<int> vaultBytes);

  /// Deterministic 5-word fingerprint phrase derived from the master key material.
  /// Matches the same algorithm as the main project.
  Future<String> fingerprintPhrase({required List<int> keyMaterial});
}
