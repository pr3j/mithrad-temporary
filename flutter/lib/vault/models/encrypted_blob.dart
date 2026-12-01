class EncryptedBlob {
  final List<int> nonce;
  final List<int> ciphertext;

  const EncryptedBlob({required this.nonce, required this.ciphertext});

  Map<String, dynamic> toJson() => {
        'nonce': nonce,
        'ciphertext': ciphertext,
      };

  factory EncryptedBlob.fromJson(Map<String, dynamic> json) => EncryptedBlob(
        nonce: List<int>.from(json['nonce'] as List),
        ciphertext: List<int>.from(json['ciphertext'] as List),
      );
}
