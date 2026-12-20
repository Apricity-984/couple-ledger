import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'local_store.dart';
import 'month_calendar.dart';

const _ink = Color(0xFF39343A);
const _peach = Color(0xFFD17F66);
const _paper = Color(0xFFFAF8F5);
const expenseCategories = [
  '餐饮',
  '生鲜',
  '交通',
  '居家',
  '约会',
  '旅行',
  '购物',
  '娱乐',
  '医疗',
  '教育',
  '其他'
];
const incomeCategories = ['工资', '奖金', '兼职', '理财', '礼金', '退款', '其他'];

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (supabaseUrl.isEmpty || supabaseKey.isEmpty) {
    throw StateError('未配置 Supabase。请使用 --dart-define-from-file=.env.json 启动。');
  }
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  await LocalStore.instance.initialize();
  runApp(const CoupleLedgerApp());
}

class CoupleLedgerApp extends StatelessWidget {
  const CoupleLedgerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '两个人的小账本',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: _paper,
          colorScheme: ColorScheme.fromSeed(seedColor: _peach),
          appBarTheme: const AppBarTheme(
            backgroundColor: _paper,
            foregroundColor: _ink,
            elevation: 0,
            scrolledUnderElevation: 0,
            surfaceTintColor: Colors.transparent,
          ),
          filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)))),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: _peach, width: 1.5),
            ),
          ),
        ),
        home: AnimatedBuilder(
          animation: LocalStore.instance,
          builder: (context, _) => LocalStore.instance.isPasswordRecovery
              ? const PasswordRecoveryPage()
              : LocalStore.instance.isSignedIn
                  ? const LedgerGate()
                  : const AuthPage(),
        ),
      );
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _rememberPassword = false;
  bool _obscurePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRememberedCredentials();
  }

  Future<void> _loadRememberedCredentials() async {
    try {
      final saved = await LocalStore.instance.rememberedCredentials();
      if (!mounted || saved == null) return;
      setState(() {
        _email.text = saved['email']!;
        _password.text = saved['password']!;
        _rememberPassword = true;
      });
    } catch (_) {
      // Login still works if secure storage is unavailable on this device.
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_register) {
        final signedIn = await LocalStore.instance.register(
            name: _name.text, email: _email.text, password: _password.text);
        if (!signedIn && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('账号已创建。请查收验证邮件，完成验证后再登录。')));
        }
      } else {
        await LocalStore.instance
            .signIn(email: _email.text, password: _password.text);
      }
      if (LocalStore.instance.isSignedIn) {
        try {
          if (_rememberPassword) {
            await LocalStore.instance.saveRememberedCredentials(
                email: _email.text, password: _password.text);
          } else {
            await LocalStore.instance.clearRememberedCredentials();
          }
        } catch (_) {
          if (mounted) setState(() => _error = '登录成功，但无法在此设备安全保存密码。');
        }
      }
    } on StateError catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = '操作失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = TextEditingController(text: _email.text.trim());
    final formKey = GlobalKey<FormState>();
    final send = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('重置密码'),
              content: Form(
                  key: formKey,
                  child: TextFormField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: '注册邮箱'),
                    validator: (value) => value == null || !value.contains('@')
                        ? '请输入有效邮箱'
                        : null,
                  )),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('取消')),
                FilledButton(
                    onPressed: () {
                      if (formKey.currentState!.validate())
                        Navigator.pop(context, true);
                    },
                    child: const Text('发送邮件'))
              ],
            ));
    if (send != true || !mounted) {
      email.dispose();
      return;
    }
    try {
      await LocalStore.instance.requestPasswordReset(email.text);
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('重置邮件已发送，请查收邮箱。')));
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('发送失败，请检查邮箱和网络后重试。')));
    } finally {
      email.dispose();
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF2E8E1), Color(0xFFFAF8F5), Color(0xFFF4ECE7)],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(builder: (context, constraints) {
              final wide = constraints.maxWidth >= 860;
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                    horizontal: wide ? 36 : 20, vertical: wide ? 32 : 18),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: wide
                        ? Row(
                            children: [
                              Expanded(child: _buildWelcomePanel(compact: false)),
                              const SizedBox(width: 36),
                              Expanded(child: _buildAuthPanel(context)),
                            ],
                          )
                        : Column(
                            children: [
                              _buildWelcomePanel(compact: true),
                              const SizedBox(height: 16),
                              _buildAuthPanel(context),
                            ],
                          ),
                  ),
                ),
              );
            }),
          ),
        ),
      );

  Widget _buildWelcomePanel({required bool compact}) => ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: Container(
          height: compact ? 228 : 500,
          width: double.infinity,
          padding: EdgeInsets.all(compact ? 24 : 38),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF39343A), Color(0xFF5A4D55)],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                  top: -96,
                  right: -100,
                  child: _AuthOrb(size: compact ? 210 : 300)),
              Positioned(
                  bottom: -122,
                  left: compact ? 180 : 250,
                  child: _AuthOrb(size: compact ? 220 : 310)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(13)),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/brand/app_icon.webp',
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const Icon(Icons.favorite_rounded,
                                color: Color(0xFFFFC7B3), size: 20),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text('TWO OF US  /  LEDGER',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            letterSpacing: 1.5,
                            fontWeight: FontWeight.w700)),
                  ]),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        compact ? '把日子过在一起，' : '让共同生活的每一笔，',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: compact ? 25 : 34,
                            height: 1.25,
                            fontWeight: FontWeight.w700),
                      ),
                      Text(
                        compact ? '看钱都花在了哪里？' : '都记得清清楚楚。',
                        style: TextStyle(
                            color: const Color(0xFFFFD4C3),
                            fontSize: compact ? 25 : 34,
                            height: 1.25,
                            fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      const Text('两个人 · 一本账 · 云端同步',
                          style: TextStyle(
                              color: Colors.white70, fontSize: 14)),
                    ],
                  ),
                  if (!compact)
                    Row(children: [
                      const _AuthAvatar(icon: Icons.person_rounded),
                      Transform.translate(
                          offset: const Offset(-8, 0),
                          child: const _AuthAvatar(icon: Icons.favorite_rounded)),
                      const SizedBox(width: 4),
                      const Text('和喜欢的人，一起好好生活',
                          style: TextStyle(color: Colors.white70, fontSize: 13)),
                    ]),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _buildAuthPanel(BuildContext context) => Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
                color: Color(0x180E0906), blurRadius: 28, offset: Offset(0, 12)),
          ],
        ),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_register ? '创建你们的账本' : '欢迎回来',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: _ink, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(_register ? '创建账号，开始共享每一笔日常。' : '登录后继续记录你们的共同生活。',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFF81777C))),
              const SizedBox(height: 22),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                      value: false,
                      icon: Icon(Icons.login_rounded),
                      label: Text('登录')),
                  ButtonSegment(
                      value: true,
                      icon: Icon(Icons.person_add_alt_1_rounded),
                      label: Text('创建账号')),
                ],
                selected: {_register},
                onSelectionChanged: (value) => setState(() {
                  _register = value.first;
                  _error = null;
                }),
              ),
              const SizedBox(height: 22),
              if (_register) ...[
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: '怎么称呼你',
                      prefixIcon: Icon(Icons.person_outline_rounded)),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? '请输入称呼'
                      : null,
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                    labelText: '邮箱地址',
                    prefixIcon: Icon(Icons.alternate_email_rounded)),
                validator: (value) =>
                    value == null || !value.contains('@') ? '请输入有效邮箱' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _obscurePassword,
                autofillHints: _register
                    ? const [AutofillHints.newPassword]
                    : const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: '密码',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                    onPressed: () => setState(
                        () => _obscurePassword = !_obscurePassword),
                    icon: Icon(_obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined),
                  ),
                ),
                validator: (value) =>
                    value == null || value.length < 8 ? '密码至少 8 位' : null,
              ),
              if (!_register) ...[
                const SizedBox(height: 4),
                Row(children: [
                  Checkbox(
                    value: _rememberPassword,
                    onChanged: (value) async {
                      final remember = value ?? false;
                      setState(() => _rememberPassword = remember);
                      if (!remember) {
                        await LocalStore.instance.clearRememberedCredentials();
                      }
                    },
                  ),
                  const Expanded(
                      child: Text('在此设备记住密码',
                          style: TextStyle(fontSize: 12))),
                  TextButton(
                      onPressed: _busy ? null : _forgotPassword,
                      child: const Text('忘记密码？')),
                ]),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: const Color(0xFFFFF0EE),
                        borderRadius: BorderRadius.circular(12)),
                    child: Text(_error!,
                        style: const TextStyle(
                            color: Color(0xFFB33C32), fontSize: 13))),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _busy ? null : _submit,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : Icon(_register
                        ? Icons.arrow_forward_rounded
                        : Icons.lock_open_rounded),
                label: Text(_busy
                    ? '请稍候…'
                    : (_register ? '创建账号' : '安全登录')),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: _ink),
              ),
              const SizedBox(height: 16),
              const Row(children: [
                Icon(Icons.cloud_done_outlined,
                    color: Color(0xFF71947B), size: 16),
                SizedBox(width: 7),
                Expanded(
                    child: Text('登录后账本会在你们之间安全同步',
                        style: TextStyle(
                            color: Color(0xFF81777C), fontSize: 12))),
              ]),
            ],
          ),
        ),
      );
}

class _AuthOrb extends StatelessWidget {
  const _AuthOrb({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withOpacity(0.08), width: 1),
          gradient: RadialGradient(colors: [
            Colors.white.withOpacity(0.08),
            Colors.white.withOpacity(0.01),
          ]),
        ),
      );
}

class _AuthAvatar extends StatelessWidget {
  const _AuthAvatar({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        margin: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFFFD4C3),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF51474E), width: 2),
        ),
        child: Icon(icon, size: 16, color: _ink),
      );
}

class PasswordRecoveryPage extends StatefulWidget {
  const PasswordRecoveryPage({super.key});

  @override
  State<PasswordRecoveryPage> createState() => _PasswordRecoveryPageState();
}

class _PasswordRecoveryPageState extends State<PasswordRecoveryPage> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_password.text.length < 8 || _password.text != _confirm.text) {
      setState(
          () => _error = _password.text.length < 8 ? '密码至少 8 位' : '两次输入的密码不一致');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await LocalStore.instance.updatePassword(_password.text);
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('密码已更新。')));
    } catch (_) {
      setState(() => _error = '更新失败，请重新申请密码重置邮件。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('设置新密码')),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: _password,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: '新密码')),
                    const SizedBox(height: 12),
                    TextField(
                        controller: _confirm,
                        obscureText: true,
                        decoration:
                            const InputDecoration(labelText: '再次输入新密码')),
                    if (_error != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(_error!,
                              style: const TextStyle(color: Colors.red))),
                    const SizedBox(height: 18),
                    FilledButton(
                        onPressed: _busy ? null : _save,
                        child: Text(_busy ? '正在保存…' : '更新密码')),
                  ]),
                ))),
      );
}

class LedgerGate extends StatefulWidget {
  const LedgerGate({super.key});

  @override
  State<LedgerGate> createState() => _LedgerGateState();
}

class _LedgerGateState extends State<LedgerGate> {
  Map<String, dynamic>? _ledger;
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _entries = [];
  final _store = LocalStore.instance;
  bool _loading = true;
  String? _error;
  String _month = DateFormat('yyyy-MM').format(DateTime.now());
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  bool _byDay = true;
  String _filter = 'all';
  String get _userId => _store.userId;

  @override
  void initState() {
    super.initState();
    _ledger = _store.ledger;
    _members = _store.members;
    _entries = _store.entries;
    _loading = _ledger == null && _store.isSignedIn;
    _store.addListener(_onStoreChanged);
    if (_loading) {
      _load(showLoading: true);
    }
  }

  @override
  void dispose() {
    _store.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) return;
    setState(() {
      _ledger = _store.ledger;
      _members = _store.members;
      _entries = _store.entries;
      if (_ledger != null) {
        _loading = false;
        _error = null;
      }
    });
  }

  Future<void> _load({bool showLoading = false}) async {
    if (showLoading || _ledger == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      await _store.refreshLedger();
      if (!mounted) return;
      setState(() {
        _ledger = _store.ledger;
        _members = _store.members;
        _entries = _store.entries;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_ledger == null) {
        setState(() {
          _error = '读取云端账本失败，请检查网络和数据库设置：$e';
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
        _message('刷新云端账本失败，请检查网络后重试。');
      }
    }
  }

  Future<void> _createLedger(String name) async {
    try {
      await _store.createLedger(name);
    } catch (_) {
      if (mounted) _message('创建账本失败，请检查网络后重试。');
    }
  }

  Future<void> _renameLedger() async {
    final name = TextEditingController(
        text: _ledger?['name'] as String? ?? '');
    final formKey = GlobalKey<FormState>();
    final save = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('修改账本名称'),
              content: Form(
                key: formKey,
                child: TextFormField(
                  controller: name,
                  autofocus: true,
                  maxLength: 40,
                  decoration: const InputDecoration(labelText: '账本名称'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? '请输入账本名称'
                      : null,
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('取消')),
                FilledButton(
                    onPressed: () {
                      if (formKey.currentState!.validate()) {
                        Navigator.pop(context, true);
                      }
                    },
                    child: const Text('保存')),
              ],
            ));
    if (save == true) {
      try {
        await _store.renameLedger(name.text);
        if (mounted) _message('账本名称已更新');
      } catch (_) {
        if (mounted) _message('修改账本名称失败，请检查网络后重试。');
      }
    }
    name.dispose();
  }

  Future<void> _signOut() async => _store.signOut();

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('更改密码'),
        content: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: current,
              obscureText: true,
              decoration: const InputDecoration(labelText: '当前密码'),
              validator: (value) =>
                  value == null || value.isEmpty ? '请输入当前密码' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(labelText: '新密码（至少 8 位）'),
              validator: (value) =>
                  value == null || value.length < 8 ? '新密码至少 8 位' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: confirm,
              obscureText: true,
              decoration: const InputDecoration(labelText: '确认新密码'),
              validator: (value) => value != next.text ? '两次输入的密码不一致' : null,
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate())
                Navigator.pop(context, true);
            },
            child: const Text('保存新密码'),
          ),
        ],
      ),
    );
    if (save == true) {
      try {
        await _store.changePassword(
            currentPassword: current.text, newPassword: next.text);
        if (mounted) _message('密码已更改。');
      } catch (_) {
        if (mounted) _message('更改失败，请确认当前密码正确后重试。');
      }
    }
    current.dispose();
    next.dispose();
    confirm.dispose();
  }

  Future<void> _ledgerSetup() async {
    final name = TextEditingController(text: '我们的小账本');
    final invite = TextEditingController();
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 24, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('创建或加入情侣账本',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 18),
                const Text('创建新账本，或输入伴侣分享的邀请码。'),
                const SizedBox(height: 14),
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: '新账本名称')),
                const SizedBox(height: 10),
                FilledButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      await _createLedger(name.text.trim());
                    },
                    child: const Text('创建云端账本')),
                const SizedBox(height: 12),
                TextField(
                    controller: invite,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: '伴侣的邀请码')),
                const SizedBox(height: 10),
                OutlinedButton(
                    onPressed: () async {
                      final code = invite.text.trim();
                      Navigator.pop(context);
                      if (code.isEmpty) return;
                      try {
                        await _store.joinLedger(code);
                      } catch (_) {
                        if (mounted) _message('加入失败，请确认邀请码有效且账本尚未满员。');
                      }
                    },
                    child: const Text('加入伴侣账本')),
              ]),
            ));
  }

  Future<void> _editEntry([Map<String, dynamic>? existing]) async {
    if (_ledger == null) return;
    final title =
        TextEditingController(text: existing?['title'] as String? ?? '');
    final amount = TextEditingController(
        text: existing == null
            ? ''
            : ((existing['amount'] as num) / 100).toStringAsFixed(2));
    final note =
        TextEditingController(text: existing?['note'] as String? ?? '');
    var type = existing?['type'] as String? ?? 'expense';
    var category = existing?['category'] as String? ?? '其他';
    if (!(type == 'income' ? incomeCategories : expenseCategories)
        .contains(category)) category = '其他';
    var payer = existing?['payer_id'] as String? ?? _userId;
    var date = existing == null
        ? (_byDay ? _day : DateTime.now())
        : DateTime.parse(existing['date'] as String);
    final save = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(
            builder: (context, setSheet) => Padding(
                  padding: EdgeInsets.fromLTRB(
                      20, 18, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
                  child: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                        Text(existing == null ? '记一笔' : '修改记录',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 20)),
                        const SizedBox(height: 14),
                        SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                  value: 'expense', label: Text('支出')),
                              ButtonSegment(value: 'income', label: Text('收入'))
                            ],
                            selected: {
                              type
                            },
                            onSelectionChanged: (v) => setSheet(() {
                                  type = v.first;
                                  final categories = type == 'income'
                                      ? incomeCategories
                                      : expenseCategories;
                                  if (!categories.contains(category))
                                    category = '其他';
                                })),
                        const SizedBox(height: 12),
                        TextField(
                            controller: title,
                            decoration: const InputDecoration(labelText: '名称')),
                        const SizedBox(height: 10),
                        TextField(
                            controller: amount,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(labelText: '金额')),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                            value: category,
                            decoration: const InputDecoration(labelText: '分类'),
                            items: (type == 'income'
                                    ? incomeCategories
                                    : expenseCategories)
                                .map((x) =>
                                    DropdownMenuItem(value: x, child: Text(x)))
                                .toList(),
                            onChanged: (v) =>
                                setSheet(() => category = v ?? category)),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                            value: payer,
                            decoration:
                                const InputDecoration(labelText: '实际付款人'),
                            items: _members
                                .map((x) => DropdownMenuItem(
                                    value: x['id'] as String,
                                    child: Text(x['name'] as String? ?? '成员')))
                                .toList(),
                            onChanged: (v) =>
                                setSheet(() => payer = v ?? payer)),
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('日期'),
                            subtitle:
                                Text(DateFormat('yyyy年M月d日').format(date)),
                            trailing: const Icon(Icons.calendar_month),
                            onTap: () async {
                              final d = await showDatePicker(
                                  context: context,
                                  initialDate: date,
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime.now()
                                      .add(const Duration(days: 365)));
                              if (d != null) setSheet(() => date = d);
                            }),
                        TextField(
                            controller: note,
                            decoration:
                                const InputDecoration(labelText: '备注（可选）')),
                        const SizedBox(height: 16),
                        FilledButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('保存')),
                      ])),
                )));
    if (save != true) return;
    final cents = (double.tryParse(amount.text.trim()) ?? 0) * 100;
    if (title.text.trim().isEmpty || cents <= 0) {
      _message('请填写名称和有效金额');
      return;
    }
    try {
      await _store.saveEntry(
        id: existing?['id'] as String?,
        type: type,
        title: title.text.trim(),
        amount: cents.round(),
        category: category,
        payerId: payer,
        date: DateFormat('yyyy-MM-dd').format(date),
        note: note.text.trim(),
      );
    } catch (_) {
      if (mounted) _message('保存失败，请检查网络后重试。');
    }
  }

  Future<void> _deleteEntry(Map<String, dynamic> entry) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除记录'),
        content: Text('确定删除「${entry['title'] ?? ''}」吗？记录会从账单中隐藏，可以在「已删除」里恢复。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _store.deleteEntry(entry['id'] as String);
    } catch (_) {
      if (mounted) _message('删除失败，请检查网络后重试。');
    }
  }

  Future<void> _restoreEntry(Map<String, dynamic> entry) async {
    try {
      await _store.restoreEntry(entry['id'] as String);
      if (mounted) _message('已恢复「${entry['title'] ?? ''}」。');
    } catch (_) {
      if (mounted) _message('恢复失败，请检查网络后重试。');
    }
  }

  void _message(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_error != null)
      return Scaffold(
          body: Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!),
                    const SizedBox(height: 12),
                    FilledButton(
                        onPressed: () => _load(showLoading: true),
                        child: const Text('重试'))
                  ]))));
    if (_ledger == null)
      return Scaffold(
          appBar: AppBar(title: const Text('两个人的小账本'), actions: [
            IconButton(
                onPressed: _changePassword,
                tooltip: '更改密码',
                icon: const Icon(Icons.key)),
            IconButton(onPressed: _signOut, icon: const Icon(Icons.logout))
          ]),
          body: Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.favorite, color: _peach, size: 48),
                    const SizedBox(height: 12),
                    const Text('创建账本，或输入伴侣的邀请码加入。',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                        onPressed: _ledgerSetup, child: const Text('创建 / 加入账本'))
                  ]))));
    final dayKey = DateFormat('yyyy-MM-dd').format(_day);
    final inPeriod = _entries
        .where((e) => _byDay
            ? e['date'] == dayKey
            : (e['date'] as String).startsWith(_month))
        .toList();
    final periodEntries =
        inPeriod.where((e) => e['deleted_at'] == null).toList();
    final expenses = periodEntries
        .where((e) => e['type'] == 'expense')
        .fold<int>(0, (s, e) => s + (e['amount'] as num).toInt());
    final income = periodEntries
        .where((e) => e['type'] == 'income')
        .fold<int>(0, (s, e) => s + (e['amount'] as num).toInt());
    final shown = switch (_filter) {
      'deleted' => inPeriod.where((e) => e['deleted_at'] != null).toList(),
      'all' => periodEntries,
      _ => periodEntries.where((e) => e['type'] == _filter).toList(),
    };
    final periodName = _byDay ? '这一天' : '这个月份';
    final partner = _members.where((m) => m['id'] != _userId).firstOrNull;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
          leading: IconButton(
              tooltip: '\u5206\u7c7b\u7edf\u8ba1',
              icon: const Icon(Icons.pie_chart_outline_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => CategoryStatsPage(
                      entries: _entries,
                      members: _members,
                      month: _month)))),
          title: Text(_ledger!['name'] as String? ?? '我们的小账本'),
          actions: [
            PopupMenuButton<String>(
              tooltip: '更多操作',
              onSelected: (value) => switch (value) {
                'rename' => _renameLedger(),
                'invite' => _showInvite(),
                'password' => _changePassword(),
                'logout' => _signOut(),
                _ => null,
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                    value: 'rename',
                    child: Row(children: [
                      Icon(Icons.edit_outlined),
                      SizedBox(width: 12),
                      Text('修改账本名称')
                    ])),
                PopupMenuItem(
                    value: 'invite',
                    child: Row(children: [
                      Icon(Icons.ios_share),
                      SizedBox(width: 12),
                      Text('邀请伴侣')
                    ])),
                PopupMenuItem(
                    value: 'password',
                    child: Row(children: [
                      Icon(Icons.key),
                      SizedBox(width: 12),
                      Text('更改密码')
                    ])),
                PopupMenuItem(
                    value: 'logout',
                    child: Row(children: [
                      Icon(Icons.logout),
                      SizedBox(width: 12),
                      Text('退出登录')
                    ])),
              ],
            ),
          ]),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _editEntry(),
          backgroundColor: _peach,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add),
          label: const Text('记一笔')),
      body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(children: [
                    const Icon(Icons.cloud_done_rounded,
                        color: _peach, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(
                            partner == null
                                ? '云端账本 · 邀请伴侣一起记账'
                                : '与${partner['name'] ?? '伴侣'}共同记账 · 已同步',
                            style: Theme.of(context).textTheme.bodySmall)),
                    if (partner == null)
                      TextButton(
                          onPressed: _showInvite,
                          child: const Text('邀请')),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF39343A), Color(0xFF5A4D55)],
                    ),
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x1F39343A),
                          blurRadius: 18,
                          offset: Offset(0, 8)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_byDay ? '今日支出' : '本月支出',
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 14)),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(20)),
                              child: Text(_byDay ? '每日概览' : '月度概览',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12)),
                            ),
                          ]),
                      const SizedBox(height: 9),
                      Text('¥${(expenses / 100).toStringAsFixed(2)}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.8)),
                      const SizedBox(height: 20),
                      Row(children: [
                        Expanded(
                            child: _OverviewMetric(
                                icon: Icons.south_west_rounded,
                                label: _byDay ? '今日收入' : '本月收入',
                                amount: income,
                                color: const Color(0xFFB8E3C7))),
                        Container(
                            height: 34,
                            width: 1,
                            color: Colors.white.withOpacity(0.2)),
                        Expanded(
                            child: _OverviewMetric(
                                icon: Icons.account_balance_wallet_outlined,
                                label: '收支结余',
                                amount: income - expenses,
                                color: const Color(0xFFFFD4C3))),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20)),
                  child: Column(children: [
                    SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                              value: true,
                              icon: Icon(Icons.today_outlined),
                              label: Text('按日')),
                          ButtonSegment(
                              value: false,
                              icon: Icon(Icons.calendar_month_outlined),
                              label: Text('按月')),
                        ],
                        selected: {_byDay},
                        onSelectionChanged: (value) =>
                            setState(() => _selectPeriod(value.first))),
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  setState(() => _stepPeriod(-1)),
                              icon: const Icon(Icons.chevron_left)),
                          Text(
                              _byDay
                                  ? DateFormat('yyyy年M月d日').format(_day)
                                  : DateFormat('yyyy年M月')
                                      .format(DateTime.parse('$_month-01')),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                          IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  setState(() => _stepPeriod(1)),
                              icon: const Icon(Icons.chevron_right))
                        ]),
                  ]),
                ),
                if (_byDay) ...[
                  const Padding(
                      padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
                      child: Text('账单记录',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700))),
                  SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final item in const [
                          ('all', '全部'),
                          ('expense', '支出'),
                          ('income', '收入'),
                          ('deleted', '已删除'),
                        ])
                          Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                  label: Text(item.$2),
                                  selected: _filter == item.$1,
                                  onSelected: (_) =>
                                      setState(() => _filter = item.$1)))
                      ])),
                  const SizedBox(height: 8),
                  if (shown.isEmpty)
                    Padding(
                        padding: const EdgeInsets.all(40),
                        child: Center(
                            child: Text(_filter == 'deleted'
                                ? '$periodName没有已删除的记录'
                                : '$periodName还没有记录'))),
                  for (final entry in shown)
                    _EntryTile(
                        key: ValueKey(entry['id']),
                        entry: entry,
                        members: _members,
                        onEdit: () => _editEntry(entry),
                        onDelete: () => _deleteEntry(entry),
                        onRestore: () => _restoreEntry(entry),
                        onHistory: () => _showHistory(entry)),
                ] else
                  MonthCalendar(
                    month: DateTime.parse('$_month-01'),
                    selectedDay: _day,
                    today: DateUtils.dateOnly(DateTime.now()),
                    entries: _entries,
                    onDaySelected: (day) => setState(() {
                      _day = day;
                      _month = DateFormat('yyyy-MM').format(day);
                      _byDay = true;
                    }),
                  ),
              ])),
    );
  }

  void _selectPeriod(bool byDay) {
    _byDay = byDay;
    if (!byDay) return;
    final month = DateTime.parse('$_month-01');
    if (_day.year == month.year && _day.month == month.month) return;
    final today = DateUtils.dateOnly(DateTime.now());
    _day = today.year == month.year && today.month == month.month
        ? today
        : DateTime(month.year, month.month, 1);
  }

  void _stepPeriod(int delta) {
    if (_byDay) {
      _day = DateTime(_day.year, _day.month, _day.day + delta);
      _month = DateFormat('yyyy-MM').format(_day);
      return;
    }
    final current = DateTime.parse('$_month-01');
    _month = DateFormat('yyyy-MM')
        .format(DateTime(current.year, current.month + delta));
  }

  Future<void> _showInvite() async {
    await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('邀请伴侣加入'),
              content: SelectableText(
                  '把这个邀请码发给伴侣：\n\n${_ledger?['invite_code'] ?? ''}'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('完成'))
              ],
            ));
  }

  Future<void> _showHistory(Map<String, dynamic> entry) async {
    final List<Map<String, dynamic>> rows;
    try {
      rows = await _store.auditFor(entry['id'] as String);
    } catch (_) {
      if (mounted) _message('读取修改历史失败，请检查网络。');
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('修改记录',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      if (rows.isEmpty) const Text('暂无变更记录'),
                      for (final row in rows)
                        ListTile(
                            leading: const Icon(Icons.history, color: _peach),
                            title: Text(_actionLabel(row['action'] as String)),
                            subtitle: Text(
                                '${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse(row['created_at'] as String).toLocal())}\n${_auditSummary(row)}'))
                    ]))));
  }

  String _actionLabel(String value) => switch (value) {
        'create' => '创建记录',
        'update' => '修改记录',
        'delete' => '删除记录',
        'restore' => '恢复记录',
        _ => value
      };

  String _auditSummary(Map<String, dynamic> row) {
    final before = row['before_data'] == null
        ? null
        : Map<String, dynamic>.from(row['before_data'] as Map);
    final after = row['after_data'] == null
        ? null
        : Map<String, dynamic>.from(row['after_data'] as Map);
    if (before == null && after != null)
      return '¥${((after['amount'] as num? ?? 0) / 100).toStringAsFixed(2)} · ${after['title'] ?? ''}';
    if (before == null || after == null) return '';
    const labels = {
      'title': '名称',
      'amount': '金额',
      'type': '收支',
      'category': '分类',
      'payer_id': '付款人',
      'date': '日期',
      'note': '备注',
      'deleted_at': '删除状态'
    };
    final changes = <String>[];
    for (final key in labels.keys) {
      if (before[key]?.toString() == after[key]?.toString()) continue;
      var oldValue = before[key]?.toString() ?? '空';
      var newValue = after[key]?.toString() ?? '空';
      if (key == 'amount') {
        oldValue = '¥${((before[key] as num? ?? 0) / 100).toStringAsFixed(2)}';
        newValue = '¥${((after[key] as num? ?? 0) / 100).toStringAsFixed(2)}';
      } else if (key == 'payer_id') {
        oldValue = _members
                .where((m) => m['id'] == before[key])
                .firstOrNull?['name'] as String? ??
            '成员';
        newValue = _members
                .where((m) => m['id'] == after[key])
                .firstOrNull?['name'] as String? ??
            '成员';
      } else if (key == 'deleted_at') {
        oldValue = before[key] == null ? '正常' : '已删除';
        newValue = after[key] == null ? '正常' : '已删除';
      }
      changes.add('${labels[key]}：$oldValue → $newValue');
    }
    return changes.join('\n');
  }
}

enum _CategoryChartType { pie, bar, line }

const _chartColors = <Color>[
  Color(0xFFD17F66),
  Color(0xFF709B83),
  Color(0xFF6E8FB8),
  Color(0xFFE0AE56),
  Color(0xFF9B7EB5),
  Color(0xFF58A6A6),
  Color(0xFFD77A9A),
  Color(0xFF8B929B),
];

class CategoryStatsPage extends StatefulWidget {
  const CategoryStatsPage(
      {super.key,
      required this.entries,
      required this.members,
      required this.month});

  final List<Map<String, dynamic>> entries;
  final List<Map<String, dynamic>> members;
  final String month;

  @override
  State<CategoryStatsPage> createState() => _CategoryStatsPageState();
}

class _CategoryStatsPageState extends State<CategoryStatsPage> {
  late DateTime _month;
  String? _selectedCategory;
  String? _payerFilter;
  _CategoryChartType _chartType = _CategoryChartType.pie;

  @override
  void initState() {
    super.initState();
    _month = DateTime.parse('${widget.month}-01');
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = DateFormat('yyyy-MM').format(_month);
    final expenses = widget.entries.where((entry) {
      return entry['deleted_at'] == null &&
          entry['type'] == 'expense' &&
          (_payerFilter == null || entry['payer_id'] == _payerFilter) &&
          (entry['date'] as String).startsWith(monthKey);
    }).toList();
    final totals = <String, int>{};
    for (final entry in expenses) {
      final category = entry['category'] as String;
      totals[category] = (totals[category] ?? 0) +
          (entry['amount'] as num).toInt();
    }
    final categories = totals.keys.toList()
      ..sort((a, b) => totals[b]!.compareTo(totals[a]!));
    final totalExpenses =
        totals.values.fold<int>(0, (sum, amount) => sum + amount);
    return Scaffold(
      appBar: AppBar(title: const Text('\u5206\u7c7b\u7edf\u8ba1')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                  onPressed: () => setState(() {
                    _month = DateTime(_month.year, _month.month - 1);
                    _selectedCategory = null;
                  }),
                  icon: const Icon(Icons.chevron_left)),
              Text(
                  '${_month.year}\u5e74${_month.month}\u6708',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              IconButton(
                  onPressed: () => setState(() {
                    _month = DateTime(_month.year, _month.month + 1);
                    _selectedCategory = null;
                  }),
                  icon: const Icon(Icons.chevron_right)),
            ],
          ),
          Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
              child: Text('\u4ed8\u6b3e\u8d26\u6237',
                  style: Theme.of(context).textTheme.titleSmall)),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('\u5168\u90e8'),
                    selected: _payerFilter == null,
                    onSelected: (_) => setState(() {
                      _payerFilter = null;
                      _selectedCategory = null;
                    }),
                  ),
                ),
                for (final member in widget.members)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(member['name'] as String? ?? '\u6210\u5458'),
                      selected: _payerFilter == member['id'],
                      onSelected: (_) => setState(() {
                        _payerFilter = member['id'] as String;
                        _selectedCategory = null;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          _SummaryCard(
              title: _payerFilter == null
                  ? '\u672c\u6708\u652f\u51fa'
                  : '\u8be5\u8d26\u6237\u672c\u6708\u652f\u51fa',
              amount: totalExpenses,
              tint: const Color(0xFFFFF0E9)),
          const SizedBox(height: 12),
          if (categories.isEmpty)
            const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('\u672c\u6708\u8fd8\u6ca1\u6709\u652f\u51fa\u8bb0\u5f55')))
          else ...[
            const Padding(
                padding: EdgeInsets.fromLTRB(4, 8, 4, 4),
                child: Text('\u5206\u7c7b\u652f\u51fa\u5360\u6bd4',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
            SegmentedButton<_CategoryChartType>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                    value: _CategoryChartType.pie,
                    icon: Icon(Icons.pie_chart_outline),
                    label: Text('\u997c\u56fe')),
                ButtonSegment(
                    value: _CategoryChartType.bar,
                    icon: Icon(Icons.bar_chart),
                    label: Text('\u67f1\u72b6\u56fe')),
                ButtonSegment(
                    value: _CategoryChartType.line,
                    icon: Icon(Icons.show_chart),
                    label: Text('\u6298\u7ebf\u56fe')),
              ],
              selected: {_chartType},
              onSelectionChanged: (value) =>
                  setState(() => _chartType = value.first),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: _chartType == _CategoryChartType.pie ? 340 : 240,
              width: double.infinity,
              child: CustomPaint(
                painter: _CategoryChartPainter(
                  type: _chartType,
                  values: [for (final category in categories) totals[category]!],
                  colors: [
                    for (var i = 0; i < categories.length; i++)
                      _chartColors[i % _chartColors.length]
                  ],
                  labels: categories,
                  selectedIndex: _selectedCategory == null
                      ? null
                      : categories.indexOf(_selectedCategory!),
                  textDirection: Directionality.of(context),
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < categories.length; i++)
              _buildCategoryRow(context, categories[i], totals[categories[i]]!,
                  totalExpenses, i),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryRow(BuildContext context, String category, int amount,
      int total, int index) {
    return Card(
      color: Colors.white,
      elevation: 0,
      child: ListTile(
        leading: CircleAvatar(
            radius: 7, backgroundColor: _chartColors[index % _chartColors.length]),
        title: Text(category),
        subtitle: Text(
            '\u5360 ${total == 0 ? '0.0' : (amount * 100 / total).toStringAsFixed(1)}%  \u00b7  \u70b9\u51fb\u67e5\u770b\u8bb0\u5f55',
            style: Theme.of(context).textTheme.bodySmall),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('\u00a5${(amount / 100).toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right, color: Colors.black38),
        ]),
        selected: _selectedCategory == category,
        onTap: () {
          setState(() => _selectedCategory = category);
          final categoryEntries = _entriesForCategory(category);
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => CategoryEntriesPage(
                  category: category,
                  entries: categoryEntries,
                  members: widget.members)));
        },
      ),
    );
  }

  List<Map<String, dynamic>> _entriesForCategory(String category) {
    final monthKey = DateFormat('yyyy-MM').format(_month);
    final entries = widget.entries.where((entry) {
      return entry['deleted_at'] == null &&
          entry['type'] == 'expense' &&
          entry['category'] == category &&
          (_payerFilter == null || entry['payer_id'] == _payerFilter) &&
          (entry['date'] as String).startsWith(monthKey);
    }).toList();
    entries.sort((a, b) =>
        (b['date'] as String).compareTo(a['date'] as String));
    return entries;
  }
}

class CategoryEntriesPage extends StatelessWidget {
  const CategoryEntriesPage(
      {super.key,
      required this.category,
      required this.entries,
      required this.members});

  final String category;
  final List<Map<String, dynamic>> entries;
  final List<Map<String, dynamic>> members;

  @override
  Widget build(BuildContext context) {
    final total = entries.fold<int>(
        0, (sum, entry) => sum + (entry['amount'] as num).toInt());
    return Scaffold(
      appBar: AppBar(title: Text('$category\u8bb0\u5f55')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SummaryCard(
              title: '\u5171 ${entries.length} \u7b14\u652f\u51fa',
              amount: total,
              tint: const Color(0xFFFFF0E9)),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('\u8fd9\u4e2a\u5206\u7c7b\u6682\u65e0\u8bb0\u5f55')))
          else
            for (final entry in entries)
              Card(
                color: Colors.white,
                elevation: 0,
                child: ListTile(
                  leading: const CircleAvatar(
                      backgroundColor: Color(0xFFFFF0E9),
                      child: Icon(Icons.receipt_long, color: _peach)),
                  title: Text(entry['title'] as String),
                  subtitle: Text(
                      '${entry['date']}  ·  ${members.where((m) => m['id'] == entry['payer_id']).firstOrNull?['name'] ?? '成员'}'),
                  trailing: Text(
                      '\u00a5${((entry['amount'] as num).toInt() / 100).toStringAsFixed(2)}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
        ],
      ),
    );
  }
}

class _CategoryChartPainter extends CustomPainter {
  const _CategoryChartPainter({
    required this.type,
    required this.values,
    required this.colors,
    required this.labels,
    required this.selectedIndex,
    required this.textDirection,
  });

  final _CategoryChartType type;
  final List<int> values;
  final List<Color> colors;
  final List<String> labels;
  final int? selectedIndex;
  final ui.TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    if (type == _CategoryChartType.pie) {
      _paintPie(canvas, size);
    } else {
      _paintAxisChart(canvas, size);
    }
  }

  void _paintPie(Canvas canvas, Size size) {
    final total = values.fold<int>(0, (sum, value) => sum + value);
    if (total == 0) return;
    final radius =
        math.min(size.width * 0.29, (size.height - 24) / 2).toDouble();
    final diameter = radius * 2;
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCenter(
        center: center, width: diameter, height: diameter);
    final leftLabels = <(int, double, double, double)>[];
    final rightLabels = <(int, double, double, double)>[];
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * math.pi * 2;
      final color = selectedIndex == null || selectedIndex == i
          ? colors[i]
          : colors[i].withOpacity(0.3);
      canvas.drawArc(
          rect,
          start,
          sweep,
          true,
          Paint()
            ..color = color
            ..style = PaintingStyle.fill);
      final percentage = values[i] * 100 / total;
      final middleAngle = start + sweep / 2;
      if (percentage >= 12) {
        final label = TextPainter(
          text: TextSpan(
            text:
                '${labels[i]}\n${percentage.toStringAsFixed(percentage >= 20 ? 0 : 1)}%',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                height: 1.1,
                fontWeight: FontWeight.w700,
                shadows: [Shadow(color: Colors.black54, blurRadius: 3)]),
          ),
          textDirection: textDirection,
          textAlign: TextAlign.center,
          maxLines: 2,
          ellipsis: '\u2026',
        )..layout(maxWidth: radius * 0.72);
        final labelCenter = Offset(
          center.dx + math.cos(middleAngle) * radius * 0.48,
          center.dy + math.sin(middleAngle) * radius * 0.48,
        );
        label.paint(canvas,
            Offset(labelCenter.dx - label.width / 2, labelCenter.dy - label.height / 2));
      } else {
        final desiredY = center.dy + math.sin(middleAngle) * (radius + 20);
        final item = (i, middleAngle, percentage, desiredY);
        (math.cos(middleAngle) >= 0 ? rightLabels : leftLabels).add(item);
      }
      start += sweep;
    }
    _paintPieCallouts(canvas, size, center, radius, leftLabels, isRight: false);
    _paintPieCallouts(canvas, size, center, radius, rightLabels, isRight: true);
  }

  void _paintPieCallouts(Canvas canvas, Size size, Offset center, double radius,
      List<(int, double, double, double)> items,
      {required bool isRight}) {
    if (items.isEmpty) return;
    items.sort((a, b) => a.$4.compareTo(b.$4));
    final ys = items
        .map((item) => item.$4.clamp(12.0, size.height - 12).toDouble())
        .toList();
    const gap = 18.0;
    for (var i = 1; i < ys.length; i++) {
      ys[i] = math.max(ys[i], ys[i - 1] + gap).toDouble();
    }
    final overflow = ys.last - (size.height - 12);
    if (overflow > 0) {
      for (var i = 0; i < ys.length; i++) {
        ys[i] -= overflow;
      }
    }
    final maxLabelWidth =
        math.max(32.0, size.width / 2 - radius - 14).toDouble();
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final color = selectedIndex == null || selectedIndex == item.$1
          ? colors[item.$1]
          : colors[item.$1].withOpacity(0.35);
      final edge = Offset(center.dx + math.cos(item.$2) * radius * 0.96,
          center.dy + math.sin(item.$2) * radius * 0.96);
      final elbow = Offset(center.dx + math.cos(item.$2) * (radius + 5),
          center.dy + math.sin(item.$2) * (radius + 5));
      final text = TextPainter(
        text: TextSpan(
            text:
                '${labels[item.$1]} ${item.$3.toStringAsFixed(item.$3 >= 10 ? 0 : 1)}%',
            style: TextStyle(
                color: _ink,
                fontSize: 10,
                fontWeight: FontWeight.w600)),
        textDirection: textDirection,
        textAlign: isRight ? TextAlign.left : TextAlign.right,
        maxLines: 1,
        ellipsis: '\u2026',
      )..layout(maxWidth: maxLabelWidth);
      final textX = isRight
          ? center.dx + radius + 10
          : center.dx - radius - 10 - text.width;
      final textY = ys[i] - text.height / 2;
      final endX = isRight ? textX - 4 : textX + text.width + 4;
      final leader = Path()
        ..moveTo(edge.dx, edge.dy)
        ..lineTo(elbow.dx, elbow.dy)
        ..lineTo(endX, ys[i]);
      canvas.drawPath(
          leader,
          Paint()
            ..color = color
            ..strokeWidth = 1.2
            ..style = PaintingStyle.stroke);
      text.paint(canvas, Offset(textX, textY));
    }
  }

  void _paintAxisChart(Canvas canvas, Size size) {
    const left = 32.0;
    const right = 10.0;
    const top = 12.0;
    const bottom = 46.0;
    final chart = Rect.fromLTRB(
        left, top, size.width - right, size.height - bottom);
    final maxValue = values.reduce((a, b) => a > b ? a : b).toDouble();
    final gridPaint = Paint()
      ..color = const Color(0xFFE8E2DE)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = chart.bottom - chart.height * i / 4;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
    }
    final slot = chart.width / values.length;
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = chart.left + slot * (i + 0.5);
      final y = chart.bottom - chart.height * values[i] / maxValue;
      points.add(Offset(x, y));
      if (type == _CategoryChartType.bar) {
        final color = selectedIndex == null || selectedIndex == i
            ? colors[i]
            : colors[i].withOpacity(0.3);
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTRB(x - slot * 0.28, y, x + slot * 0.28, chart.bottom),
                const Radius.circular(5)),
            Paint()..color = color);
      }
      final label = TextPainter(
        text: TextSpan(
            text: labels[i],
            style: const TextStyle(fontSize: 10, color: _ink)),
        textDirection: textDirection,
        maxLines: 1,
        ellipsis: '\u2026',
      )..layout(maxWidth: math.max(24.0, slot - 2));
      label.paint(canvas, Offset(x - label.width / 2, chart.bottom + 8));
    }
    if (type == _CategoryChartType.line) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = _peach
            ..strokeWidth = 3
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round);
      for (var i = 0; i < points.length; i++) {
        canvas.drawCircle(
            points[i],
            selectedIndex == null || selectedIndex == i ? 5 : 3,
            Paint()..color = colors[i]);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CategoryChartPainter oldDelegate) =>
      oldDelegate.type != type ||
      oldDelegate.values != values ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.labels != labels;
}

class _OverviewMetric extends StatelessWidget {
  const _OverviewMetric(
      {required this.icon,
      required this.label,
      required this.amount,
      required this.color});

  final IconData icon;
  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Row(children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 11)),
                  const SizedBox(height: 3),
                  Text(
                      '${amount < 0 ? '-' : ''}¥${(amount.abs() / 100).toStringAsFixed(2)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w600,
                          fontSize: 14)),
                ]),
          ),
        ]),
      );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard(
      {required this.title, required this.amount, required this.tint});
  final String title;
  final int amount;
  final Color tint;
  @override
  Widget build(BuildContext context) => Card(
      color: tint,
      elevation: 0,
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 8),
            Text('¥${(amount / 100).toStringAsFixed(2)}',
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.bold, color: _ink))
          ])));
}

class _EntryTile extends StatelessWidget {
  const _EntryTile(
      {super.key,
      required this.entry,
      required this.members,
      required this.onEdit,
      required this.onDelete,
      required this.onRestore,
      required this.onHistory});
  final Map<String, dynamic> entry;
  final List<Map<String, dynamic>> members;
  final VoidCallback onEdit, onDelete, onRestore, onHistory;
  @override
  Widget build(BuildContext context) {
    final payer =
        members.where((m) => m['id'] == entry['payer_id']).firstOrNull;
    final amount = (entry['amount'] as num).toInt() / 100;
    final date = DateTime.parse(entry['date'] as String);
    final deleted = entry['deleted_at'] != null;
    return Card(
        color: Colors.white,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: ListTile(
          leading: CircleAvatar(
              backgroundColor: entry['type'] == 'income'
                  ? const Color(0xFFEEF5EE)
                  : const Color(0xFFFFF0E9),
              child: Icon(
                  entry['type'] == 'income'
                      ? Icons.south_west
                      : Icons.north_east,
                  color: entry['type'] == 'income' ? Colors.green : _peach,
                  size: 18)),
          title: Text(entry['title'] as String),
          subtitle: Text(
              '${DateFormat('M月d日').format(date)} · ${entry['category']} · ${payer?['name'] ?? '成员'}${deleted ? ' · 已删除' : ''}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(
                '${entry['type'] == 'income' ? '+' : '−'}¥${amount.toStringAsFixed(2)}',
                style: TextStyle(
                    color: deleted
                        ? Colors.black38
                        : (entry['type'] == 'income' ? Colors.green : _ink),
                    fontWeight: FontWeight.w600)),
            PopupMenuButton<String>(
                onSelected: (v) => switch (v) {
                      'edit' => onEdit(),
                      'delete' => onDelete(),
                      'restore' => onRestore(),
                      'history' => onHistory(),
                      _ => null
                    },
                itemBuilder: (context) => [
                      if (!deleted)
                        const PopupMenuItem(value: 'edit', child: Text('编辑')),
                      if (!deleted)
                        const PopupMenuItem(value: 'delete', child: Text('删除')),
                      if (deleted)
                        const PopupMenuItem(
                            value: 'restore', child: Text('恢复')),
                      const PopupMenuItem(value: 'history', child: Text('修改历史'))
                    ])
          ]),
        ));
  }
}
