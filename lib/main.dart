import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:another_telephony/telephony.dart';
import 'package:permission_handler/permission_handler.dart';

// ================= BRANDING: change these to rebrand the app =================
const String kAppName = 'PayNova';      // shown on home screen, receipt
const String? kFontFamily = null;       // e.g. 'MyFont' after adding it in pubspec.yaml
const Color kBlue = Color(0xFF1A73E8);  // main/primary colour
const Color kGreen = Color(0xFF1E8E3E); // success screen colour
const Color kRed = Color(0xFFD93025);   // failed screen colour
// =============================================================================

// ---------- Other colors ----------
const kGrey = Color(0xFFF1F3F4);
const kText = Color(0xFF202124);
const kSub = Color(0xFF5F6368);

const avatarColors = [
  Color(0xFF1A73E8),
  Color(0xFFE8710A),
  Color(0xFF1E8E3E),
  Color(0xFFA142F4),
  Color(0xFFD93025),
  Color(0xFF129EAF),
];

Color colorFor(String s) =>
    avatarColors[s.codeUnits.fold<int>(0, (a, b) => a + b) % avatarColors.length];

String two(int n) => n.toString().padLeft(2, '0');

String fmtDate(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${d.day} ${m[d.month - 1]} ${d.year}, $h:${two(d.minute)} ${d.hour >= 12 ? 'pm' : 'am'}';
}

String money(double a) =>
    a == a.roundToDouble() ? a.toStringAsFixed(0) : a.toStringAsFixed(2);

// ---------- Demo data (no real money) ----------
class Txn {
  final String name, upi, id, note;
  final double amount;
  final DateTime time;
  final bool success;
  Txn(this.name, this.upi, this.amount, this.time, this.success, this.id, this.note);
}

class Store {
  static double balance = 5000;
  static final List<Txn> txns = [];
}

const List<List<String>> contacts = [
  ['Rahul', 'rahul@upi'],
  ['Priya', 'priya@upi'],
  ['Amit', 'amit@upi'],
  ['Sneha', 'sneha@upi'],
  ['Mom', 'mom@upi'],
  ['Dad', 'dad@upi'],
  ['Karan', 'karan@upi'],
  ['Neha', 'neha@upi'],
];

// ---------- Direct SMS helper ----------
final Telephony telephony = Telephony.instance;

String? extractPhoneFromUpi(String upi) {
  final match = RegExp(r'(\d{10})').firstMatch(upi);
  return match?.group(1);
}

Future<void> sendDirectPaymentSms(BuildContext context, Txn txn) async {
  final phone = extractPhoneFromUpi(txn.upi);
  if (phone == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No 10-digit mobile number found in UPI ID')),
      );
    }
    return;
  }

  final status = await Permission.sms.request();
  if (!status.isGranted) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('SMS permission denied')),
      );
    }
    return;
  }

  final message =
      'Payment received: Rs.${money(txn.amount)} from State Bank of India A/c XXXX4821. '
      'UPI Ref No: ${txn.id}.';

  try {
    await telephony.sendSms(
      to: '+91$phone',
      message: message,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('SMS sent directly to +91$phone')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to send SMS: $e')),
      );
    }
  }
}

void main() => runApp(const GPayApp());

class GPayApp extends StatelessWidget {
  const GPayApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: kAppName,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: kFontFamily,
          colorScheme: ColorScheme.fromSeed(seedColor: kBlue),
          scaffoldBackgroundColor: Colors.white,
          appBarTheme: const AppBarTheme(
            backgroundColor: Colors.white,
            foregroundColor: kText,
            elevation: 0,
            scrolledUnderElevation: 0,
          ),
        ),
        home: const HomePage(),
      );
}

class Avatar extends StatelessWidget {
  final String name;
  final double r;
  const Avatar(this.name, {super.key, this.r = 28});
  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: r,
        backgroundColor: colorFor(name),
        child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
            style: TextStyle(color: Colors.white, fontSize: r * 0.8)),
      );
}

// ======================= HOME =======================
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Future<void> _pay(String name, String upi, double? fixed,
      {String note = '', bool scanned = false}) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => PayPage(
                name: name, upi: upi, fixed: fixed, note: note, scanned: scanned)));
    if (mounted) setState(() {});
  }

  Future<void> _scan() async {
    final r = await Navigator.push<Map<String, String>>(
        context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (r == null || !mounted) return;
    final am = r['am'] != null ? double.tryParse(r['am']!) : null;
    _pay(r['name']!, r['upi']!, (am != null && am > 0) ? am : null,
        note: r['tn'] ?? '', scanned: true);
  }

  Future<void> _pickContact() async {
    final c = await showModalBottomSheet<List<String>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final c in contacts)
            ListTile(
              leading: Avatar(c[0], r: 22),
              title: Text(c[0]),
              subtitle: Text(c[1]),
              onTap: () => Navigator.pop(ctx, c),
            ),
        ]),
      ),
    );
    if (c != null) _pay(c[0], c[1], null);
  }

  Future<void> _payPhone() async {
    final ctrl = TextEditingController();
    final num = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Pay phone number'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          decoration: const InputDecoration(prefixText: '+91 ', hintText: '10-digit number'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
              onPressed: () {
                if (ctrl.text.length == 10) Navigator.pop(ctx, ctrl.text);
              },
              child: const Text('Continue')),
        ],
      ),
    );
    if (num != null) _pay(num, '$num@upi', null);
  }

  Future<void> _balance() async {
    final ok = await askPin(context);
    if (ok != true || !mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Account balance'),
        content: Text('₹${Store.balance.toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w500)),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  Widget _action(IconData icon, String label, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: kGrey, shape: BoxShape.circle),
              child: Icon(icon, color: kBlue, size: 28),
            ),
            const SizedBox(height: 8),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: kText)),
          ]),
        ),
      );

  Widget _tile(IconData icon, String text, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Material(
          color: kGrey,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Icon(icon, color: kBlue),
                const SizedBox(width: 16),
                Expanded(
                    child: Text(text,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500))),
                const Icon(Icons.chevron_right, color: kSub),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 14, 16, 0),
            child: Text(kAppName,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w500, color: kBlue)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(children: [
              Expanded(
                child: GestureDetector(
                  onTap: _pickContact,
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                        color: kGrey, borderRadius: BorderRadius.circular(28)),
                    child: const Row(children: [
                      Icon(Icons.search, color: kSub),
                      SizedBox(width: 12),
                      Text('Pay by name or phone number',
                          style: TextStyle(color: kSub, fontSize: 16)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const CircleAvatar(
                  radius: 22,
                  backgroundColor: kBlue,
                  child: Text('Y', style: TextStyle(color: Colors.white, fontSize: 18))),
            ]),
          ),
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _action(Icons.qr_code_scanner, 'Scan any\nQR code', _scan),
              _action(Icons.people_alt_outlined, 'Pay\ncontacts', _pickContact),
              _action(Icons.dialpad, 'Pay phone\nnumber', _payPhone),
              _action(Icons.receipt_long_outlined, 'Transaction\nhistory', () async {
                await Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const HistoryPage()));
              }),
            ]),
          ),
          const SizedBox(height: 28),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('People',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: kText)),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 16,
              childAspectRatio: 0.85,
              children: [
                for (final c in contacts)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _pay(c[0], c[1], null),
                    child: Column(children: [
                      Avatar(c[0]),
                      const SizedBox(height: 8),
                      Text(c[0], style: const TextStyle(fontSize: 13, color: kText)),
                    ]),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _tile(Icons.account_balance_outlined, 'Check bank balance', _balance),
          _tile(Icons.history, 'Show transaction history', () async {
            await Navigator.push(
                context, MaterialPageRoute(builder: (_) => const HistoryPage()));
          }),
        ]),
      ),
    );
  }
}

// Reads a UPI QR code: upi://pay?pa=<upi id>&pn=<name>&am=<amount>&tn=<note>
Map<String, String>? parseUpi(String? raw) {
  if (raw == null) return null;
  final text = raw.trim();
  final lower = text.toLowerCase();
  if (!(lower.startsWith('upi://') || lower.startsWith('tez://'))) return null;
  final qi = text.indexOf('?');
  if (qi < 0) return null;
  Map<String, String> q;
  try {
    q = Uri.splitQueryString(text.substring(qi + 1));
  } catch (_) {
    return null;
  }
  q = {for (final e in q.entries) e.key.toLowerCase(): e.value.trim()};
  final pa = q['pa'];
  if (pa == null || !pa.contains('@')) return null;
  final pn = q['pn'];
  return {
    'upi': pa,
    'name': (pn != null && pn.isNotEmpty) ? pn : pa.split('@').first,
    'hasName': (pn != null && pn.isNotEmpty) ? '1' : '0',
    if (q['am'] != null && q['am']!.isNotEmpty) 'am': q['am']!,
    if (q['tn'] != null && q['tn']!.isNotEmpty) 'tn': q['tn']!,
  };
}

// Builds the "ting-ting" success chime in code (no audio file needed).
Uint8List buildChime() {
  const sr = 44100;
  final total = (sr * 1.5).toInt();
  final buf = List<double>.filled(total, 0);
  const notes = [
    [1318.5, 0.00],
    [1760.0, 0.17],
    [2217.5, 0.34],
  ];
  for (final n in notes) {
    final f = n[0];
    final start = (n[1] * sr).toInt();
    final len = (1.0 * sr).toInt();
    for (int i = 0; i < len && start + i < total; i++) {
      final t = i / sr;
      final env = exp(-5.0 * t) * min(1.0, i / (sr * 0.004));
      final v = sin(2 * pi * f * t) * 0.65 +
          sin(2 * pi * 2 * f * t) * 0.2 +
          sin(2 * pi * 3 * f * t) * 0.07;
      buf[start + i] += v * env;
    }
  }
  final data = ByteData(44 + total * 2);
  void str(int o, String t) {
    for (int i = 0; i < t.length; i++) {
      data.setUint8(o + i, t.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  data.setUint32(4, 36 + total * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, sr, Endian.little);
  data.setUint32(28, sr * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, total * 2, Endian.little);
  for (int i = 0; i < total; i++) {
    final int v = ((buf[i] * 9500).round().clamp(-32768, 32767) as num).toInt();
    data.setInt16(44 + i * 2, v, Endian.little);
  }
  return data.buffer.asUint8List();
}

// ======================= SCANNER =======================
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final controller = MobileScannerController();
  bool handled = false;
  bool shownError = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (handled) return;
    for (final b in capture.barcodes) {
      final data = parseUpi(b.rawValue);
      if (data != null) {
        handled = true;
        HapticFeedback.mediumImpact();
        Navigator.pop(context, data);
        return;
      }
    }
    if (capture.barcodes.isNotEmpty && !shownError) {
      shownError = true;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Not a valid UPI QR code')));
      Future.delayed(const Duration(seconds: 3), () => shownError = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          MobileScanner(controller: controller, onDetect: _onDetect),
          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(24)),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: 8),
                const Text('Scan any QR code',
                    style: TextStyle(color: Colors.white, fontSize: 18)),
              ]),
            ),
          ),
          Positioned(
            bottom: 48,
            left: 0,
            right: 0,
            child: Center(
              child: IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Colors.white24),
                iconSize: 28,
                icon: const Icon(Icons.flashlight_on_outlined, color: Colors.white),
                onPressed: () => controller.toggleTorch(),
              ),
            ),
          ),
        ]),
      );
}

// ======================= PAY SCREEN =======================
class PayPage extends StatefulWidget {
  final String name, upi, note;
  final double? fixed;
  final bool scanned;
  const PayPage(
      {super.key,
      required this.name,
      required this.upi,
      this.fixed,
      this.note = '',
      this.scanned = false});
  @override
  State<PayPage> createState() => _PayPageState();
}

class _PayPageState extends State<PayPage> {
  late final TextEditingController amountCtrl = TextEditingController(
      text: widget.fixed != null ? money(widget.fixed!) : '');
  late final TextEditingController noteCtrl =
      TextEditingController(text: widget.note);

  double get amount => double.tryParse(amountCtrl.text) ?? 0;

  Future<void> _pay() async {
    if (amount <= 0) return;
    FocusScope.of(context).unfocus();
    final ok = await askPin(context);
    if (ok != true || !mounted) return;
    Navigator.pushReplacement(
        context,
        MaterialPageRoute(
            builder: (_) => StatusPage(
                name: widget.name,
                upi: widget.upi,
                amount: amount,
                note: noteCtrl.text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
            icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
      ),
      body: Column(children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(children: [
              const SizedBox(height: 16),
              Avatar(widget.name, r: 36),
              const SizedBox(height: 16),
              Text('Paying ${widget.name}',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              Text(widget.upi, style: const TextStyle(color: kSub, fontSize: 15)),
              if (widget.scanned) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                      color: const Color(0xFFE6F4EA),
                      borderRadius: BorderRadius.circular(16)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.verified, color: kGreen, size: 16),
                    const SizedBox(width: 6),
                    Text('Banking name: ${widget.name.toUpperCase()}',
                        style: const TextStyle(color: kGreen, fontSize: 13)),
                  ]),
                ),
              ],
              const SizedBox(height: 40),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Text('₹',
                    style: TextStyle(fontSize: 48, fontWeight: FontWeight.w400, color: kText)),
                const SizedBox(width: 6),
                IntrinsicWidth(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 60, maxWidth: 220),
                    child: TextField(
                      controller: amountCtrl,
                      readOnly: widget.fixed != null,
                      autofocus: widget.fixed == null,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
                      ],
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 48, color: kText),
                      decoration: const InputDecoration(
                          border: InputBorder.none,
                          hintText: '0',
                          hintStyle: TextStyle(color: Colors.black26)),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Container(
                width: 220,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                    color: kGrey, borderRadius: BorderRadius.circular(24)),
                child: TextField(
                  controller: noteCtrl,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                      border: InputBorder.none, hintText: 'Add a note'),
                ),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.account_balance, size: 15, color: kBlue),
                  SizedBox(width: 6),
                  Text('State Bank of India ••••4821',
                      style: TextStyle(
                          color: kText, fontSize: 13, fontWeight: FontWeight.w500)),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: kBlue,
                      disabledBackgroundColor: Colors.black12,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26))),
                  onPressed: amount > 0 ? _pay : null,
                  child: Text(amount > 0 ? 'Pay ₹${money(amount)}' : 'Pay',
                      style: const TextStyle(fontSize: 17)),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ======================= UPI PIN SHEET =======================
Future<bool?> askPin(BuildContext context) => showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      builder: (_) => const PinSheet(),
    );

class PinSheet extends StatefulWidget {
  const PinSheet({super.key});
  @override
  State<PinSheet> createState() => _PinSheetState();
}

class _PinSheetState extends State<PinSheet> {
  String pin = '';

  void _add(String d) {
    if (pin.length < 4) setState(() => pin += d);
  }

  void _del() {
    if (pin.isNotEmpty) setState(() => pin = pin.substring(0, pin.length - 1));
  }

  Widget _key(Widget child, VoidCallback? onTap) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: SizedBox(height: 62, child: Center(child: child)),
        ),
      );

  Widget _num(String d) =>
      _key(Text(d, style: const TextStyle(fontSize: 26, color: kText)), () => _add(d));

  @override
  Widget build(BuildContext context) {
    final full = pin.length == 4;
    return SafeArea(
      top: false,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Row(children: [
            Icon(Icons.account_balance, color: Color(0xFF280071)),
            SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('State Bank of India',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                Text('XXXX4821', style: TextStyle(color: kSub, fontSize: 13)),
              ]),
            ),
            Text('UPI',
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontStyle: FontStyle.italic, color: kSub)),
          ]),
        ),
        const Divider(height: 1),
        const SizedBox(height: 24),
        const Text('ENTER 4-DIGIT UPI PIN',
            style: TextStyle(color: kSub, fontSize: 12, letterSpacing: 1.2)),
        const SizedBox(height: 18),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (int i = 0; i < 4; i++)
            Container(
              width: 36,
              height: 40,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(
                    bottom: BorderSide(
                        width: 2,
                        color: i < pin.length ? kText : Colors.grey.shade400)),
              ),
              child: Text(i < pin.length ? '•' : '',
                  style: const TextStyle(fontSize: 30, color: kText)),
            ),
        ]),
        const SizedBox(height: 24),
        Container(
          color: kGrey,
          child: Column(children: [
            Row(children: [_num('1'), _num('2'), _num('3')]),
            Row(children: [_num('4'), _num('5'), _num('6')]),
            Row(children: [_num('7'), _num('8'), _num('9')]),
            Row(children: [
              _key(const Icon(Icons.backspace_outlined, color: kSub), _del),
              _num('0'),
              _key(
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                      color: full ? kBlue : Colors.black12, shape: BoxShape.circle),
                  child: const Icon(Icons.check, color: Colors.white),
                ),
                full ? () => Navigator.pop(context, true) : null,
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

// ======================= PAYMENT STATUS =======================
class StatusPage extends StatefulWidget {
  final String name, upi, note;
  final double amount;
  const StatusPage(
      {super.key,
      required this.name,
      required this.upi,
      required this.amount,
      this.note = ''});
  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> {
  bool? ok;
  Txn? txn;
  final player = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  Future<void> _feedback(bool success) async {
    try {
      if (success) {
        HapticFeedback.heavyImpact();
        await player.play(BytesSource(buildChime()), volume: 1.0);
      } else {
        HapticFeedback.vibrate();
      }
    } catch (_) {}
  }

  Future<void> _run() async {
    await Future.delayed(const Duration(milliseconds: 2200));
    final success = widget.amount <= Store.balance;
    if (success) Store.balance -= widget.amount;
    final r = Random();
    final id = List.generate(12, (_) => r.nextInt(10)).join();
    final t = Txn(widget.name, widget.upi, widget.amount, DateTime.now(), success, id,
        widget.note);
    Store.txns.insert(0, t);
    if (mounted) {
      setState(() {
        ok = success;
        txn = t;
      });
      _feedback(success);
      if (success) {
        sendDirectPaymentSms(context, t);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = ok != null;
    final bg = !done ? Colors.white : (ok! ? kGreen : kRed);
    return PopScope(
      canPop: done,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: done ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          color: bg,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: !done
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const SizedBox(
                            width: 56,
                            height: 56,
                            child: CircularProgressIndicator(strokeWidth: 5, color: kBlue)),
                        const SizedBox(height: 28),
                        Text('Paying ₹${money(widget.amount)}',
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.w500, color: kText)),
                        const SizedBox(height: 6),
                        Text('to ${widget.name}',
                            style: const TextStyle(fontSize: 16, color: kSub)),
                      ]),
                    )
                  : Column(children: [
                      const Spacer(flex: 2),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 650),
                        curve: Curves.elasticOut,
                        builder: (_, v, child) => Transform.scale(scale: v, child: child),
                        child: Container(
                          width: 120,
                          height: 120,
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle),
                          child: Icon(ok! ? Icons.check_rounded : Icons.close_rounded,
                              size: 80, color: ok! ? kGreen : kRed),
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text('₹${money(widget.amount)}',
                          style: const TextStyle(
                              fontSize: 48, color: Colors.white, fontWeight: FontWeight.w400)),
                      const SizedBox(height: 8),
                      Text(ok! ? 'Paid to ${widget.name}' : 'Payment failed',
                          style: const TextStyle(fontSize: 20, color: Colors.white)),
                      const SizedBox(height: 4),
                      Text(ok! ? widget.upi : 'Insufficient balance in your account',
                          style: const TextStyle(fontSize: 15, color: Colors.white70)),
                      const SizedBox(height: 28),
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(ok! ? Icons.check_circle : Icons.error,
                            color: Colors.white, size: 18),
                        const SizedBox(width: 6),
                        Text(ok! ? 'Completed' : 'Failed',
                            style: const TextStyle(color: Colors.white, fontSize: 16)),
                      ]),
                      const SizedBox(height: 4),
                      Text(fmtDate(txn!.time),
                          style: const TextStyle(color: Colors.white70, fontSize: 14)),
                      const Spacer(flex: 3),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                        child: Row(children: [
                          if (ok!)
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.white70),
                                    minimumSize: const Size.fromHeight(52),
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(26))),
                                onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) => ReceiptPage(txn: txn!))),
                                child: const Text('View details'),
                              ),
                            ),
                          if (ok!) const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: ok! ? kGreen : kRed,
                                  minimumSize: const Size.fromHeight(52),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(26))),
                              onPressed: () =>
                                  Navigator.popUntil(context, (r) => r.isFirst),
                              child: const Text('Done',
                                  style: TextStyle(fontSize: 16)),
                            ),
                          ),
                        ]),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ======================= RECEIPT PAGE =======================
class ReceiptPage extends StatelessWidget {
  final Txn txn;
  const ReceiptPage({super.key, required this.txn});

  Widget _detailRow(String label, String value, {bool copyable = false, BuildContext? ctx}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: kSub, fontSize: 12)),
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(
                  child: Text(value,
                      style: const TextStyle(
                          color: kText, fontSize: 15, fontWeight: FontWeight.w500)),
                ),
                if (copyable && ctx != null)
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: value));
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Copied to clipboard'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                    child: const Icon(Icons.copy_rounded, size: 16, color: kSub),
                  ),
              ],
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final googleTxnId = 'CICAgO${txn.id.substring(0, 6)}s${txn.id.substring(6)}';

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('Transaction details', style: TextStyle(fontSize: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () {},
          ),
        ],
      ),
      body: ListView(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              children: [
                Avatar(txn.name, r: 32),
                const SizedBox(height: 12),
                Text(
                  txn.success ? 'To ${txn.name}' : 'Payment to ${txn.name} failed',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 2),
                Text(txn.upi, style: const TextStyle(color: kSub, fontSize: 13)),
                const SizedBox(height: 12),
                Text('₹${money(txn.amount)}',
                    style: const TextStyle(
                        fontSize: 42, fontWeight: FontWeight.w400, color: kText)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: txn.success
                        ? const Color(0xFFE6F4EA)
                        : const Color(0xFFFCE8E6),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(txn.success ? Icons.check_circle : Icons.error,
                        color: txn.success ? kGreen : kRed, size: 16),
                    const SizedBox(width: 6),
                    Text(txn.success ? 'Completed' : 'Failed',
                        style: TextStyle(
                            color: txn.success ? kGreen : kRed,
                            fontSize: 13,
                            fontWeight: FontWeight.w500)),
                  ]),
                ),
                const SizedBox(height: 8),
                Text(fmtDate(txn.time),
                    style: const TextStyle(color: kSub, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFF280071).withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.account_balance,
                          color: Color(0xFF280071), size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('State Bank of India',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w600)),
                          Text('Savings A/c ••••4821',
                              style: TextStyle(color: kSub, fontSize: 13)),
                        ],
                      ),
                    ),
                    const Icon(Icons.verified_user_outlined,
                        color: kGreen, size: 18),
                  ],
                ),
                const Divider(height: 24),
                _detailRow('UPI transaction ID', txn.id,
                    copyable: true, ctx: context),
                _detailRow('To', '${txn.name}\n${txn.upi}'),
                _detailRow('From', 'State Bank of India ••••4821\nsbi.user@oksbi'),
                _detailRow('Google transaction ID', googleTxnId,
                    copyable: true, ctx: context),
                if (txn.note.isNotEmpty) _detailRow('Note', txn.note),
              ],
            ),
          ),
          if (txn.success) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.sms_outlined, color: kBlue),
                  label: const Text('Resend payment SMS',
                      style: TextStyle(color: kBlue, fontSize: 15)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: kBlue),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  onPressed: () => sendDirectPaymentSms(context, txn),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Center(
            child: Text(
              'POWERED BY UPI',
              style: TextStyle(
                color: kSub,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

// ======================= TRANSACTION HISTORY =======================
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final txns = Store.txns;
    return Scaffold(
      appBar: AppBar(title: const Text('Transaction history')),
      body: txns.isEmpty
          ? const Center(
              child: Text('No transactions yet',
                  style: TextStyle(color: kSub, fontSize: 16)),
            )
          : ListView.separated(
              itemCount: txns.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
              itemBuilder: (ctx, i) {
                final t = txns[i];
                return ListTile(
                  leading: Avatar(t.name, r: 22),
                  title: Text(t.name,
                      style: const TextStyle(fontWeight: FontWeight.w500)),
                  subtitle: Text(fmtDate(t.time),
                      style: const TextStyle(color: kSub, fontSize: 13)),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('₹${money(t.amount)}',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                      Text(
                        t.success ? 'Paid' : 'Failed',
                        style: TextStyle(
                            fontSize: 12,
                            color: t.success ? kGreen : kRed),
                      ),
                    ],
                  ),
                  onTap: () => Navigator.push(
                    ctx,
                    MaterialPageRoute(builder: (_) => ReceiptPage(txn: t)),
                  ),
                );
              },
            ),
    );
  }
}
