import 'encrypted_blob.dart';
import 'tier.dart';

enum EntryKind {
  login,
  creditCard,
  identity,
  sshKey,
  secureNote,
  folder;

  String get label => switch (this) {
        EntryKind.login => 'Login',
        EntryKind.creditCard => 'Credit Card',
        EntryKind.identity => 'Identity',
        EntryKind.sshKey => 'SSH Key',
        EntryKind.secureNote => 'Secure Note',
        EntryKind.folder => 'Folder',
      };

  static EntryKind fromString(String s) => switch (s) {
        'login' => EntryKind.login,
        'credit_card' || 'creditCard' => EntryKind.creditCard,
        'identity' => EntryKind.identity,
        'ssh_key' || 'sshKey' => EntryKind.sshKey,
        'secure_note' || 'secureNote' => EntryKind.secureNote,
        'folder' => EntryKind.folder,
        _ => EntryKind.login,
      };
}

enum CustomFieldType {
  text,
  hidden,
  boolean;

  static CustomFieldType fromString(String s) => switch (s) {
        'text' => CustomFieldType.text,
        'hidden' => CustomFieldType.hidden,
        'boolean' => CustomFieldType.boolean,
        _ => CustomFieldType.text,
      };
}

class CustomField {
  final String id;
  final String label;
  final CustomFieldType kind;
  final dynamic value;

  const CustomField({
    required this.id,
    required this.label,
    required this.kind,
    required this.value,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'kind': kind.name,
        'value': value,
      };

  factory CustomField.fromJson(Map<String, dynamic> json) => CustomField(
        id: json['id'] as String,
        label: json['label'] as String,
        kind: CustomFieldType.fromString(json['kind'] as String),
        value: json['value'],
      );
}

enum TotpKind {
  totp,
  steam,
  yandex,
  motp;

  static TotpKind fromString(String s) => switch (s) {
        'totp' => TotpKind.totp,
        'steam' => TotpKind.steam,
        'yandex' => TotpKind.yandex,
        'motp' => TotpKind.motp,
        _ => TotpKind.totp,
      };
}

class TotpConfigData {
  final TotpKind kind;
  final int digits;
  final int period;
  final String algorithm;
  final bool pinRequired;

  const TotpConfigData({
    this.kind = TotpKind.totp,
    this.digits = 6,
    this.period = 30,
    this.algorithm = 'SHA1',
    this.pinRequired = false,
  });

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        'digits': digits,
        'period': period,
        'algorithm': algorithm,
        'pin_required': pinRequired,
      };

  factory TotpConfigData.fromJson(Map<String, dynamic> json) => TotpConfigData(
        kind: TotpKind.fromString(json['kind'] as String),
        digits: (json['digits'] as num).toInt(),
        period: (json['period'] as num).toInt(),
        algorithm: json['algorithm'] as String? ?? 'SHA1',
        pinRequired: json['pin_required'] as bool? ?? false,
      );
}

class HistoryRecord {
  final String id;
  final int timestamp;
  final String field;
  final HistoryValue oldValue;
  final HistoryValue newValue;

  const HistoryRecord({
    required this.id,
    required this.timestamp,
    required this.field,
    required this.oldValue,
    required this.newValue,
  });
}

enum HistoryValue {
  plain,
  redacted,
  none;

  static HistoryValue fromString(String s) => switch (s) {
        'Plain' || 'plain' => HistoryValue.plain,
        'Redacted' || 'redacted' => HistoryValue.redacted,
        'None' || 'none' => HistoryValue.none,
        _ => HistoryValue.none,
      };
}

class Attachment {
  final String id;
  final String filename;
  final String mimeType;
  final int size;
  final EncryptedBlob? data;
  final String? localPath;

  const Attachment({
    required this.id,
    required this.filename,
    required this.mimeType,
    required this.size,
    this.data,
    this.localPath,
  });

  Attachment copyWith({String? localPath, EncryptedBlob? data, String? filename, int? size}) => Attachment(
    id: id,
    filename: filename ?? this.filename,
    mimeType: mimeType,
    size: size ?? this.size,
    data: data ?? this.data,
    localPath: localPath ?? this.localPath,
  );

  Map<String, dynamic> toJson() => {
        'id': id,
        'filename': filename,
        'mime_type': mimeType,
        'size': size,
        if (data != null) 'data': data!.toJson(),
        if (localPath != null) 'local_path': localPath,
      };

  factory Attachment.fromJson(Map<String, dynamic> json) => Attachment(
        id: json['id'] as String,
        filename: json['filename'] as String,
        mimeType: json['mime_type'] as String,
        size: (json['size'] as num).toInt(),
        data: json['data'] != null ? EncryptedBlob.fromJson(json['data'] as Map<String, dynamic>) : null,
        localPath: json['local_path'] as String?,
      );
}

class Entry {
  final String id;
  final Tier tier;
  final EntryKind entryKind;
  final String title;
  final String username;
  final EncryptedBlob password;
  final String url;
  final String? emoji;
  final String? bgColor;
  final String? iconUrl;
  final String? folderId;
  final EncryptedBlob? totpSecret;
  final TotpConfigData? totpConfig;
  final String? notes;
  final List<String> tags;
  final List<CustomField> customFields;
  final List<Attachment> attachments;
  final bool favorite;
  final int createdAt;
  final int updatedAt;
  final int passwordChangedAt;
  final int? expiryDays;
  final int? breachCheckedAt;
  final bool? breachStatus;
  final int? deletedAt;
  final List<HistoryRecord> history;

  /// Never surfaced as a visible label anywhere in the UI — that would
  /// defeat the point. Only used internally to decide what survives a
  /// duress trigger and what gets bundled into the separately-stored
  /// decoy vault (see DecoyVaultSync). The person marks this in a
  /// low-key spot in the entry editor, not a prominent badge.
  final bool isDecoy;

  const Entry({
    required this.id,
    required this.tier,
    this.entryKind = EntryKind.login,
    this.title = '',
    this.username = '',
    required this.password,
    this.url = '',
    this.emoji,
    this.bgColor,
    this.iconUrl,
    this.folderId,
    this.totpSecret,
    this.totpConfig,
    this.notes,
    this.tags = const [],
    this.customFields = const [],
    this.attachments = const [],
    this.favorite = false,
    required this.createdAt,
    required this.updatedAt,
    this.passwordChangedAt = 0,
    this.expiryDays,
    this.breachCheckedAt,
    this.breachStatus,
    this.deletedAt,
    this.history = const [],
    this.isDecoy = false,
  });

  bool get hasTotp => totpSecret != null;

  Entry copyWith({
    String? id,
    Tier? tier,
    EntryKind? entryKind,
    String? title,
    String? username,
    EncryptedBlob? password,
    String? url,
    String? emoji,
    String? bgColor,
    String? iconUrl,
    String? folderId,
    EncryptedBlob? totpSecret,
    TotpConfigData? totpConfig,
    String? notes,
    List<String>? tags,
    List<CustomField>? customFields,
    List<Attachment>? attachments,
    bool? favorite,
    int? createdAt,
    int? updatedAt,
    int? passwordChangedAt,
    int? expiryDays,
    int? breachCheckedAt,
    bool? breachStatus,
    int? deletedAt,
    List<HistoryRecord>? history,
    bool? isDecoy,
  }) => Entry(
    id: id ?? this.id,
    tier: tier ?? this.tier,
    entryKind: entryKind ?? this.entryKind,
    title: title ?? this.title,
    username: username ?? this.username,
    password: password ?? this.password,
    url: url ?? this.url,
    emoji: emoji ?? this.emoji,
    bgColor: bgColor ?? this.bgColor,
    iconUrl: iconUrl ?? this.iconUrl,
    folderId: folderId ?? this.folderId,
    totpSecret: totpSecret ?? this.totpSecret,
    totpConfig: totpConfig ?? this.totpConfig,
    notes: notes ?? this.notes,
    tags: tags ?? this.tags,
    customFields: customFields ?? this.customFields,
    attachments: attachments ?? this.attachments,
    favorite: favorite ?? this.favorite,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    passwordChangedAt: passwordChangedAt ?? this.passwordChangedAt,
    expiryDays: expiryDays ?? this.expiryDays,
    breachCheckedAt: breachCheckedAt ?? this.breachCheckedAt,
    breachStatus: breachStatus ?? this.breachStatus,
    deletedAt: deletedAt ?? this.deletedAt,
    history: history ?? this.history,
    isDecoy: isDecoy ?? this.isDecoy,
  );

  Map<String, dynamic> toJson() => {
        'id': id,
        'tier': tier.value,
        'entry_kind': entryKind.name,
        'title': title,
        'username': username,
        'password': password.toJson(),
        'url': url,
        'emoji': emoji,
        'bg_color': bgColor,
        'icon_url': iconUrl,
        'folder_id': folderId,
        'totp_secret': totpSecret?.toJson(),
        'totp_config': totpConfig?.toJson(),
        'notes': notes,
        'tags': tags,
        'custom_fields': customFields.map((f) => f.toJson()).toList(),
        'attachments': attachments.map((a) => a.toJson()).toList(),
        'favorite': favorite,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'password_changed_at': passwordChangedAt,
        'expiry_days': expiryDays,
        'breach_checked_at': breachCheckedAt,
        'breach_status': breachStatus,
        'deleted_at': deletedAt,
        'is_decoy': isDecoy,
      };

  factory Entry.fromJson(Map<String, dynamic> json) => Entry(
        id: json['id'] as String,
        tier: Tier.fromValue(json['tier'] as int),
        entryKind: EntryKind.fromString(json['entry_kind'] as String? ?? 'login'),
        title: json['title'] as String? ?? '',
        username: json['username'] as String? ?? '',
        password: EncryptedBlob.fromJson(json['password'] as Map<String, dynamic>),
        url: json['url'] as String? ?? '',
        emoji: json['emoji'] as String?,
        bgColor: json['bg_color'] as String?,
        iconUrl: json['icon_url'] as String?,
        folderId: json['folder_id'] as String?,
        totpSecret: json['totp_secret'] != null
            ? EncryptedBlob.fromJson(json['totp_secret'] as Map<String, dynamic>)
            : null,
        totpConfig: json['totp_config'] != null
            ? TotpConfigData.fromJson(json['totp_config'] as Map<String, dynamic>)
            : null,
        notes: json['notes'] as String?,
        tags: (json['tags'] as List<dynamic>?)?.cast<String>() ?? [],
        customFields: (json['custom_fields'] as List<dynamic>?)
                ?.map((f) => CustomField.fromJson(f as Map<String, dynamic>))
                .toList() ??
            [],
        attachments: (json['attachments'] as List<dynamic>?)
                ?.map((a) => Attachment.fromJson(a as Map<String, dynamic>))
                .toList() ??
            [],
        favorite: json['favorite'] as bool? ?? false,
        createdAt: (json['created_at'] as num).toInt(),
        updatedAt: (json['updated_at'] as num).toInt(),
        passwordChangedAt: (json['password_changed_at'] as num?)?.toInt() ?? 0,
        expiryDays: (json['expiry_days'] as num?)?.toInt(),
        breachCheckedAt: (json['breach_checked_at'] as num?)?.toInt(),
        breachStatus: json['breach_status'] as bool?,
        deletedAt: (json['deleted_at'] as num?)?.toInt(),
        isDecoy: json['is_decoy'] as bool? ?? false,
      );
}

class EntrySummary {
  final String id;
  final Tier tier;
  final EntryKind entryKind;
  final String? folderId;
  final String title;
  final String username;
  final String url;
  final String? emoji;
  final String? bgColor;
  final String? iconUrl;
  final String? notes;
  final bool hasTotp;
  final List<String> tags;
  final bool favorite;
  final int updatedAt;
  final int passwordAgeDays;
  final int? daysUntilExpiry;
  final bool? breachStatus;
  final int customFieldCount;
  final int attachmentCount;

  const EntrySummary({
    required this.id,
    required this.tier,
    this.entryKind = EntryKind.login,
    this.folderId,
    required this.title,
    required this.username,
    this.url = '',
    this.emoji,
    this.bgColor,
    this.iconUrl,
    this.notes,
    this.hasTotp = false,
    this.tags = const [],
    this.favorite = false,
    required this.updatedAt,
    this.passwordAgeDays = 0,
    this.daysUntilExpiry,
    this.breachStatus,
    this.customFieldCount = 0,
    this.attachmentCount = 0,
  });

  factory EntrySummary.fromJson(Map<String, dynamic> json) => EntrySummary(
        id: json['id'] as String,
        tier: Tier.fromValue(json['tier'] as int),
        entryKind: EntryKind.fromString(json['entry_kind'] as String? ?? 'login'),
        folderId: json['folder_id'] as String?,
        title: json['title'] as String? ?? '',
        username: json['username'] as String? ?? '',
        url: json['url'] as String? ?? '',
        emoji: json['emoji'] as String?,
        bgColor: json['bg_color'] as String?,
        iconUrl: json['icon_url'] as String?,
        notes: json['notes'] as String?,
        hasTotp: json['has_totp'] as bool? ?? false,
        tags: (json['tags'] as List<dynamic>?)?.cast<String>() ?? [],
        favorite: json['favorite'] as bool? ?? false,
        updatedAt: (json['updated_at'] as num).toInt(),
        passwordAgeDays: (json['password_age_days'] as num?)?.toInt() ?? 0,
        daysUntilExpiry: (json['days_until_expiry'] as num?)?.toInt(),
        breachStatus: json['breach_status'] as bool?,
        customFieldCount: (json['custom_field_count'] as num?)?.toInt() ?? 0,
        attachmentCount: (json['attachment_count'] as num?)?.toInt() ?? 0,
      );
}
