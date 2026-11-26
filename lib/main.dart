import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:flutter/material.dart';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

const apiBase = 'https://api.haindava.app/nts-api';
const ink = Color(0xFF132F35),
    teal = Color(0xFF006758),
    paper = Color(0xFFF4F5EF),
    muted = Color(0xFF516467);
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const StaffApp());
}

class Api {
  static String? token;
  static final client = http.Client();
  static Future<Map<String, dynamic>> call(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final r = await http.Request(method, Uri.parse('$apiBase/$path'));
    r.headers['Content-Type'] = 'application/json';
    if (token != null) r.headers['Authorization'] = 'Bearer $token';
    if (body != null) r.body = jsonEncode(body);
    final res = await client.send(r).timeout(const Duration(seconds: 20));
    final data =
        jsonDecode(await res.stream.bytesToString()) as Map<String, dynamic>;
    if (res.statusCode >= 400)
      throw Exception(data['error'] ?? 'Request failed');
    return data;
  }
}

String dateText(dynamic raw) {
  if (raw == null) return '—';
  final d = DateTime.tryParse(raw.toString());
  return d == null ? raw.toString() : DateFormat('d MMM, h:mm a').format(d);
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
      'pending': const Color(0xFFCB8A20),
      'approved': teal,
      'out': const Color(0xFF2969AF),
      'returned': const Color(0xFF34836C),
      'rejected': const Color(0xFFC54F57),
    }[s] ??
    muted;
void toast(BuildContext c, Object e) {
  ScaffoldMessenger.of(c).showSnackBar(
    SnackBar(
      content: Text(e.toString().replaceFirst('Exception: ', '')),
      behavior: SnackBarBehavior.floating,
    ),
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
    borderRadius: BorderRadius.circular(24),
    boxShadow: [
      BoxShadow(
        color: ink.withValues(alpha: .055),
        blurRadius: 24,
        offset: const Offset(0, 8),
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
    await const MethodChannel('nts/pass_alerts').invokeMethod('session', null);
    try {
      await Api.call('logout', method: 'POST');
    } catch (_) {}
    final p = await SharedPreferences.getInstance();
    await p.remove('nts_staff_token');
    Api.token = null;
    setState(() => signed = false);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'RGUKT Staff Outpass',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: teal),
      scaffoldBackgroundColor: paper,
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: Color(0xFFCEE9DE),
        height: 72,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: teal,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),

      fontFamily: 'CampusSans',
      fontFamilyFallback: const ['CampusTelugu'],
      chipTheme: ChipThemeData(
        selectedColor: const Color(0xFFCDE9DA),
        backgroundColor: Colors.white,
        showCheckmark: true,
        side: const BorderSide(color: Color(0xFFBACBC2)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    home: !ready
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : signed
        ? StaffHome(onLogout: logout)
        : StaffLogin(onLogin: onLogin),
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
                  image: AssetImage('assets/images/library.webp'),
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
                    logo(size: 54),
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
                    const Text(
                      'సిబ్బంది అవుట్‌పాస్',
                      style: TextStyle(color: Colors.white, fontSize: 16),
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
                    'స్వాగతం / Welcome',
                    style: const TextStyle(
                      color: ink,
                      fontSize: 29,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'మీ మొబైల్ నంబర్, పాస్‌కోడ్ నమోదు చేయండి.',
                    style: TextStyle(color: muted, height: 1.45),
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: mobile,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    decoration: const InputDecoration(
                      labelText: 'మొబైల్ నంబర్',
                      prefixIcon: Icon(Icons.phone_iphone_rounded),
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: code,
                    obscureText: hide,
                    decoration: InputDecoration(
                      labelText: 'పాస్‌కోడ్',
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
                          : const Text(
                              'లాగిన్ / Sign in',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                  const SizedBox(height: 17),
                  const Center(
                    child: Text(
                      'సహాయం కావాలా? మీ విభాగాధిపతిని సంప్రదించండి.',
                      style: TextStyle(color: muted, fontSize: 12),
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
  bool busy = true;
  Map<String, dynamic> me = {};
  List<dynamic> passes = [];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    alerts.setMethodCallHandler((call) async {
      if (call.method == 'updated' && mounted) await load();
    });
    load();
    refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) => load());
  }

  Future<void> load() async {
    try {
      final x = await Future.wait([Api.call('me'), Api.call('outpasses')]);
      if (!mounted) return;
      final recipient = Api.token;
      if (recipient != alertSession) {
        await const MethodChannel('nts/pass_alerts')
            .invokeMethod('session', recipient);
        alertSession = recipient;
      }
      if (mounted)
        setState(() {
          me = x[0]['user'];
          passes = x[1]['outpasses'];
          busy = false;
        });
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      backgroundColor: paper,
      title: Row(
        children: [
          logo(size: 34),
          const SizedBox(width: 10),
          const Text(
            'NTS Outpass',
            style: TextStyle(
              color: ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: "Refresh",
          onPressed: load,
          icon: const Icon(Icons.refresh_rounded),
        ),
        IconButton(
          tooltip: "Sign out",
          onPressed: widget.onLogout,
          icon: const Icon(Icons.logout_rounded),
        ),
      ],
    ),
    body: busy
        ? const Center(child: CircularProgressIndicator())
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
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (v) => setState(() => tab = v),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.space_dashboard_outlined),
          selectedIcon: Icon(Icons.space_dashboard),
          label: 'హోమ్',
        ),
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          selectedIcon: Icon(Icons.receipt_long),
          label: 'నా పాస్‌లు',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline_rounded),
          selectedIcon: Icon(Icons.person_rounded),
          label: 'నా వివరాలు',
        ),
      ],
    ),
  );
  List<Widget> _overview() {
    final active = passes
        .where((e) => ['pending', 'approved', 'out'].contains(e['status']))
        .toList();
    final previous = passes
        .where((p) => active.isEmpty || p['id'] != active.first['id'])
        .take(3);
    return [
      _campusHero(
        'valley_gate',
        '${me['name'] ?? 'స్వాగతం'}',
        '${me['department'] ?? 'RGUKT RK Valley'}',
      ),
      const SizedBox(height: 24),
      const Text(
        'నా అవుట్‌పాస్',
        style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 24),
      ),
      const SizedBox(height: 12),
      if (active.isNotEmpty)
        PassCard(pass: active.first, onChange: load)
      else
        panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.confirmation_number_outlined,
                size: 36,
                color: teal,
              ),
              const SizedBox(height: 12),
              const Text(
                'ప్రస్తుతం పాస్ లేదు',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => RequestPage(onDone: load)),
                ).then((_) => load()),
                icon: const Icon(Icons.add),
                label: const Text(
                  'కొత్త పాస్ కోరండి',
                  style: TextStyle(fontSize: 19),
                ),
              ),
            ],
          ),
        ),
      if (previous.isNotEmpty) ...[
        const SizedBox(height: 24),
        Row(
          children: [
            const Expanded(
              child: Text(
                'గత పాస్‌లు',
                style: TextStyle(
                  color: ink,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => tab = 1),
              child: const Text('అన్నీ చూడండి'),
            ),
          ],
        ),
        ...previous.map(
          (p) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: PassCard(pass: p, onChange: load),
          ),
        ),
      ],
    ];
  }

  List<Widget> _history() => [
    const Text(
      'నా అవుట్‌పాస్‌లు',
      style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: ink),
    ),
    const SizedBox(height: 6),
    const Text(
      'మీ అభ్యర్థనలు, అనుమతులు ఇక్కడ చూడండి.',
      style: TextStyle(color: muted),
    ),
    const SizedBox(height: 20),
    if (passes.isEmpty)
      panel(
        child: const Text('ఇంకా పాస్‌లు లేవు.', style: TextStyle(color: muted)),
      ),
    ...passes.map(
      (e) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: PassCard(pass: e, onChange: load),
      ),
    ),
  ];
  List<Widget> _profile() => [
    const Text(
      'My profile',
      style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: ink),
    ),
    const SizedBox(height: 22),
    panel(
      child: Column(
        children: [
          logo(),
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
            'Employee ID',
            '${me['employee_no'] ?? '—'}',
          ),
          _line(Icons.phone_outlined, 'Mobile', '${me['mobile'] ?? '—'}'),
          _line(
            Icons.apartment_outlined,
            'Department',
            '${me['department'] ?? '—'}',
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
    final end = DateTime.tryParse('${pass['expected_return_at']}+05:30');
    final active =
        ['approved', 'out'].contains(pass['status']) &&
        end != null &&
        end.isAfter(DateTime.now());
    final color = active ? const Color(0xFF126C45) : const Color(0xFF9D3343);
    final pending = pass['status'] == 'pending';
    final state = active
        ? 'చెల్లుబాటులో ఉంది'
        : {
                'pending': 'అనుమతి కోసం వేచి ఉంది',
                'rejected': 'అనుమతి నిరాకరించారు',
                'cancelled': 'రద్దయింది',
                'returned': 'గడువు ముగిసింది',
              }[pass['status']] ??
              'చెల్లుబాటులో లేదు';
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
                logo(size: 42),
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
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      active
                          ? Icons.verified
                          : pending
                          ? Icons.schedule
                          : Icons.block,
                      color: color,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state,
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                Text(
                  '${pass['destination']}',
                  style: const TextStyle(
                    color: ink,
                    fontSize: 31,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${pass['staff_name'] ?? ''}',
                  style: const TextStyle(color: muted, fontSize: 15),
                ),
                const Divider(height: 24),
                if (!pending)
                  Text(
                    'గడువు  ·  ${dateText(pass['expected_return_at'])}',
                    style: const TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          if (pass['status'] == 'pending')
            TextButton(
              onPressed: () async {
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
              child: const Text('రద్దు చేయండి', style: TextStyle(color: ink)),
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
  List<String> places = [];
  String? place;
  int minutes = 30;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final x = await Api.call('destinations');
      if (mounted)
        setState(
          () => places = (x['destinations'] as List)
              .map((e) => '${e['name']}')
              .toList(),
        );
    } catch (e) {
      if (mounted) toast(context, e);
    }
  }

  Future<void> submit() async {
    if (place == null) {
      toast(context, 'వెళ్లే ఊరిని ఎంచుకోండి');
      return;
    }
    setState(() => busy = true);
    try {
      await Api.call(
        'outpasses',
        method: 'POST',
        body: {'destination': place, 'duration_minutes': minutes},
      );
      widget.onDone();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: const Text('కొత్త అవుట్‌పాస్')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'ఎక్కడికి వెళ్తున్నారు?',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: ink,
          ),
        ),
        const SizedBox(height: 18),
        if (places.isEmpty)
          TextButton(
            onPressed: load,
            child: const Text('స్థలాలను లోడ్ చేయండి'),
          ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: places
              .map(
                (p) => ChoiceChip(
                  label: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(p, style: const TextStyle(fontSize: 21)),
                  ),
                  selected: place == p,
                  onSelected: (_) => setState(() => place = p),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 32),
        const Text(
          'ఎంత సమయం కావాలి?',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: ink,
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [30, 60, 120, 180, 240, 300]
              .map(
                (m) => ChoiceChip(
                  label: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      m == 30
                          ? '30 నిమిషాలు'
                          : m == 60
                          ? '1 గంట'
                          : '${m ~/ 60} గంటలు',
                      style: const TextStyle(fontSize: 20),
                    ),
                  ),
                  selected: minutes == m,
                  onSelected: (_) => setState(() => minutes = m),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 28),
        const Text(
          'HOD అనుమతి ఇచ్చిన సమయం నుండి గడువు ప్రారంభమవుతుంది.',
          style: TextStyle(fontSize: 17, color: muted),
        ),
        const SizedBox(height: 28),
        SizedBox(
          height: 64,
          child: FilledButton(
            onPressed: busy ? null : submit,
            child: Text(
              busy ? 'పంపుతోంది…' : 'అనుమతి కోరండి',
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _campusHero(String image, String title, String subtitle) => ClipRRect(
  borderRadius: BorderRadius.circular(22),
  child: Container(
    constraints: const BoxConstraints(minHeight: 170),
    width: double.infinity,
    decoration: BoxDecoration(
      image: DecorationImage(
        image: AssetImage('assets/images/$image.webp'),
        fit: BoxFit.cover,
      ),
    ),
    child: Container(
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.fromLTRB(22, 64, 22, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xC0092725)],
          stops: [0.32, 1],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              height: 1.15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    ),
  ),
);
