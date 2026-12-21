import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const String kPhone = '963996666669';
const String kPhoneDisplay = '+963 996 666 669';
const String kRemoteUrl =
    'https://studiovelinor-rgb.github.io/attimo-syria/app-products.json';
const Color kGold = Color(0xFFD4A84B);
const Color kBg = Color(0xFF0B0B0C);
const Color kCard = Color(0xFF161618);
const Color kWa = Color(0xFF25D366);

// ---------------------------------------------------------------- model

Color _hex(String h) {
  var s = h.replaceAll('#', '');
  if (s.length == 6) s = 'FF$s';
  return Color(int.parse(s, radix: 16));
}

class Product {
  final String id;
  final String nameAr;
  final String nameEn;
  final String category;
  final String image;
  final String unit;
  final String? price;
  final bool available;
  final Color color;

  Product({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.category,
    required this.image,
    required this.unit,
    required this.price,
    required this.available,
    required this.color,
  });

  factory Product.fromJson(Map<String, dynamic> j) {
    final p = j['price'];
    return Product(
      id: j['id'].toString(),
      nameAr: j['name_ar'].toString(),
      nameEn: (j['name_en'] ?? '').toString(),
      category: (j['category'] ?? 'molasses').toString(),
      image: (j['image'] ?? '').toString(),
      unit: (j['unit'] ?? 'كرتونة').toString(),
      price: (p == null || p.toString().trim().isEmpty) ? null : p.toString(),
      available: j['available'] == null ? true : j['available'] == true,
      color: _hex((j['color'] ?? '#d4a84b').toString()),
    );
  }
}

List<Product> parseProducts(String body) {
  final data = jsonDecode(body) as Map<String, dynamic>;
  final list = data['products'] as List<dynamic>;
  return list
      .map((e) => Product.fromJson(e as Map<String, dynamic>))
      .toList();
}

// ---------------------------------------------------------------- state

class AppState extends ChangeNotifier {
  List<Product> products = [];
  final Map<String, int> cart = {};
  List<Map<String, dynamic>> orders = [];
  Map<String, String> customer = {};
  bool ageOk = false;
  bool ready = false;
  SharedPreferences? _prefs;

  int get cartCount => cart.values.fold(0, (a, b) => a + b);

  Product? byId(String id) {
    for (final p in products) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    ageOk = _prefs!.getBool('age_ok') ?? false;

    final ordersRaw = _prefs!.getString('orders');
    if (ordersRaw != null) {
      try {
        orders = (jsonDecode(ordersRaw) as List<dynamic>)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {}
    }
    final custRaw = _prefs!.getString('customer');
    if (custRaw != null) {
      try {
        customer = Map<String, String>.from(jsonDecode(custRaw) as Map);
      } catch (_) {}
    }

    // 1) bundled catalog
    try {
      products = parseProducts(
          await rootBundle.loadString('assets/data/products.json'));
    } catch (_) {}
    // 2) cached remote catalog
    final cached = _prefs!.getString('products_cache');
    if (cached != null) {
      try {
        final p = parseProducts(cached);
        if (p.isNotEmpty) products = p;
      } catch (_) {}
    }
    ready = true;
    notifyListeners();

    // 3) fresh remote catalog (silent)
    final fresh = await _fetchRemote();
    if (fresh != null) {
      try {
        final p = parseProducts(fresh);
        if (p.isNotEmpty) {
          products = p;
          await _prefs!.setString('products_cache', fresh);
          notifyListeners();
        }
      } catch (_) {}
    }
  }

  Future<String?> _fetchRemote() async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(Uri.parse(kRemoteUrl));
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) {
        client.close();
        return null;
      }
      final body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      client.close();
      return body;
    } catch (_) {
      return null;
    }
  }

  Future<void> confirmAge() async {
    ageOk = true;
    await _prefs?.setBool('age_ok', true);
    notifyListeners();
  }

  void add(String id) {
    cart[id] = (cart[id] ?? 0) + 1;
    notifyListeners();
  }

  void remove(String id) {
    final q = (cart[id] ?? 0) - 1;
    if (q <= 0) {
      cart.remove(id);
    } else {
      cart[id] = q;
    }
    notifyListeners();
  }

  void clearCart() {
    cart.clear();
    notifyListeners();
  }

  Future<void> saveCustomer(Map<String, String> c) async {
    customer = c;
    await _prefs?.setString('customer', jsonEncode(c));
  }

  Future<void> saveOrder(String message, String summary) async {
    orders.insert(0, {
      'date': DateTime.now().toIso8601String(),
      'message': message,
      'summary': summary,
    });
    await _prefs?.setString('orders', jsonEncode(orders));
    notifyListeners();
  }

  Future<void> deleteOrder(int i) async {
    orders.removeAt(i);
    await _prefs?.setString('orders', jsonEncode(orders));
    notifyListeners();
  }
}

final AppState app = AppState();

// ---------------------------------------------------------------- helpers

Future<void> openUrl(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  bool ok = false;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok) {
    messenger.showSnackBar(
      const SnackBar(content: Text('تعذّر فتح الرابط، تأكد من تثبيت واتساب')),
    );
  }
}

String waLink(String text) =>
    'https://wa.me/$kPhone?text=${Uri.encodeComponent(text)}';

String two(int n) => n.toString().padLeft(2, '0');

String fmtDate(String iso) {
  try {
    final d = DateTime.parse(iso);
    return '${d.year}/${two(d.month)}/${two(d.day)}  ${two(d.hour)}:${two(d.minute)}';
  } catch (_) {
    return iso;
  }
}

// ---------------------------------------------------------------- app

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AttimoApp());
}

class AttimoApp extends StatelessWidget {
  const AttimoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: kGold,
      brightness: Brightness.dark,
    ).copyWith(primary: kGold, onPrimary: Colors.black, surface: kBg);
    return MaterialApp(
      title: 'اتيمو ATTIMO',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: kBg,
        appBarTheme: const AppBarTheme(
          backgroundColor: kBg,
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF111113),
          indicatorColor: kGold.withOpacity(0.25),
        ),
      ),
      home: const Root(),
    );
  }
}

class Root extends StatefulWidget {
  const Root({super.key});

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  @override
  void initState() {
    super.initState();
    app.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (!app.ready) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator(color: kGold)),
          );
        }
        if (!app.ageOk) return const AgeGate();
        return const HomeShell();
      },
    );
  }
}

// ---------------------------------------------------------------- age gate

class AgeGate extends StatelessWidget {
  const AgeGate({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset('assets/img/lineup.jpg',
                    height: 180, fit: BoxFit.cover),
              ),
              const SizedBox(height: 28),
              const Text('ATTIMO',
                  style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4,
                      color: kGold)),
              const SizedBox(height: 6),
              const Text('الوكيل الحصري في سوريا',
                  style: TextStyle(fontSize: 16, color: Colors.white70)),
              const SizedBox(height: 28),
              const Text(
                'هذا التطبيق مخصص للبالغين فقط (18+).\nهل عمرك 18 سنة أو أكثر؟',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, height: 1.6),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: app.confirmAge,
                  child: const Text('نعم، عمري 18 فأكثر',
                      style: TextStyle(fontSize: 16)),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => SystemNavigator.pop(),
                child: const Text('خروج',
                    style: TextStyle(color: Colors.white60)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- shell

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    const titles = ['الكتالوج', 'سلة الطلب', 'طلباتي', 'عن الوكالة'];
    final pages = <Widget>[
      const CatalogPage(),
      CartPage(onSent: () => setState(() => _tab = 2)),
      const OrdersPage(),
      const AboutPage(),
    ];
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final n = app.cartCount;
        return Scaffold(
          appBar: AppBar(title: Text(titles[_tab])),
          body: pages[_tab],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              const NavigationDestination(
                  icon: Icon(Icons.storefront_outlined),
                  selectedIcon: Icon(Icons.storefront),
                  label: 'الكتالوج'),
              NavigationDestination(
                  icon: Badge(
                      label: Text('$n'),
                      isLabelVisible: n > 0,
                      child: const Icon(Icons.shopping_cart_outlined)),
                  selectedIcon: Badge(
                      label: Text('$n'),
                      isLabelVisible: n > 0,
                      child: const Icon(Icons.shopping_cart)),
                  label: 'السلة'),
              const NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long),
                  label: 'طلباتي'),
              const NavigationDestination(
                  icon: Icon(Icons.info_outline),
                  selectedIcon: Icon(Icons.info),
                  label: 'الوكالة'),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- catalog

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  String _cat = 'all';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final items = app.products
            .where((p) => _cat == 'all' || p.category == _cat)
            .toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
              child: Row(
                children: [
                  _chip('الكل', 'all'),
                  const SizedBox(width: 8),
                  _chip('معسل', 'molasses'),
                  const SizedBox(width: 8),
                  _chip('دخان', 'cigarettes'),
                ],
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.66,
                ),
                itemCount: items.length,
                itemBuilder: (context, i) => ProductCard(p: items[i]),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _chip(String label, String value) {
    return ChoiceChip(
      label: Text(label),
      selected: _cat == value,
      selectedColor: kGold,
      labelStyle:
          TextStyle(color: _cat == value ? Colors.black : Colors.white),
      onSelected: (_) => setState(() => _cat = value),
    );
  }
}

class ProductCard extends StatelessWidget {
  final Product p;
  const ProductCard({super.key, required this.p});

  @override
  Widget build(BuildContext context) {
    final q = app.cart[p.id] ?? 0;
    return Container(
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.color.withOpacity(0.55)),
        boxShadow: [
          BoxShadow(color: p.color.withOpacity(0.18), blurRadius: 14),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Image.asset(
              p.image,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Center(
                  child: Icon(Icons.image_not_supported_outlined,
                      color: Colors.white38)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.nameAr,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 2),
                Text(p.price ?? 'اسأل عن السعر',
                    style: TextStyle(
                        fontSize: 12,
                        color: p.price == null ? Colors.white54 : kGold)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: !p.available
                ? const SizedBox(
                    height: 36,
                    child: Center(
                        child: Text('غير متوفر حالياً',
                            style: TextStyle(color: Colors.redAccent))))
                : q == 0
                    ? SizedBox(
                        height: 36,
                        child: FilledButton(
                          onPressed: () => app.add(p.id),
                          child: const Text('أضف للسلة'),
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton.filledTonal(
                              onPressed: () => app.remove(p.id),
                              icon: const Icon(Icons.remove)),
                          Text('$q',
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w700)),
                          IconButton.filled(
                              onPressed: () => app.add(p.id),
                              icon: const Icon(Icons.add)),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- cart

class CartPage extends StatefulWidget {
  final VoidCallback onSent;
  const CartPage({super.key, required this.onSent});

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final _name = TextEditingController();
  final _shop = TextEditingController();
  final _city = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();

  @override
  void initState() {
    super.initState();
    _name.text = app.customer['name'] ?? '';
    _shop.text = app.customer['shop'] ?? '';
    _city.text = app.customer['city'] ?? '';
    _phone.text = app.customer['phone'] ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _shop.dispose();
    _city.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء إدخال الاسم ورقم الهاتف')),
      );
      return;
    }
    final lines = <String>[];
    final sum = <String>[];
    app.cart.forEach((id, q) {
      final p = app.byId(id);
      if (p != null) {
        lines.add('- ${p.nameAr} × $q ${p.unit}');
        sum.add('${p.nameAr} × $q');
      }
    });
    final b = StringBuffer()
      ..writeln('طلب جديد من تطبيق ATTIMO')
      ..writeln('الاسم: ${_name.text.trim()}');
    if (_shop.text.trim().isNotEmpty) b.writeln('المحل: ${_shop.text.trim()}');
    if (_city.text.trim().isNotEmpty) {
      b.writeln('المدينة: ${_city.text.trim()}');
    }
    b
      ..writeln('الهاتف: ${_phone.text.trim()}')
      ..writeln()
      ..writeln('الطلب:')
      ..writeln(lines.join('\n'));
    if (_notes.text.trim().isNotEmpty) {
      b
        ..writeln()
        ..writeln('ملاحظات: ${_notes.text.trim()}');
    }
    final message = b.toString();

    await app.saveCustomer({
      'name': _name.text.trim(),
      'shop': _shop.text.trim(),
      'city': _city.text.trim(),
      'phone': _phone.text.trim(),
    });
    await app.saveOrder(message, sum.join('، '));
    app.clearCart();
    _notes.clear();
    if (!mounted) return;
    await openUrl(context, waLink(message));
    widget.onSent();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (app.cart.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(30),
              child: Text(
                'السلة فارغة.\nاختر النكهات من الكتالوج وأضفها للسلة.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Colors.white60),
              ),
            ),
          );
        }
        final entries = app.cart.entries.toList();
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            for (final e in entries) _line(e.key, e.value),
            const SizedBox(height: 14),
            const Text('بيانات الطلب',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: kGold)),
            const SizedBox(height: 8),
            _field(_name, 'الاسم *'),
            _field(_shop, 'اسم المحل / المقهى'),
            _field(_city, 'المدينة'),
            _field(_phone, 'رقم الهاتف *', type: TextInputType.phone),
            _field(_notes, 'ملاحظات', lines: 3),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: kWa,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: _send,
              icon: const Icon(Icons.send),
              label: const Text('إرسال الطلب عبر واتساب',
                  style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: app.clearCart,
              child: const Text('تفريغ السلة',
                  style: TextStyle(color: Colors.white54)),
            ),
          ],
        );
      },
    );
  }

  Widget _line(String id, int q) {
    final p = app.byId(id);
    if (p == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.color.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(p.image,
                width: 56,
                height: 56,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const SizedBox(width: 56, height: 56)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(p.nameAr,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          IconButton(
              onPressed: () => app.remove(id),
              icon: const Icon(Icons.remove_circle_outline)),
          Text('$q', style: const TextStyle(fontSize: 17)),
          IconButton(
              onPressed: () => app.add(id),
              icon: const Icon(Icons.add_circle_outline, color: kGold)),
        ],
      ),
    );
  }

  Widget _field(TextEditingController c, String label,
      {TextInputType? type, int lines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        keyboardType: type,
        maxLines: lines,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: kCard,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- orders

class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (app.orders.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(30),
              child: Text(
                'ما في طلبات بعد.\nالطلبات اللي ترسلها بتنحفظ هون على جهازك.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Colors.white60),
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: app.orders.length,
          itemBuilder: (context, i) {
            final o = app.orders[i];
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(fmtDate(o['date'].toString()),
                      style: const TextStyle(color: kGold, fontSize: 13)),
                  const SizedBox(height: 6),
                  Text(o['summary'].toString(),
                      style: const TextStyle(height: 1.5)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            openUrl(context, waLink(o['message'].toString())),
                        icon: const Icon(Icons.send, size: 18, color: kWa),
                        label: const Text('إعادة إرسال',
                            style: TextStyle(color: kWa)),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => app.deleteOrder(i),
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.white38),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// ---------------------------------------------------------------- about

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _msg = TextEditingController();
  String _type = 'وكيل محافظة';

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _city.dispose();
    _msg.dispose();
    super.dispose();
  }

  void _sendAgent() {
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء إدخال الاسم ورقم الهاتف')),
      );
      return;
    }
    final text = StringBuffer()
      ..writeln('طلب وكالة ATTIMO')
      ..writeln('الاسم: ${_name.text.trim()}')
      ..writeln('الهاتف: ${_phone.text.trim()}')
      ..writeln('المدينة: ${_city.text.trim()}')
      ..writeln('النوع: $_type');
    if (_msg.text.trim().isNotEmpty) {
      text.writeln('ملاحظات: ${_msg.text.trim()}');
    }
    openUrl(context, waLink(text.toString()));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.asset('assets/img/lineup.jpg',
              height: 170, fit: BoxFit.cover),
        ),
        const SizedBox(height: 14),
        const Text('الوكيل الحصري لـ ATTIMO في سوريا',
            style: TextStyle(
                fontSize: 19, fontWeight: FontWeight.w800, color: kGold)),
        const SizedBox(height: 8),
        const Text(
          'نحن الوكيل الحصري لمعسل ودخان ATTIMO الإماراتي في سوريا. '
          'تسع نكهات معسل مميزة وتشكيلة دخان بعدة أحجام، وتوريد للجملة والمفرق لجميع المحافظات.',
          style: TextStyle(height: 1.7, color: Colors.white70),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: kWa, foregroundColor: Colors.white),
                onPressed: () => openUrl(
                    context, waLink('مرحباً، أرغب بالاستفسار عن منتجات ATTIMO.')),
                icon: const Icon(Icons.chat),
                label: const Text('واتساب'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => openUrl(context, 'tel:+$kPhone'),
                icon: const Icon(Icons.call),
                label: const Text('اتصال'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Center(
          child: Text(kPhoneDisplay,
              textDirection: TextDirection.ltr,
              style: TextStyle(color: Colors.white54)),
        ),
        const Divider(height: 36, color: Colors.white12),
        const Text('قدّم طلب وكالة',
            style: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w700, color: kGold)),
        const SizedBox(height: 10),
        _field(_name, 'الاسم *'),
        _field(_phone, 'رقم الهاتف *', type: TextInputType.phone),
        _field(_city, 'المدينة'),
        DropdownButtonFormField<String>(
          value: _type,
          decoration: InputDecoration(
            labelText: 'نوع الطلب',
            filled: true,
            fillColor: kCard,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
          items: const [
            DropdownMenuItem(value: 'وكيل محافظة', child: Text('وكيل محافظة')),
            DropdownMenuItem(value: 'موزع جملة', child: Text('موزع جملة')),
            DropdownMenuItem(
                value: 'محل / مقهى', child: Text('محل / مقهى')),
          ],
          onChanged: (v) => setState(() => _type = v ?? _type),
        ),
        const SizedBox(height: 10),
        _field(_msg, 'ملاحظات', lines: 3),
        FilledButton(
          style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: _sendAgent,
          child: const Text('إرسال الطلب عبر واتساب',
              style: TextStyle(fontSize: 16)),
        ),
        const SizedBox(height: 22),
        const Text(
          'تحذير: التدخين ضار بالصحة. المنتجات مخصصة للبالغين فقط (18+).',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Colors.white38),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _field(TextEditingController c, String label,
      {TextInputType? type, int lines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        keyboardType: type,
        maxLines: lines,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: kCard,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}
