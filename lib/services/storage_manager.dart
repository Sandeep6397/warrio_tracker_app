import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_preferences.dart';
import '../repositories/local_product_repository.dart';
import '../repositories/product_repository.dart';
import '../utils/warranty_types.dart';
import 'local_image_service.dart';
import 'passphrase_storage_service.dart';

/// Offline-only storage entry point.
///
/// Owns the local repositories (SharedPreferences for data, app documents
/// directory for images) and exposes them to the rest of the app. Data is
/// partitioned per signed-in Google account so one account never sees
/// another account's warranties on a shared device.
class StorageManager extends ChangeNotifier {
  /// Partition used by app versions before per-account storage. Its data is
  /// unclaimed until an account confirms it owns it.
  static const String localUserId = 'local_user';

  /// Empty partition used while no account is signed in.
  static const String signedOutUserId = 'signed_out';

  static const String _activeAccountKey = 'active_account_id';
  static const String _legacyResolvedKey = 'legacy_data_resolved';

  final SharedPreferences _prefs;
  final LocalProductRepository _productRepo;
  final LocalImageService _imageService = LocalImageService();
  String _userId;

  StorageManager(this._prefs)
    : _productRepo = LocalProductRepository(_prefs),
      _userId = _prefs.getString(_activeAccountKey) ?? signedOutUserId {
    PassphraseStorageService.scope = _userId;
  }

  /// Storage partition id of the active account.
  String get userId => _userId;

  bool get isInitialized => true;

  ProductRepository get productRepo => _productRepo;

  LocalImageService get imageService => _imageService;

  static String accountIdFor(String email) =>
      'acct_${email.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}';

  /// Switches all reads/writes to [email]'s partition.
  Future<void> activateAccount(String email) async {
    _userId = accountIdFor(email);
    PassphraseStorageService.scope = _userId;
    await _prefs.setString(_activeAccountKey, _userId);
    notifyListeners();
  }

  /// Switches to an empty partition after sign-out.
  Future<void> deactivateAccount() async {
    _userId = signedOutUserId;
    PassphraseStorageService.scope = _userId;
    await _prefs.remove(_activeAccountKey);
    notifyListeners();
  }

  /// Number of products left in the pre-per-account partition that no
  /// account has claimed yet (0 when there's nothing to claim).
  int get unclaimedLegacyProductCount {
    if (_prefs.getBool(_legacyResolvedKey) ?? false) return 0;
    final json = _prefs.getString('products_$localUserId');
    if (json == null || json.isEmpty) return 0;
    try {
      return (jsonDecode(json) as List).length;
    } catch (_) {
      return 0;
    }
  }

  /// Moves the legacy on-device data (products, preferences, profile and
  /// remembered backup passphrase) into the active account's partition.
  Future<void> claimLegacyData() async {
    final target = _userId;
    if (target == signedOutUserId || target == localUserId) return;

    Future<void> move(
      String prefix, {
      String Function(String)? transform,
    }) async {
      final from = '$prefix$localUserId';
      final to = '$prefix$target';
      final value = _prefs.getString(from);
      if (value == null) return;
      if (_prefs.getString(to) == null) {
        await _prefs.setString(to, transform?.call(value) ?? value);
      }
      await _prefs.remove(from);
    }

    await move(
      'products_',
      transform: (json) {
        final list = (jsonDecode(json) as List)
            .map((e) => {...(e as Map<String, dynamic>), 'userId': target})
            .toList();
        return jsonEncode(list);
      },
    );
    await move('user_preferences_');
    await move('profile_first_name_');
    await move('profile_last_name_');
    await move('profile_photo_path_');
    await PassphraseStorageService.migrateLegacyTo(target);
    await _prefs.setBool(_legacyResolvedKey, true);
    notifyListeners();
  }

  String get _preferencesKey => 'user_preferences_$_userId';

  /// Load notification/app preferences stored on the device.
  UserPreferences loadPreferences() {
    final json = _prefs.getString(_preferencesKey);
    if (json == null || json.isEmpty) return UserPreferences();
    try {
      return UserPreferences.fromJson(jsonDecode(json) as Map<String, dynamic>);
    } catch (_) {
      return UserPreferences();
    }
  }

  Future<void> savePreferences(UserPreferences preferences) async {
    await _prefs.setString(_preferencesKey, jsonEncode(preferences.toJson()));
    notifyListeners();
  }

  // --- Profile (display name + local photo) ---
  // The email identity itself always comes from the signed-in Google
  // account; only the editable display name and photo are stored here.
  String get _firstNameKey => 'profile_first_name_$_userId';
  String get _lastNameKey => 'profile_last_name_$_userId';
  String get _profilePhotoPathKey => 'profile_photo_path_$_userId';
  String get _googlePhotoUrlKey => 'profile_google_photo_url_$_userId';

  String? get profileFirstName => _prefs.getString(_firstNameKey);

  String? get profileLastName => _prefs.getString(_lastNameKey);

  String? get profilePhotoPath => _prefs.getString(_profilePhotoPathKey);

  /// The signed-in Google account's own avatar URL, cached at sign-in time
  /// so it's available synchronously (no network/sign-in round trip) as a
  /// fallback wherever the profile photo is shown. Used only when no custom
  /// photo (picked by the user, or restored from a Drive backup) exists.
  String? get googlePhotoUrl => _prefs.getString(_googlePhotoUrlKey);

  Future<void> saveProfileName({
    required String firstName,
    required String lastName,
  }) async {
    await _prefs.setString(_firstNameKey, firstName);
    await _prefs.setString(_lastNameKey, lastName);
    notifyListeners();
  }

  Future<void> saveProfilePhotoPath(String? path) async {
    if (path == null) {
      await _prefs.remove(_profilePhotoPathKey);
    } else {
      await _prefs.setString(_profilePhotoPathKey, path);
    }
    notifyListeners();
  }

  Future<void> saveGooglePhotoUrl(String? url) async {
    if (url == null || url.isEmpty) {
      await _prefs.remove(_googlePhotoUrlKey);
    } else {
      await _prefs.setString(_googlePhotoUrlKey, url);
    }
    notifyListeners();
  }

  // --- In-app notification read state ---
  String get _readNotificationsKey => 'notifications_read_$_userId';

  Set<String> get readNotificationIds =>
      (_prefs.getStringList(_readNotificationsKey) ?? const []).toSet();

  Future<void> saveReadNotificationIds(Set<String> ids) async {
    await _prefs.setStringList(_readNotificationsKey, ids.toList());
    notifyListeners();
  }

  // --- Custom warranty types ---
  // User-defined warranty types (name + icon/color accent) added via the
  // "+ Add new type" dialog, on top of the built-in [kDefaultWarrantyTypes].
  // Persisted per account and included in Google Drive backups so they
  // follow the user across devices/reinstalls instead of disappearing.
  String get _customWarrantyTypesKey => 'custom_warranty_types_$_userId';

  List<CustomWarrantyType> get customWarrantyTypes {
    final raw = _prefs.getStringList(_customWarrantyTypesKey) ?? const [];
    return raw
        .map(_decodeCustomWarrantyType)
        .whereType<CustomWarrantyType>()
        .toList();
  }

  /// Just the names, for screens that only need the text list for their
  /// dropdown/chip pickers.
  List<String> get customWarrantyTypeNames =>
      customWarrantyTypes.map((t) => t.name).toList();

  /// Older backups/builds stored plain names (no icon/color); keep reading
  /// those as a type with the default accent instead of dropping them.
  CustomWarrantyType? _decodeCustomWarrantyType(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final type = CustomWarrantyType.fromJson(decoded);
        return type.name.isEmpty ? null : type;
      }
    } catch (_) {
      // Not JSON - fall through to the legacy plain-string format below.
    }
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : CustomWarrantyType(name: trimmed);
  }

  bool _isKnownWarrantyType(
    String trimmed,
    List<CustomWarrantyType> existingCustom,
  ) {
    final lower = trimmed.toLowerCase();
    return kDefaultWarrantyTypes.any((t) => t.toLowerCase() == lower) ||
        existingCustom.any((t) => t.name.toLowerCase() == lower);
  }

  Future<void> _saveCustomWarrantyTypes(List<CustomWarrantyType> types) async {
    await _prefs.setStringList(
      _customWarrantyTypesKey,
      types.map((t) => jsonEncode(t.toJson())).toList(),
    );
    notifyListeners();
  }

  /// Adds a new custom warranty type, if its name isn't already one of
  /// [kDefaultWarrantyTypes] or a previously added custom type
  /// (case-insensitive). No-ops on a blank or already-known name.
  Future<void> addCustomWarrantyType(
    String type, {
    String icon = kDefaultWarrantyTypeIconKey,
    String color = kDefaultWarrantyTypeColorKey,
  }) async {
    final trimmed = type.trim();
    if (trimmed.isEmpty) return;
    final existing = customWarrantyTypes;
    if (_isKnownWarrantyType(trimmed, existing)) return;
    await _saveCustomWarrantyTypes([
      ...existing,
      CustomWarrantyType(name: trimmed, icon: icon, color: color),
    ]);
  }

  /// Removes a previously added custom warranty type by name
  /// (case-insensitive). No-ops if it isn't found.
  Future<void> removeCustomWarrantyType(String name) async {
    final lower = name.trim().toLowerCase();
    final existing = customWarrantyTypes;
    final filtered = existing
        .where((t) => t.name.toLowerCase() != lower)
        .toList();
    if (filtered.length == existing.length) return;
    await _saveCustomWarrantyTypes(filtered);
  }
}
