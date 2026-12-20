import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LocalStore extends ChangeNotifier {
  LocalStore._();
  static final LocalStore instance = LocalStore._();

  final SupabaseClient _client = Supabase.instance.client;
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  StreamSubscription<AuthState>? _authSubscription;
  Map<String, dynamic>? _ledger;
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _entries = [];
  bool _passwordRecovery = false;

  Future<void> initialize() async {
    _authSubscription = _client.auth.onAuthStateChange.listen((state) async {
      _passwordRecovery = state.event == AuthChangeEvent.passwordRecovery;
      if (!isSignedIn) {
        _ledger = null;
        _members = [];
        _entries = [];
        notifyListeners();
        return;
      }
      if (state.event == AuthChangeEvent.signedIn ||
          state.event == AuthChangeEvent.initialSession ||
          state.event == AuthChangeEvent.userUpdated) {
        try {
          await refreshLedger();
        } catch (_) {}
      }
      notifyListeners();
    }, onError: (_) => notifyListeners());
    if (isSignedIn) await refreshLedger();
  }

  bool get isSignedIn => _client.auth.currentSession != null;
  bool get isPasswordRecovery => _passwordRecovery;
  String get userId => _client.auth.currentUser?.id ?? '';
  String get userName =>
      (_client.auth.currentUser?.userMetadata?['name'] as String?) ??
      (_client.auth.currentUser?.email?.split('@').first ?? '我');

  Future<Map<String, String>?> rememberedCredentials() async {
    final remember = await _secureStorage.read(key: 'remember_password');
    if (remember != 'true') return null;
    final email = await _secureStorage.read(key: 'remembered_email');
    final password = await _secureStorage.read(key: 'remembered_password');
    if (email == null || password == null) return null;
    return {'email': email, 'password': password};
  }

  Future<void> saveRememberedCredentials(
      {required String email, required String password}) async {
    await _secureStorage.write(key: 'remembered_email', value: email.trim());
    await _secureStorage.write(key: 'remembered_password', value: password);
    await _secureStorage.write(key: 'remember_password', value: 'true');
  }

  Future<void> clearRememberedCredentials() async {
    await _secureStorage.delete(key: 'remembered_email');
    await _secureStorage.delete(key: 'remembered_password');
    await _secureStorage.delete(key: 'remember_password');
  }

  Future<void> updateRememberedPassword(String password) async {
    if (await _secureStorage.read(key: 'remember_password') == 'true') {
      await _secureStorage.write(key: 'remembered_password', value: password);
    }
  }

  Map<String, dynamic>? get ledger => _ledger;
  List<Map<String, dynamic>> get members => List.unmodifiable(_members);
  List<Map<String, dynamic>> get entries => List.unmodifiable(_entries);

  Future<bool> register(
      {required String name,
      required String email,
      required String password}) async {
    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'name': name.trim()},
      emailRedirectTo: 'io.supabase.flutter://reset-callback/',
    );
    final signedIn = response.session != null;
    if (signedIn) notifyListeners();
    return signedIn;
  }

  Future<void> signIn({required String email, required String password}) async {
    await _client.auth
        .signInWithPassword(email: email.trim(), password: password);
    await refreshLedger();
    notifyListeners();
  }

  Future<void> requestPasswordReset(String email) async {
    await _client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: 'io.supabase.flutter://reset-callback/',
    );
  }

  Future<void> updatePassword(String password) async {
    await _client.auth.updateUser(UserAttributes(password: password));
    await updateRememberedPassword(password);
    _passwordRecovery = false;
    notifyListeners();
  }

  Future<void> changePassword(
      {required String currentPassword, required String newPassword}) async {
    await _client.auth.updateUser(UserAttributes(
      password: newPassword,
      currentPassword: currentPassword,
    ));
    await updateRememberedPassword(newPassword);
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
    _ledger = null;
    _members = [];
    _entries = [];
    notifyListeners();
  }

  Future<void> refreshLedger() async {
    final response = await _client.rpc('get_my_couple_ledger');
    if (response == null) {
      _ledger = null;
      _members = [];
      _entries = [];
      return;
    }
    final data = Map<String, dynamic>.from(response as Map);
    _ledger = data['ledger'] == null
        ? null
        : Map<String, dynamic>.from(data['ledger'] as Map);
    _members = (data['members'] as List? ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    if (_ledger == null) {
      _entries = [];
      return;
    }
    final rows = await _client
        .from('couple_entries')
        .select()
        .eq('ledger_id', _ledger!['id'])
        .order('date', ascending: false)
        .order('created_at', ascending: false);
    _entries = List<Map<String, dynamic>>.from(rows);
  }

  Future<void> createLedger(String name) async {
    await _client
        .rpc('create_couple_ledger', params: {'ledger_name': name.trim()});
    await refreshLedger();
    notifyListeners();
  }

  Future<void> renameLedger(String name) async {
    final ledgerId = _ledger?['id'];
    final trimmedName = name.trim();
    if (ledgerId == null) throw StateError('请先创建或加入账本。');
    if (trimmedName.isEmpty || trimmedName.length > 40) {
      throw StateError('账本名称需要为 1 到 40 个字符。');
    }
    await _client.rpc('rename_couple_ledger', params: {
      'p_ledger_id': ledgerId,
      'p_ledger_name': trimmedName,
    });
    await refreshLedger();
    notifyListeners();
  }

  Future<void> joinLedger(String inviteCode) async {
    await _client
        .rpc('join_couple_ledger', params: {'invite': inviteCode.trim()});
    await refreshLedger();
    notifyListeners();
  }

  Future<void> saveEntry({
    String? id,
    required String type,
    required String title,
    required int amount,
    required String category,
    required String payerId,
    required String date,
    required String note,
  }) async {
    final ledgerId = _ledger?['id'];
    if (ledgerId == null) throw StateError('请先创建或加入情侣账本。');
    final values = <String, dynamic>{
      'ledger_id': ledgerId,
      'type': type,
      'title': title,
      'amount': amount,
      'category': category,
      'payer_id': payerId,
      'date': date,
      'note': note,
    };
    final response = id == null
        ? await _client.from('couple_entries').insert(values).select().single()
        : await _client
            .from('couple_entries')
            .update(values)
            .eq('id', id)
            .select()
            .single();
    _applyEntry(Map<String, dynamic>.from(response as Map));
  }

  Future<void> deleteEntry(String id) async {
    final response = await _client
        .from('couple_entries')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id)
        .select()
        .single();
    _applyEntry(Map<String, dynamic>.from(response as Map));
  }

  Future<void> restoreEntry(String id) async {
    final response = await _client
        .from('couple_entries')
        .update({'deleted_at': null})
        .eq('id', id)
        .select()
        .single();
    _applyEntry(Map<String, dynamic>.from(response as Map));
  }

  void _applyEntry(Map<String, dynamic> entry) {
    final index = _entries.indexWhere((item) => item['id'] == entry['id']);
    if (index == -1) {
      _entries.add(entry);
    } else {
      _entries[index] = entry;
    }
    _entries.sort((a, b) {
      final byDate = (b['date'] as String).compareTo(a['date'] as String);
      if (byDate != 0) return byDate;
      final aCreated = a['created_at'] as String? ?? '';
      final bCreated = b['created_at'] as String? ?? '';
      return bCreated.compareTo(aCreated);
    });
    notifyListeners();
  }

  Future<List<Map<String, dynamic>>> auditFor(String entryId) async {
    final rows = await _client
        .from('couple_audit_log')
        .select()
        .eq('entry_id', entryId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
