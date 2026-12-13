import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const apiBase = String.fromEnvironment(
  'API_BASE',
  defaultValue: 'https://api.haindava.app/nts-api',
);
const ink = Color(0xFF1E293B),
    crimson = Color(0xFF9B1C1C),
    teal = crimson,
    forest = Color(0xFF15803D),
    terracotta = Color(0xFFD97706),
    paper = Color(0xFFF8FAFC),
    muted = Color(0xFF64748B);

Widget _webPhoneShell(BuildContext context, Widget? child) {
  if (!kIsWeb || child == null) return child ?? const SizedBox.shrink();
  final mq = MediaQuery.of(context);
  if (mq.size.width <= 520) return child;
  final h = (mq.size.height - 32).clamp(620.0, 844.0);
  return ColoredBox(
    color: const Color(0xFFE2E8F0),
    child: Center(
      child: Container(
        width: 390,
        height: h,
        decoration: BoxDecoration(
          color: paper,
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: ink, width: 10),
          boxShadow: [
            BoxShadow(
              color: ink.withValues(alpha: .22),
              blurRadius: 36,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: MediaQuery(
            data: mq.copyWith(size: Size(370, h - 20)),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class L {
  static final ValueNotifier<String> lang = ValueNotifier('en');
  static bool get isTe => lang.value == 'te';
  static String t(String te, String en) => isTe ? te : en;
  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    lang.value = p.getString('nts_staff_lang') ?? 'en';
  }

  static Future<void> set(String code) async {
    lang.value = code;
    final p = await SharedPreferences.getInstance();
    await p.setString('nts_staff_lang', code);
  }
}

Widget _langPill({bool onDark = false}) => TextButton.icon(
  onPressed: () => L.set(L.isTe ? 'en' : 'te'),
  icon: Icon(
    Icons.translate_rounded,
    size: 18,
    color: onDark ? Colors.white : teal,
  ),
  label: Text(
    L.isTe ? 'EN' : 'తెలుగు',
    style: TextStyle(
      color: onDark ? Colors.white : teal,
      fontWeight: FontWeight.w800,
    ),
  ),
);
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const StaffApp());
}

class ApiException implements Exception {
  final String message;
  final int statusCode;
  const ApiException(this.message, [this.statusCode = 400]);
  @override
  String toString() => message;
}

String friendlyError(Object e) {
  if (e is ApiException) return e.message;
  if (e is String && e.trim().isNotEmpty) return e;
  final raw = e.toString().toLowerCase();
  if (raw.contains('timeout') ||
      raw.contains('socket') ||
      raw.contains('failed host lookup') ||
      raw.contains('network') ||
      raw.contains('clientexception') ||
      raw.contains('xmlhttprequest') ||
      raw.contains('connection')) {
    return L.t(
      'ఇంటర్నెట్ కనెక్షన్ తనిఖీ చేసి మళ్లీ ప్రయత్నించండి.',
      'Unable to connect. Please check your internet and try again.',
    );
  }
  return L.t(
    'ఏదో లోపం జరిగింది. దయచేసి మళ్లీ ప్రయత్నించండి.',
    'Something went wrong. Please try again.',
  );
}

class Api {
  static String? token;
  static final client = http.Client();
  static Future<Map<String, dynamic>> call(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final r = http.Request(method, Uri.parse('$apiBase/$path'));
    r.headers['Content-Type'] = 'application/json';
    if (token != null) r.headers['Authorization'] = 'Bearer $token';
    if (body != null) r.body = jsonEncode(body);
    final res = await client.send(r).timeout(const Duration(seconds: 20));
    final text = await res.stream.bytesToString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(
        L.t('దయచేసి కాసేపటి తర్వాత మళ్లీ ప్రయత్నించండి.', 'Service temporarily unavailable. Please try again.'),
        res.statusCode,
      );
    }
    if (res.statusCode >= 500) {
      throw ApiException(
        L.t('దయచేసి మళ్లీ ప్రయత్నించండి.', 'Something went wrong. Please try again.'),
        res.statusCode,
      );
    }
    if (res.statusCode >= 400) {
      throw ApiException(
        (data['error'] ?? L.t('అభ్యర్థన విఫలమైంది', 'Request failed')).toString(),
        res.statusCode,
      );
    }
    return data;
  }
}

String dateText(dynamic raw) {
  if (raw == null) return '—';
  final d = DateTime.tryParse(raw.toString());
  return d == null ? raw.toString() : DateFormat('d MMM, h:mm a').format(d);
}

String dateTextUtcIst(dynamic raw) {
  if (raw == null) return '—';
  final s = raw.toString().trim();
  if (s.isEmpty) return '—';
  final d = DateTime.tryParse('${s.replaceFirst(' ', 'T')}Z');
  if (d == null) return dateText(raw);
  final ist = d.add(const Duration(hours: 5, minutes: 30));
  return DateFormat('d MMM, h:mm a').format(ist);
}

String statusTitle(String s) =>
    {
      'pending': 'Awaiting approval',
      'approved': 'Ready to leave',
      'rejected': 'Declined',
      'cancelled': 'Cancelled',
      'out': 'Outside campus',
      'returned': 'Completed',
    }[s] ??
    s;
Color statusColor(String s) =>
    {
      'pending': terracotta,
      'approved': forest,
      'out': ink,
      'returned': forest,
      'rejected': const Color(0xFFDC2626),
    }[s] ??
    muted;
void toast(BuildContext c, Object e) {
  ScaffoldMessenger.of(c).showSnackBar(
    SnackBar(
      content: Text(friendlyError(e)),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

String resolvePhotoUrl(dynamic raw) {
  final s = '${raw ?? ''}'.trim();
  if (s.isEmpty) return '';
  if (s.startsWith('http://') || s.startsWith('https://')) return s;
  return '$apiBase/${s.startsWith('/') ? s.substring(1) : s}';
}

Widget _staffAvatar(dynamic photoUrl, String name, {double radius = 22}) {
  final url = resolvePhotoUrl(photoUrl);
  final initial = name.trim().isNotEmpty
      ? name.trim().substring(0, 1).toUpperCase()
      : '?';
  return CircleAvatar(
    radius: radius,
    backgroundColor: teal.withValues(alpha: .14),
    backgroundImage: url.isNotEmpty ? NetworkImage(url) : null,
    child: url.isEmpty
        ? Text(
            initial,
            style: TextStyle(
              color: teal,
              fontSize: radius * 0.72,
              fontWeight: FontWeight.w800,
            ),
          )
        : null,
  );
}

Widget logo({double size = 76}) => ClipRRect(
  borderRadius: BorderRadius.circular(18),
  child: Image.asset(
    'assets/images/logo.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
  ),
);
Widget panel({required Widget child, EdgeInsets? padding}) => Container(
  padding: padding ?? const EdgeInsets.all(20),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFFE2E8F0)),
    boxShadow: [
      BoxShadow(
        color: ink.withValues(alpha: .04),
        blurRadius: 18,
        offset: const Offset(0, 6),
      ),
    ],
  ),
  child: child,
);
Widget tag(String status) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
  decoration: BoxDecoration(
    color: statusColor(status).withValues(alpha: .11),
    borderRadius: BorderRadius.circular(20),
  ),
  child: Text(
    statusTitle(status),
    style: TextStyle(
      color: statusColor(status),
      fontSize: 12,
      fontWeight: FontWeight.w700,
    ),
  ),
);

class StaffApp extends StatefulWidget {
  const StaffApp({super.key});
  @override
  State<StaffApp> createState() => _StaffAppState();
}

class _StaffAppState extends State<StaffApp> {
  bool ready = false;
  bool signed = false;
  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    await L.load();
    final p = await SharedPreferences.getInstance();
    Api.token = p.getString('nts_staff_token');
    if (Api.token != null) {
      try {
        await Api.call('me');
        signed = true;
      } catch (_) {
        Api.token = null;
        await p.remove('nts_staff_token');
      }
    }
    if (mounted) setState(() => ready = true);
  }

  Future<void> onLogin(String t) async {
    Api.token = t;
    final p = await SharedPreferences.getInstance();
    await p.setString('nts_staff_token', t);
    setState(() => signed = true);
  }

  Future<void> logout() async {
    if (!kIsWeb) {
      await const MethodChannel('nts/pass_alerts').invokeMethod('session', null);
    }
    try {
      await Api.call('logout', method: 'POST');
    } catch (_) {}
    final p = await SharedPreferences.getInstance();
    await p.remove('nts_staff_token');
    final oldTok = Api.token;
    Api.token = null;
    setState(() => signed = false);
    if (mounted) setState(() => signed = false);
    if (!kIsWeb) {
      try {
        await const MethodChannel('nts/pass_alerts').invokeMethod('session', null);
      } catch (_) {}
    }
    if (oldTok != null) {
      try {
        final r = http.Request('POST', Uri.parse('$apiBase/logout'));
        r.headers['Authorization'] = 'Bearer $oldTok';
        await Api.client.send(r).timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: L.lang,
    builder: (_, __, ___) => MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: _webPhoneShell,
    title: 'RGUKT Staff Outpass',
    theme: ThemeData(
      useMaterial3: true,
      splashFactory: InkSparkle.splashFactory,
      splashColor: teal.withValues(alpha: .12),
      highlightColor: teal.withValues(alpha: .05),
      colorScheme: ColorScheme.fromSeed(
        seedColor: teal,
        primary: teal,
        surface: Colors.white,
        error: const Color(0xFFDC2626),
      ),
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarTheme(
        backgroundColor: crimson,
        foregroundColor: Colors.white,
        iconTheme: IconThemeData(color: Colors.white),
        actionsIconTheme: IconThemeData(color: Colors.white),
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          fontFamily: 'CampusSans',
        ),
        scrolledUnderElevation: 0,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        titleTextStyle: const TextStyle(
          color: ink,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          fontFamily: 'CampusSans',
        ),
        contentTextStyle: const TextStyle(
          color: muted,
          fontSize: 14,
          height: 1.45,
          fontFamily: 'CampusSans',
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        behavior: SnackBarBehavior.floating,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: teal,
        headerForegroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: teal,
          side: const BorderSide(color: Color(0xFFCBD5E1)),
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: teal,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: Color(0xFFFEE2E2),
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: teal,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: teal, width: 1.6),
        ),
      ),

      fontFamily: 'CampusSans',
      fontFamilyFallback: const ['CampusTelugu'],
      chipTheme: ChipThemeData(
        selectedColor: const Color(0xFFFEE2E2),
        backgroundColor: Colors.white,
        showCheckmark: true,
        side: const BorderSide(color: Color(0xFFCBD5E1)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    home: !ready
        ? const Scaffold(
            body: SafeArea(
              child: _RguktLogoLoader(size: 80, label: 'RGUKT RK Valley'),
            ),
          )
        : signed
        ? StaffHome(onLogout: logout)
        : StaffLogin(onLogin: onLogin),
  ),
  );
}

class StaffLogin extends StatefulWidget {
  final Future<void> Function(String) onLogin;
  const StaffLogin({super.key, required this.onLogin});
  @override
  State<StaffLogin> createState() => _StaffLoginState();
}

class _StaffLoginState extends State<StaffLogin> {
  final mobile = TextEditingController(), code = TextEditingController();
  bool busy = false, hide = true;
  Future<void> login() async {
    setState(() => busy = true);
    try {
      final x = await Api.call(
        'staff/login',
        method: 'POST',
        body: {'mobile': mobile.text.trim(), 'passcode': code.text},
      );
      await widget.onLogin(x['token']);
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    body: SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 270),
              decoration: const BoxDecoration(
                image: DecorationImage(
                  image: AssetImage('assets/images/login_campus.jpg'),
                  fit: BoxFit.cover,
                ),
              ),
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  24,
                  MediaQuery.paddingOf(c).top + 18,
                  24,
                  24,
                ),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x44132F35),
                      Color(0x10132F35),
                      Color(0xF012322F),
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        logo(size: 54),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .92),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: _langPill(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 82),
                    const Text(
                      'RGUKT RK Valley',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        letterSpacing: -1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      L.t('సిబ్బంది అవుట్‌పాస్', 'Staff Outpass'),
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  Text(
                    L.t('స్వాగతం', 'Welcome'),
                    style: const TextStyle(
                      color: ink,
                      fontSize: 29,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    L.t(
                      'మీ మొబైల్ నంబర్, పాస్‌కోడ్ నమోదు చేయండి.',
                      'Enter your mobile number and passcode.',
                    ),
                    style: const TextStyle(color: muted, height: 1.45),
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: mobile,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    decoration: InputDecoration(
                      labelText: L.t('మొబైల్ నంబర్', 'Mobile number'),
                      prefixIcon: const Icon(Icons.phone_iphone_rounded),
                      counterText: '',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: code,
                    obscureText: hide,
                    decoration: InputDecoration(
                      labelText: L.t('పాస్‌కోడ్', 'Passcode'),
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        icon: Icon(
                          hide
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => hide = !hide),
                      ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton(
                      onPressed: busy ? null : login,
                      child: busy
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Text(
                              L.t('లాగిన్', 'Sign in'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 17),
                  Center(
                    child: Text(
                      L.t(
                        'సహాయం కావాలా? మీ విభాగాధిపతిని సంప్రదించండి.',
                        'Need help? Contact your Head of Department.',
                      ),
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class StaffHome extends StatefulWidget {
  final Future<void> Function() onLogout;
  const StaffHome({super.key, required this.onLogout});
  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> with WidgetsBindingObserver {
  static const alerts = MethodChannel("nts/pass_alerts");
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) load();
  }

  String? alertSession = '';
  Timer? refreshTimer;
  @override
  void dispose() {
    refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    alerts.setMethodCallHandler(null);
    super.dispose();
  }

  int tab = 0;
  String historyFilter = 'all';
  bool busy = true;
  bool switchingTab = false;

  void _switchTab(int v) {
    if (v == tab) return;
    setState(() {
      tab = v;
      switchingTab = true;
    });
    Future<void>.delayed(const Duration(milliseconds: 260), () {
      if (mounted) setState(() => switchingTab = false);
    });
  }
  Map<String, dynamic> me = {};
  List<dynamic> passes = [];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!kIsWeb) {
      alerts.setMethodCallHandler((call) async {
        if (call.method == 'updated' && mounted) await load();
      });
    }
    load();
    refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) => load());
  }

  bool get _hasPhoto => (me['photo_url'] ?? '').toString().trim().isNotEmpty;

  Future<void> load() async {
    try {
      final x = await Future.wait([Api.call('me'), Api.call('outpasses')]);
      if (!mounted) return;
      final recipient = Api.token;
      if (!kIsWeb && recipient != alertSession) {
        await const MethodChannel('nts/pass_alerts')
            .invokeMethod('session', recipient);
        alertSession = recipient;
      }
      if (mounted) {
        setState(() {
          me = x[0]['user'];
          passes = x[1]['outpasses'];
          busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, e);
      }
    }
  }

  Widget _photoGateScreen() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
    children: [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: crimson.withValues(alpha: .22)),
          boxShadow: [
            BoxShadow(
              color: ink.withValues(alpha: .06),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: crimson.withValues(alpha: .12),
                  child: const Icon(
                    Icons.face_retouching_natural_rounded,
                    color: crimson,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    L.t('ప్రొఫైల్ ఫోటో తప్పనిసరి', 'Profile Photo Required'),
                    style: const TextStyle(
                      color: ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              L.t(
                'గేట్ వద్ద ఫేస్ స్కాన్ ధృవీకరణ కోసం మీ స్పష్టమైన ఫోటోను అప్‌లోడ్ చేయండి. ఫోటో అప్‌లోడ్ చేసిన తర్వాత మాత్రమే యాప్‌ను ఉపయోగించగలరు.',
                'Upload a clear photo of yourself for Gate Security face verification. You must upload your photo before using the app or requesting an outpass.',
              ),
              style: const TextStyle(color: muted, fontSize: 13.5, height: 1.45),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: paper,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    L.t('ఫోటో మార్గదర్శకాలు', 'Photo Guidelines'),
                    style: const TextStyle(
                      color: ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final tip in [
                    L.t(
                      'ముఖం నేరుగా కెమెరా వైపు స్పష్టంగా కనిపించాలి',
                      'Look straight at the camera with your full face visible',
                    ),
                    L.t(
                      'మంచి వెలుతురులో, మాస్క్, టోపీ లేదా కళ్లద్దాలు లేకుండా తీయండి',
                      'Good lighting — no mask, cap, or sunglasses',
                    ),
                    L.t(
                      'సాధారణ నేపథ్యంతో మీ ఫోటో మాత్రమే ఉండాలి',
                      'Plain background with only you in the frame',
                    ),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.check_circle_rounded,
                              size: 15,
                              color: forest,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tip,
                              style: const TextStyle(
                                color: ink,
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: uploadingPhoto ? null : _uploadMyPhoto,
                icon: Icon(
                  uploadingPhoto
                      ? Icons.hourglass_top_rounded
                      : Icons.photo_camera_rounded,
                ),
                label: Text(
                  uploadingPhoto
                      ? L.t('అప్‌లోడ్ అవుతోంది…', 'Uploading…')
                      : L.t('ఫోటో అప్‌లోడ్ చేయండి', 'Upload Profile Photo'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: uploadingPhoto ? null : widget.onLogout,
                icon: const Icon(Icons.logout_rounded, size: 17),
                label: Text(L.t('లాగౌట్', 'Sign out')),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      backgroundColor: crimson,
      foregroundColor: Colors.white,
      titleSpacing: 14,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: logo(size: 30),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'RGUKT RK VALLEY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
                Text(
                  'NTS Outpass',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .84),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        _langPill(onDark: true),
        IconButton(
          tooltip: L.t('రిఫ్రెష్', 'Refresh'),
          visualDensity: VisualDensity.compact,
          onPressed: load,
          icon: const Icon(Icons.refresh_rounded, color: Colors.white),
        ),
        IconButton(
          tooltip: L.t('లాగౌట్', 'Sign out'),
          visualDensity: VisualDensity.compact,
          onPressed: widget.onLogout,
          icon: const Icon(Icons.logout_rounded, color: Colors.white),
        ),
        const SizedBox(width: 10),
      ],
    ),
    body: (busy || switchingTab)
        ? const _RguktLogoLoader(size: 74)
        : !_hasPhoto
        ? _photoGateScreen()
        : RefreshIndicator(
            onRefresh: load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
              children: tab == 0
                  ? _overview()
                  : tab == 1
                  ? _history()
                  : _profile(),
            ),
          ),
    bottomNavigationBar: !_hasPhoto
        ? null
        : NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: _switchTab,
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.space_dashboard_outlined),
          selectedIcon: const Icon(Icons.space_dashboard),
          label: L.t('హోమ్', 'Home'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.receipt_long_outlined),
          selectedIcon: const Icon(Icons.receipt_long),
          label: L.t('నా పాస్‌లు', 'My passes'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.person_outline_rounded),
          selectedIcon: const Icon(Icons.person_rounded),
          label: L.t('నా వివరాలు', 'Profile'),
        ),
      ],
    ),
  );
  List<Widget> _overview() {
    final active = passes
        .where((e) => ['pending', 'approved', 'out'].contains(e['status']))
        .toList();
    return [
      _campusHero(
        'valley_gate',
        '${me['name'] ?? L.t('స్వాగతం', 'Welcome')}',
        '${me['department'] ?? 'RGUKT RK Valley'}',
      ),
      const SizedBox(height: 24),
      if (active.isNotEmpty) ...[
        Text(
          L.t('ప్రస్తుత అవుట్‌పాస్', 'Active outpass'),
          style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 22),
        ),
        const SizedBox(height: 12),
        PassCard(pass: active.first, onChange: load),
      ] else ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: crimson.withValues(alpha: .22)),
            boxShadow: [
              BoxShadow(
                color: crimson.withValues(alpha: .08),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: crimson.withValues(alpha: .10),
                child: const Icon(
                  Icons.confirmation_number_outlined,
                  size: 32,
                  color: crimson,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                L.t('అవుట్‌పాస్ కోసం దరఖాస్తు చేయండి', 'Apply for Outpass'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ink,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                L.t(
                  'ప్రస్తుతం యాక్టివ్ పాస్ లేదు. కొత్త అభ్యర్థన పంపండి.',
                  'No active pass right now. Submit a new outpass request.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: muted,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    if (!_hasPhoto) {
                      setState(() {});
                      return;
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => RequestPage(onDone: load)),
                    ).then((_) => load());
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: Text(
                    L.t('కొత్త పాస్ కోరండి', 'Request new pass'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  List<Widget> _history() {
    final filtered = passes.where((e) {
      final st = '${e['status']}';
      return switch (historyFilter) {
        'active' => ['pending', 'approved', 'out'].contains(st),
        'returned' => st == 'returned',
        'cancelled' => st == 'cancelled',
        'rejected' => st == 'rejected',
        _ => true,
      };
    }).toList();
    return [
      Text(
        L.t('నా అవుట్‌పాస్‌లు', 'My outpasses'),
        style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: ink),
      ),
      const SizedBox(height: 6),
      Text(
        L.t(
          'మీ అభ్యర్థనలు, అనుమతులు ఇక్కడ చూడండి.',
          'Track your outpass requests and approvals here.',
        ),
        style: const TextStyle(color: muted),
      ),
      const SizedBox(height: 14),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final opt in [
              ('all', L.t('అన్నీ', 'All')),
              ('active', L.t('యాక్టివ్', 'Active')),
              ('returned', L.t('పూర్తయినవి', 'Completed')),
              ('cancelled', L.t('రద్దయినవి', 'Cancelled')),
              ('rejected', L.t('తిరస్కరించినవి', 'Declined')),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(opt.$2),
                  selected: historyFilter == opt.$1,
                  onSelected: (_) => setState(() => historyFilter = opt.$1),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (filtered.isEmpty)
        panel(
          child: Text(
            passes.isEmpty
                ? L.t('ఇంకా పాస్‌లు లేవు.', 'No passes yet.')
                : L.t('ఈ ఫిల్టర్‌లో పాస్‌లు లేవు.', 'No passes in this filter.'),
            style: const TextStyle(color: muted),
          ),
        ),
      ...filtered.map(
        (e) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: PassCard(pass: e, onChange: load),
        ),
      ),
    ];
  }
  bool uploadingPhoto = false;

  Future<void> _editMyEmail() async {
    final ctrl = TextEditingController(text: '${me['email'] ?? ''}'.trim());
    var saving = false;
    String? err;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dc) => StatefulBuilder(
        builder: (dc, setDlg) => AlertDialog(
          title: Text(L.t('ఇమెయిల్ మార్చండి', 'Edit Email')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.emailAddress,
                autofocus: true,
                enabled: !saving,
                decoration: InputDecoration(
                  labelText: L.t('ఇమెయిల్ (ఐచ్ఛికం)', 'Email (optional)'),
                  hintText: 'name@rguktrkv.ac.in',
                  prefixIcon: const Icon(Icons.email_outlined),
                  errorText: err,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dc, false),
              child: Text(L.t('రద్దు', 'Cancel')),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDlg(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        await Api.call(
                          'me/email',
                          method: 'POST',
                          body: {'email': ctrl.text.trim()},
                        );
                        if (dc.mounted) Navigator.pop(dc, true);
                      } catch (e) {
                        if (dc.mounted) {
                          setDlg(() {
                            saving = false;
                            err = friendlyError(e);
                          });
                        }
                      }
                    },
              child: Text(
                saving
                    ? L.t('సేవ్ అవుతోంది…', 'Saving…')
                    : L.t('సేవ్ చేయండి', 'Save'),
              ),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await load();
      if (mounted) {
        toast(context, L.t('ఇమెయిల్ అప్‌డేట్ అయింది', 'Email updated'));
      }
    }
  }

  Future<void> _uploadMyPhoto() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (picked == null || picked.files.single.bytes == null) return;
      if (mounted) setState(() => uploadingPhoto = true);
      final file = picked.files.single;
      final ext = (file.extension ?? 'jpg').toLowerCase();
      final res = await Api.call(
        'me/photo',
        method: 'POST',
        body: {'image': base64Encode(file.bytes!), 'ext': ext},
      );
      if (mounted && res['photo_url'] != null) {
        setState(() => me['photo_url'] = res['photo_url']);
      }
      await load();
      if (mounted) toast(context, L.t('ఫోటో అప్‌డేట్ అయింది', 'Profile photo updated'));
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => uploadingPhoto = false);
    }
  }

  List<Widget> _profile() => [
    Text(
      L.t('నా వివరాలు', 'My profile'),
      style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: ink),
    ),
    const SizedBox(height: 22),
    panel(
      child: Column(
        children: [
          Stack(
            children: [
              _staffAvatar(me['photo_url'], '${me['name'] ?? ''}', radius: 42),
              Positioned(
                right: 0,
                bottom: 0,
                child: InkWell(
                  onTap: uploadingPhoto ? null : _uploadMyPhoto,
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: teal,
                    child: uploadingPhoto
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.camera_alt_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: uploadingPhoto ? null : _uploadMyPhoto,
            icon: const Icon(Icons.upload_rounded, size: 17),
            label: Text(
              uploadingPhoto
                  ? L.t('అప్‌లోడ్ అవుతోంది…', 'Uploading…')
                  : L.t('ప్రొఫైల్ ఫోటో మార్చండి', 'Upload / change photo'),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '${me['name'] ?? ''}',
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${me['designation'] ?? ''}',
            style: const TextStyle(color: muted),
          ),
          const Divider(height: 35),
          _line(
            Icons.badge_outlined,
            L.t('ఉద్యోగి ID', 'Employee ID'),
            '${me['employee_no'] ?? '—'}',
          ),
          _line(
            Icons.phone_outlined,
            L.t('మొబైల్', 'Mobile'),
            '${me['mobile'] ?? '—'}',
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _editMyEmail,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.email_outlined, size: 22, color: teal),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          L.t('ఇమెయిల్', 'Email'),
                          style: const TextStyle(color: muted, fontSize: 13),
                        ),
                        Text(
                          (me['email'] ?? '').toString().trim().isNotEmpty
                              ? '${me['email']}'
                              : L.t(
                                  'ఇమెయిల్ జోడించడానికి నొక్కండి',
                                  'Tap to add email',
                                ),
                          style: TextStyle(
                            color: (me['email'] ?? '').toString().trim().isNotEmpty
                                ? ink
                                : muted,
                            fontWeight: FontWeight.w700,
                            fontSize: 15.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: crimson.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: crimson.withValues(alpha: .25)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.edit_outlined, size: 14, color: crimson),
                        const SizedBox(width: 4),
                        Text(
                          (me['email'] ?? '').toString().trim().isNotEmpty
                              ? L.t('మార్చండి', 'Edit')
                              : L.t('జోడించండి', 'Add'),
                          style: const TextStyle(
                            color: crimson,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          _line(
            Icons.apartment_outlined,
            L.t('విభాగం', 'Department'),
            '${me['department'] ?? '—'}',
          ),
          const Divider(height: 28),
          Row(
            children: [
              const Icon(Icons.translate_rounded, color: teal, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  L.t('భాష / Language', 'Language'),
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'te', label: Text('తెలుగు')),
                  ButtonSegment(value: 'en', label: Text('English')),
                ],
                selected: {L.lang.value},
                onSelectionChanged: (s) => L.set(s.first),
              ),
            ],
          ),
        ],
      ),
    ),
  ];
  Widget _line(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      children: [
        Icon(icon, color: teal, size: 21),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: muted, fontSize: 11)),
              Text(
                value,
                style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class PassCard extends StatelessWidget {
  final dynamic pass;
  final VoidCallback onChange;
  const PassCard({super.key, required this.pass, required this.onChange});
  @override
  Widget build(BuildContext c) {
    final st = '${pass['status']}';
    final end = DateTime.tryParse('${pass['expected_return_at']}+05:30');
    final overdueOut =
        st == 'out' && end != null && !end.isAfter(DateTime.now());
    final active =
        ['approved', 'out'].contains(st) &&
        end != null &&
        end.isAfter(DateTime.now());
    final color = overdueOut
        ? const Color(0xFFDC2626)
        : active
        ? forest
        : switch (st) {
            'pending' => terracotta,
            'returned' => ink,
            'cancelled' => muted,
            'rejected' => const Color(0xFFDC2626),
            _ => const Color(0xFF475569),
          };
    final icon = overdueOut
        ? Icons.warning_amber_rounded
        : active
        ? Icons.verified_rounded
        : switch (st) {
            'pending' => Icons.schedule_rounded,
            'returned' => Icons.task_alt_rounded,
            'cancelled' => Icons.cancel_outlined,
            'rejected' => Icons.block_rounded,
            _ => Icons.history_rounded,
          };
    final qrPayload = '${pass['qr_payload'] ?? ''}'.trim();
    final qrPhase = '${pass['qr_phase'] ?? ''}'.trim();
    final state = overdueOut
        ? L.t('సమయం మించిపోయింది · బయట ఉన్నారు', 'OVERDUE · OUTSIDE CAMPUS')
        : st == 'out'
        ? L.t('క్యాంపస్ వెలుపల ఉన్నారు', 'OUTSIDE CAMPUS')
        : active
        ? L.t('చెల్లుబాటులో ఉంది', 'VALID PASS')
        : {
                'pending': L.t('అనుమతి కోసం వేచి ఉంది', 'AWAITING APPROVAL'),
                'rejected': L.t('అనుమతి నిరాకరించారు', 'DECLINED'),
                'cancelled': L.t('రద్దయింది', 'CANCELLED'),
                'returned': L.t('పూర్తయింది', 'COMPLETED'),
              }[st] ??
              L.t('గడువు ముగిసింది', 'EXPIRED');
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: .33)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(19),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color, Color.lerp(color, Colors.black, .3)!],
              ),
            ),
            child: Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white70, width: 2),
                  ),
                  child: _staffAvatar(
                    pass['staff_photo'],
                    '${pass['staff_name'] ?? ''}',
                    radius: 22,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'RGUKT RK VALLEY\nStaff outpass',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '#${pass['id']}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(icon, color: color, size: 18),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  state,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Builder(
                            builder: (_) {
                              final rt = '${pass['reason_type'] ?? 'personal'}'
                                  .toLowerCase();
                              final isOfficial = rt == 'official';
                              final rtColor = isOfficial ? crimson : terracotta;
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: rtColor.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: rtColor.withValues(alpha: .30),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isOfficial
                                          ? Icons.work_outline_rounded
                                          : Icons.person_outline_rounded,
                                      size: 13,
                                      color: rtColor,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        isOfficial
                                            ? L.t('అధికారికం (Official)', 'OFFICIAL')
                                            : L.t('వ్యక్తిగతం (Personal)', 'PERSONAL'),
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: rtColor,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${pass['purpose'] ?? ''}'.trim().isNotEmpty
                                ? '${pass['purpose']}'
                                : L.t('అవుట్‌పాస్', 'Outpass'),
                            style: const TextStyle(
                              color: ink,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${pass['staff_name'] ?? ''}',
                            style: const TextStyle(color: muted, fontSize: 13.5),
                          ),
                          if ('${pass['decision_note'] ?? ''}'
                              .trim()
                              .isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                '${L.t('గమనిక', 'Note')}: ${pass['decision_note']}',
                                style: TextStyle(
                                  color: color,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (qrPayload.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: qrPayload));
                          toast(
                            c,
                            L.t('QR కోడ్ కాపీ అయింది', 'QR code copied'),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: paper,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: color.withValues(alpha: .35),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: QrImageView(
                                  data: qrPayload,
                                  size: 110,
                                  padding: EdgeInsets.zero,
                                  backgroundColor: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    qrPhase == 'IN'
                                        ? L.t('ఇన్ QR', 'IN QR')
                                        : L.t('అవుట్ QR', 'OUT QR'),
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.copy_rounded,
                                    size: 11,
                                    color: muted,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const Divider(height: 20),
                Text(
                  '${L.t('కోరిన సమయం', 'Requested')}: ${dateText(pass['departure_at'])}  →  ${dateText(pass['expected_return_at'])}',
                  style: const TextStyle(
                    color: muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
                if (pass['checked_out_at'] != null ||
                    pass['checked_in_at'] != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${L.t('వాస్తవ గేట్ సమయం', 'Actual Gate')}: ${L.t('బయట', 'Out')} ${dateTextUtcIst(pass['checked_out_at'])}  ·  ${L.t('లోపల', 'In')} ${dateTextUtcIst(pass['checked_in_at'])}',
                    style: const TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
            ),
          ),
          if (pass['status'] == 'pending')
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    side: const BorderSide(color: Color(0xFFDC2626)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: c,
                      builder: (dc) => AlertDialog(
                        title: Text(L.t('పాస్ రద్దు చేయాలా?', 'Cancel outpass?')),
                        content: Text(
                          L.t(
                            'మీ అవుట్‌పాస్ అభ్యర్థన #${pass['id']} ను రద్దు చేయాలనుకుంటున్నారా?',
                            'Cancel your outpass request #${pass['id']}?',
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dc, false),
                            child: Text(L.t('వద్దు', 'No')),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                            ),
                            onPressed: () => Navigator.pop(dc, true),
                            child: Text(L.t('అవును, రద్దు చేయండి', 'Yes, cancel')),
                          ),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    try {
                      await Api.call(
                        'outpasses/${pass['id']}/cancel',
                        method: 'POST',
                      );
                      onChange();
                    } catch (e) {
                      if (c.mounted) toast(c, e);
                    }
                  },
                  icon: const Icon(Icons.cancel_outlined, size: 18),
                  label: Text(
                    L.t('పాస్ రద్దు చేయండి', 'Cancel pass'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class RequestPage extends StatefulWidget {
  final VoidCallback onDone;
  const RequestPage({super.key, required this.onDone});
  @override
  State<RequestPage> createState() => _RequestPageState();
}

class _RequestPageState extends State<RequestPage> {
  String? reasonType;
  final reasonCtrl = TextEditingController();
  late DateTime outAt = DateTime.now().add(const Duration(minutes: 5));
  late DateTime inAt = outAt.add(const Duration(hours: 1));
  bool busy = false;

  @override
  void dispose() {
    reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isOut) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = isOut ? outAt : inAt;
    final first = isOut ? today : DateTime(outAt.year, outAt.month, outAt.day);
    final last = isOut
        ? today.add(const Duration(days: 1))
        : today.add(const Duration(days: 365));
    final initial = current.isBefore(first)
        ? first
        : (current.isAfter(last) ? last : current);
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (d == null) return;
    setState(() {
      final updated = DateTime(
        d.year,
        d.month,
        d.day,
        current.hour,
        current.minute,
      );
      if (isOut) {
        outAt = updated;
        if (!inAt.isAfter(outAt)) {
          inAt = outAt.add(const Duration(hours: 1));
        }
      } else {
        inAt = updated;
      }
    });
  }

  Future<void> _pickTime(bool isOut) async {
    final current = isOut ? outAt : inAt;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (t == null) return;
    setState(() {
      final updated = DateTime(
        current.year,
        current.month,
        current.day,
        t.hour,
        t.minute,
      );
      if (isOut) {
        outAt = updated;
        if (!inAt.isAfter(outAt)) {
          inAt = outAt.add(const Duration(hours: 1));
        }
      } else {
        inAt = updated;
      }
    });
  }

  Future<void> submit() async {
    if (reasonType == null) {
      toast(
        context,
        L.t(
          'కారణ రకం (వ్యక్తిగతం / అధికారికం) ఎంచుకోండి',
          'Select Personal or Official reason category',
        ),
      );
      return;
    }
    final reason = reasonCtrl.text.trim();
    if (reason.isEmpty) {
      toast(context, L.t('వెళ్లే కారణం రాయండి', 'Enter reason for outpass'));
      return;
    }
    final now = DateTime.now();
    final maxOut = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(const Duration(days: 1, hours: 23, minutes: 59));
    if (outAt.isBefore(now.subtract(const Duration(minutes: 10))) ||
        outAt.isAfter(maxOut)) {
      toast(
        context,
        L.t(
          'బయలుదేరు సమయం ఇప్పటి నుండి రేపటి వరకు మాత్రమే ఉండాలి',
          'Out date & time must be between now and tomorrow',
        ),
      );
      return;
    }
    if (!inAt.isAfter(outAt)) {
      toast(
        context,
        L.t(
          'తిరిగి వచ్చే సమయం బయలుదేరు సమయం తర్వాత ఉండాలి',
          'In date & time must be after Out date & time',
        ),
      );
      return;
    }
    final fmt = DateFormat('yyyy-MM-dd HH:mm:ss');
    setState(() => busy = true);
    try {
      await Api.call(
        'outpasses',
        method: 'POST',
        body: {
          'reason_type': reasonType,
          'purpose': reason,
          'departure_at': fmt.format(outAt),
          'expected_return_at': fmt.format(inAt),
        },
      );
      widget.onDone();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _dtCard({
    required String label,
    required DateTime value,
    required VoidCallback onDate,
    required VoidCallback onTime,
  }) => panel(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: muted,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onDate,
                icon: const Icon(Icons.calendar_today_rounded, size: 17),
                label: Text(DateFormat('EEE, d MMM').format(value)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onTime,
                icon: const Icon(Icons.schedule_rounded, size: 17),
                label: Text(DateFormat('h:mm a').format(value)),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(L.t('కొత్త అవుట్‌పాస్', 'New outpass'))),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          L.t('కారణ రకం', 'Reason category'),
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: ink,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final opt in [
              (
                'personal',
                L.t('వ్యక్తిగతం\n(Personal)', 'Personal'),
                Icons.person_rounded,
                terracotta,
              ),
              (
                'official',
                L.t('అధికారికం\n(Official)', 'Official'),
                Icons.business_center_rounded,
                crimson,
              ),
            ]) ...[
              if (opt.$1 == 'official') const SizedBox(width: 12),
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => setState(() => reasonType = opt.$1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        color: reasonType == opt.$1
                            ? opt.$4.withValues(alpha: .10)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: reasonType == opt.$1
                              ? opt.$4
                              : const Color(0xFFCBD5E1),
                          width: reasonType == opt.$1 ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            opt.$3,
                            size: 26,
                            color: reasonType == opt.$1 ? opt.$4 : ink,
                          ),
                          const SizedBox(height: 8),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              opt.$2,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: reasonType == opt.$1 ? opt.$4 : ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 24),
        Text(
          L.t('కారణం వివరాలు', 'Reason details'),
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: ink,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: reasonCtrl,
          maxLines: 3,
          maxLength: 500,
          decoration: InputDecoration(
            hintText: L.t('వెళ్లే కారణం రాయండి', 'Enter reason for outpass'),
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          L.t('సమయం (రేపటి వరకు ముందుగా కోరవచ్చు)', 'Timings (up to 1 day in advance)'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: ink,
          ),
        ),
        const SizedBox(height: 12),
        _dtCard(
          label: L.t('బయలుదేరు తేదీ & సమయం (Out)', 'Out Date & Time'),
          value: outAt,
          onDate: () => _pickDate(true),
          onTime: () => _pickTime(true),
        ),
        const SizedBox(height: 12),
        _dtCard(
          label: L.t('తిరిగి వచ్చే తేదీ & సమయం (In)', 'In Date & Time'),
          value: inAt,
          onDate: () => _pickDate(false),
          onTime: () => _pickTime(false),
        ),
        const SizedBox(height: 26),
        SizedBox(
          height: 60,
          child: FilledButton(
            onPressed: busy ? null : submit,
            child: Text(
              busy
                  ? L.t('పంపుతోంది…', 'Submitting…')
                  : L.t('అనుమతి కోరండి', 'Submit request'),
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _campusHero(String image, String title, String subtitle) => Container(
  width: double.infinity,
  clipBehavior: Clip.antiAlias,
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(22),
    gradient: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [ink, Color(0xFF5B1822), crimson],
    ),
    boxShadow: [
      BoxShadow(
        color: ink.withValues(alpha: .16),
        blurRadius: 20,
        offset: const Offset(0, 10),
      ),
    ],
  ),
  child: Stack(
    children: [
      Positioned(
        right: -28,
        top: -28,
        child: CircleAvatar(
          radius: 66,
          backgroundColor: Colors.white.withValues(alpha: .07),
        ),
      ),
      Positioned(
        right: 40,
        bottom: -44,
        child: CircleAvatar(
          radius: 48,
          backgroundColor: Colors.white.withValues(alpha: .05),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .22),
                    ),
                  ),
                  child: Text(
                    L.t('RGUKT RK వ్యాలీ · సిబ్బంది', 'RGUKT RK VALLEY · STAFF'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.badge_outlined,
                  color: Colors.white.withValues(alpha: .72),
                  size: 20,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                height: 1.15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .85),
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ],
  ),
);


class _Shimmer extends StatefulWidget {
  final Widget child;
  const _Shimmer({required this.child});
  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      final slide = -1.2 + (_c.value * 2.4);
      return ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment(slide - 0.8, -0.2),
          end: Alignment(slide + 0.8, 0.2),
          colors: const [
            Color(0xFFE2E8F0),
            Color(0xFFF1F5F9),
            Color(0xFFE2E8F0),
          ],
          stops: const [0.1, 0.5, 0.9],
        ).createShader(bounds),
        child: child,
      );
    },
  );
}

class _SkelBox extends StatelessWidget {
  final double width;
  final double height;
  final double radius;
  const _SkelBox({
    this.width = double.infinity,
    required this.height,
    this.radius = 10,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: const Color(0xFFE2E8F0),
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

Widget _skelCard(Widget child) => Container(
  padding: const EdgeInsets.all(18),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0xFFE2E8F0)),
  ),
  child: _Shimmer(child: child),
);

class _RguktLogoLoader extends StatefulWidget {
  final double size;
  final String? label;
  const _RguktLogoLoader({this.size = 76, this.label});

  @override
  State<_RguktLogoLoader> createState() => _RguktLogoLoaderState();
}

class _RguktLogoLoaderState extends State<_RguktLogoLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1650),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              size: Size(widget.size, widget.size * 1.15),
              painter: _RguktLogoPainter(_c.value),
            ),
          ),
          if (widget.label != null) ...[
            const SizedBox(height: 14),
            Text(
              widget.label!,
              style: const TextStyle(
                color: ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RguktLogoPainter extends CustomPainter {
  final double progress;
  _RguktLogoPainter(this.progress);

  static Path _headPath(Size s) {
    final sx = s.width / 100.0;
    final sy = s.height / 120.0;
    return Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(50 * sx, 28 * sy),
          radius: 10.5 * sx,
        ),
      );
  }

  static Path _bodyPath(Size s) {
    final sx = s.width / 100.0;
    final sy = s.height / 120.0;
    return Path()
      ..moveTo(10 * sx, 4 * sy)
      ..cubicTo(22 * sx, 26 * sy, 36 * sx, 44 * sy, 50 * sx, 45 * sy)
      ..cubicTo(65 * sx, 45 * sy, 80 * sx, 27 * sy, 96 * sx, 6 * sy)
      ..cubicTo(84 * sx, 34 * sy, 68 * sx, 52 * sy, 61 * sx, 60 * sy)
      ..cubicTo(74 * sx, 72 * sy, 88 * sx, 92 * sy, 95 * sx, 110 * sy)
      ..lineTo(88 * sx, 112 * sy)
      ..cubicTo(76 * sx, 94 * sy, 63 * sx, 79 * sy, 50 * sx, 74 * sy)
      ..cubicTo(36 * sx, 81 * sy, 20 * sx, 98 * sy, 2 * sx, 118 * sy)
      ..cubicTo(11 * sx, 94 * sy, 24 * sx, 72 * sy, 37 * sx, 60 * sy)
      ..cubicTo(28 * sx, 50 * sy, 16 * sx, 32 * sy, 10 * sx, 4 * sy)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final head = _headPath(size);
    final body = _bodyPath(size);

    final ghostPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = crimson.withValues(alpha: .16);
    canvas.drawPath(body, ghostPaint);
    canvas.drawPath(head, ghostPaint);

    final outlineT = (progress / 0.55).clamp(0.0, 1.0);
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = crimson;
    for (final metric in body.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * outlineT), strokePaint);
    }
    for (final metric in head.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * outlineT), strokePaint);
    }

    final fillT = ((progress - 0.42) / 0.46).clamp(0.0, 1.0);
    if (fillT > 0) {
      final eased = Curves.easeInOut.transform(fillT);
      final fillAlpha = progress > 0.90
          ? (1.0 - ((progress - 0.90) / 0.10)).clamp(0.0, 1.0)
          : 1.0;
      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(
          0,
          size.height * (1.0 - eased),
          size.width,
          size.height * eased,
        ),
      );
      final fillPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = crimson.withValues(alpha: fillAlpha);
      canvas.drawPath(body, fillPaint);
      canvas.drawPath(head, fillPaint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _RguktLogoPainter old) => old.progress != progress;
}

class _StaffSkeleton extends StatelessWidget {
  final int tab;
  const _StaffSkeleton({required this.tab});

  @override
  Widget build(BuildContext context) {
    if (tab == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Shimmer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                _SkelBox(width: 150, height: 26, radius: 8),
                SizedBox(height: 8),
                _SkelBox(width: 210, height: 14, radius: 6),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ...List.generate(
            4,
            (_) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _skelCard(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        Expanded(child: _SkelBox(height: 18, radius: 8)),
                        SizedBox(width: 24),
                        _SkelBox(width: 78, height: 26, radius: 20),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const _SkelBox(width: 190, height: 14, radius: 6),
                    const SizedBox(height: 8),
                    const _SkelBox(width: 140, height: 12, radius: 6),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (tab == 2) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Shimmer(child: const _SkelBox(width: 140, height: 26, radius: 8)),
          const SizedBox(height: 16),
          _skelCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                _SkelBox(width: 180, height: 16, radius: 6),
                SizedBox(height: 16),
                _SkelBox(width: 150, height: 14, radius: 6),
                SizedBox(height: 16),
                _SkelBox(width: 210, height: 14, radius: 6),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Shimmer(child: const _SkelBox(height: 170, radius: 22)),
        const SizedBox(height: 14),
        _skelCard(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              _SkelBox(width: 190, height: 20, radius: 8),
              SizedBox(height: 10),
              _SkelBox(width: 240, height: 14, radius: 6),
              SizedBox(height: 16),
              _SkelBox(height: 54, radius: 14),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _skelCard(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              _SkelBox(width: 160, height: 18, radius: 6),
              SizedBox(height: 12),
              _SkelBox(width: 220, height: 14, radius: 6),
              SizedBox(height: 8),
              _SkelBox(width: 150, height: 14, radius: 6),
            ],
          ),
        ),
      ],
    );
  }
}
