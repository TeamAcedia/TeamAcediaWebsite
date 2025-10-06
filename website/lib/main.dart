// main.dart
import 'dart:convert';
import 'dart:math';
import 'package:dyn_mouse_scroll/dyn_mouse_scroll.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:website/util.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const BASE_URL = "https://teamacedia.baselinux.net/api";



const LOGIN_ENDPOINT = "/login";
const VERIFY_ENDPOINT = "/verify-session";
const REGISTER_ENDPOINT = "/register";
const GET_ACCOUNT_TYPE_ENDPOINT = "/users/get_account_type";
const SET_ACCOUNT_TYPE_ENDPOINT = "/users/set_account_type";
const GET_ALL_USERS_ENDPOINT = "/users/get_all";
const GET_ALL_REWARD_CODES_ENDPOINT = "/users/get_all";
const GET_ALL_ALLOWED_COSMETICS_ENDPOINT = "/users/capes";
const CREATE_REWARD_ENDPOINT = "/rewards/create";
const UPDATE_REWARD_ENDPOINT = "/rewards/update";
const DELETE_REWARD_ENDPOINT = "/rewards/delete";
const GET_ALL_REWARDS_ENDPOINT = "/rewards/get_all";
const REDEEM_REWARD_ENDPOINT = "/rewards/redeem";


const SESSION_TOKEN_KEY = "session_token";
const USERNAME_KEY = "username";
const PASSWORD_KEY = "hashed_password";
const ACCOUNT_TYPE_KEY = "account_type";

Future<void> openUrl(String url) async {
  final Uri uri = Uri.parse(url);
  if (await canLaunchUrl(uri)) {
    await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
  } else {
    throw 'Could not launch $url';
  }
}

class RewardCode {
  final String id;
  final String reward;
  final int uses;
  final int maxUses;

  RewardCode({required this.id, required this.reward, required this.uses, required this.maxUses});

  factory RewardCode.fromJson(Map<String, dynamic> json) {
    return RewardCode(
      id: json["CodeID"] as String,
      reward: json["CodeReward"] as String,
      uses: json["CodeUses"] as int,
      maxUses: json["CodeMaxUses"] as int,
    );
  }
}

class User {
  final int id;
  final String username;
  final String accountType;

  User({required this.id, required this.username, required this.accountType});

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json["id"] as int,
      username: json["username"] as String,
      accountType: json["account_type"] as String,
    );
  }
}

class Cape {
  final String capeId;
  final String capeTexture;
  final String capePreview;
  final int capeAnimLength;

  Cape({
    required this.capeId,
    required this.capeTexture,
    required this.capePreview,
    required this.capeAnimLength,
  });

  factory Cape.fromJson(Map<String, dynamic> json) {
    return Cape(
      capeId: json['CapeID'] ?? '',
      capeTexture: json['CapeTexture'] ?? '',
      capePreview: json['CapePreview'] ?? '',
      capeAnimLength: json['CapeAnimLength'] ?? 0,
    );
  }
}


class AuthService {
  final Dio _dio;
  late final SharedPreferences _prefs;

  AuthService() : _dio = Dio(BaseOptions(baseUrl: BASE_URL));

  // Initialize SharedPreferences
  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  Future<void> _saveValue(String key, String value) async {
    await _prefs.setString(key, value);
  }

  String? _getValue(String key) {
    return _prefs.getString(key);
  }

  Future<void> removeKey(String key) async {
    await _prefs.remove(key);
  }

  /// Login with username & password, store token & hashed password locally
  Future<void> login(String username, String password) async {
    final hashedPassword = sha256.convert(utf8.encode(password)).toString();

    final response = await _dio.post(LOGIN_ENDPOINT, data: {
      "username": username,
      "password": hashedPassword,
    }, options: Options(validateStatus:(status) => true));

    if (response.statusCode == 200 && response.data["session_token"] != null) {
      final token = response.data["session_token"].toString();

      await _saveValue(SESSION_TOKEN_KEY, token);
      await _saveValue(USERNAME_KEY, username);
      await _saveValue(PASSWORD_KEY, hashedPassword);
    } else {
      throw Exception("Login failed: ${response.data ?? 'Unknown error'}");
    }
  }

  /// Register with username & password, store token & hashed password locally
  Future<void> register(String username, String password) async {
    final hashedPassword = sha256.convert(utf8.encode(password)).toString();

    final response = await _dio.post(REGISTER_ENDPOINT, data: {
      "username": username,
      "password": hashedPassword,
    }, options: Options(validateStatus:(status) => true));

    if (response.statusCode == 201) {
      await login(username, password);
    } else {
      throw Exception("Register failed: ${response.data ?? 'Unknown error'}");
    }
  }

  /// Verify saved session token
  Future<bool> verifySession() async {
    final username = _getValue(USERNAME_KEY);
    final hashedPassword = _getValue(PASSWORD_KEY);

    if (username != null && username.isNotEmpty && hashedPassword != null && hashedPassword.isNotEmpty) {
      try {
        final response = await _dio.post(
          LOGIN_ENDPOINT,
          data: {
            "username": username,
            "password": hashedPassword,
          },
          options: Options(validateStatus: (status) => true),
        );

        if (response.statusCode == 200 && response.data["session_token"] != null) {
          final token2 = response.data["session_token"].toString();
          await _saveValue(SESSION_TOKEN_KEY, token2);
          return true;
        } else {
          return false;
        }
      } catch (e) {
        return false;
      }
    }
    return false;
  }

  Future<String> getAccountType() async {
    final token = _getValue(SESSION_TOKEN_KEY);

    if (token == null || token.isEmpty) {
      return "User";
    }
    try {
      final response = await _dio.post(
        GET_ACCOUNT_TYPE_ENDPOINT,
        data: {"token": token},
        options: Options(validateStatus: (status) => true),
      );

      if (response.statusCode == 200 && response.data["account_type"] != null) {
        final accountType = response.data["account_type"].toString();
        await _saveValue(ACCOUNT_TYPE_KEY, accountType);
        return accountType;
      } else {
        return "User";
      }
    } catch (e) {
      return "User";
    }
  }

  Future<void> logout() async {
    await removeKey(SESSION_TOKEN_KEY);
    await removeKey(USERNAME_KEY);
    await removeKey(PASSWORD_KEY);
  }

  /// Fetch all users from the API using the saved session token
  Future<List<User>> getAllUsers() async {
    final token = _getValue(SESSION_TOKEN_KEY);
    if (token == null || token.isEmpty) return [];

    try {
      final response = await _dio.post(
        GET_ALL_USERS_ENDPOINT,
        data: {"token": token},
        options: Options(validateStatus: (status) => true),
      );

      if (response.statusCode == 200 && response.data is List) {
        return (response.data as List)
            .map((json) => User.fromJson(json as Map<String, dynamic>))
            .toList();
      } else {
        return [];
      }
    } catch (e) {
      return [];
    }
  }

  /// Fetch all reward codes from the API using the saved session token
  Future<List<RewardCode>> getAllRewardCodes() async {
    final token = _getValue(SESSION_TOKEN_KEY);
    if (token == null || token.isEmpty) return [];

    try {
      final response = await _dio.post(
        GET_ALL_REWARDS_ENDPOINT,
        data: {"token": token},
        options: Options(validateStatus: (status) => true),
      );

      if (response.statusCode == 200 && response.data is List) {
        return (response.data as List)
            .map((json) => RewardCode.fromJson(json as Map<String, dynamic>))
            .toList();
      } else {
        return [];
      }
    } catch (e) {
      return [];
    }
  }

  /// Set the account type of a target user
  Future<void> setAccountType(String targetUsername, String accountType) async {
    final token = _getValue(SESSION_TOKEN_KEY);
    if (token == null || token.isEmpty) {
      throw Exception("No session token available.");
    }

    try {
      final response = await _dio.post(
        SET_ACCOUNT_TYPE_ENDPOINT,
        data: {
          "token": token,
          "target_username": targetUsername,
          "account_type": accountType,
        },
        options: Options(validateStatus: (status) => true),
      );

      if (response.statusCode == 200) {
      } else {
        final message = response.data?["message"] ?? "Unknown error";
        throw Exception("Failed to set account type: $message");
      }
    } catch (e) {
      throw Exception("setAccountType failed: $e");
    }
  }

  /// Update the data of a specific reward code
  Future<void> updateRewardCode(String oldId, String newReward, int newMax, String newId) async {
    final token = _getValue(SESSION_TOKEN_KEY);
    if (token == null || token.isEmpty) {
      throw Exception("No session token available.");
    }
    try {
      final response = await _dio.post(
        UPDATE_REWARD_ENDPOINT,
        data: {
          "token": token,
          "old_code_id": oldId,
          "new_code_id": newId,
          "cosmetic_id": newReward,
          "max_uses": newMax,
        },
        options: Options(validateStatus: (status) => true),
      );
      if (response.statusCode == 200) {
      } else {
        final message = response.data?["message"] ?? "Unknown error";
        throw Exception("Failed to update reward code: $message");
      }
    } catch (e) {
      throw Exception("updateRewardCode failed: $e");
    }
  }

  /// Delete the specified reward code
  Future<void> deleteRewardCode(String codeId) async {
    final token = _getValue(SESSION_TOKEN_KEY);
    if (token == null || token.isEmpty) {
      throw Exception("No session token available.");
    }

    try {
      final response = await _dio.post(
        DELETE_REWARD_ENDPOINT,
        data: {
          "token": token,
          "code_id": codeId,
        },
        options: Options(validateStatus: (status) => true),
      );

      if (response.statusCode == 200) {
      } else {
        final message = response.data?["message"] ?? "Unknown error";
        throw Exception("Failed to delete reward code: $message");
      }
    } catch (e) {
      throw Exception("deleteRewardCode failed: $e");
    }
  }

  /// Create the specified reward code
  Future<void> createRewardCode() async {
    final token = _getValue(SESSION_TOKEN_KEY);
    if (token == null || token.isEmpty) {
      throw Exception("No session token available.");
    }

    try {
      final response = await _dio.post(
        CREATE_REWARD_ENDPOINT,
        data: {
          "token": token,
          "cosmetic_id": "Placeholder",
        },
        options: Options(validateStatus: (status) => true),
      );

      if (response.statusCode == 200) {
      } else {
        final message = response.data?["message"] ?? "Unknown error";
        throw Exception("Failed to create reward code: $message");
      }
    } catch (e) {
      throw Exception("createRewardCode failed: $e");
    }
  }
  
  /// Redeem the specified reward code for the current user
  Future<String> redeemRewardCode(String rewardCode) async {
    final token = _getValue(SESSION_TOKEN_KEY);
    if (token == null || token.isEmpty) {
      throw Exception("No session token available.");
    }

    try {
      final response = await _dio.post(
        REDEEM_REWARD_ENDPOINT,
        data: {
          "token": token,
          "reward_code": rewardCode,
        },
        options: Options(validateStatus: (_) => true),
      );

      switch (response.statusCode) {
        case 200:
          return "Reward code successfully claimed.";
        case 404:
          return "Invalid reward code.";
        case 410:
          return "Reward code has reached usage limit.";
        case 409:
          return "You already own this cosmetic.";
        case 500:
          final message = response.data?["message"] ?? "Unknown error";
          return "Failed to redeem reward code: $message";
        default:
          return "Failed to redeem reward code: Unexpected status ${response.statusCode}";
      }
    } catch (e) {
      throw Exception("redeemRewardCode failed: $e");
    }
  }

  // Get all allowed cosmetics
  Future<List<Cape>> getAllowedCosmetics() async {
    final token = _getValue(SESSION_TOKEN_KEY);
    if (token == null || token.isEmpty) {
      throw Exception("No session token available.");
    }

    try {
      final response = await _dio.post(
        GET_ALL_ALLOWED_COSMETICS_ENDPOINT,
        data: {'token': token},
        options: Options(validateStatus: (status) => true),
      );

      if (response.statusCode == 200) {
        final data = response.data;

        if (data is List) {
          return data.map((item) => Cape.fromJson(item)).toList();
        } else {
          throw Exception('Invalid response format');
        }
      } else {
        throw Exception('Server returned ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to fetch capes: $e');
    }
  }
}

// Global service instance (keeps existing shape)
final AuthService authService = AuthService();

/// Small ChangeNotifier wrapper to hold auth state for the UI
class AuthModel extends ChangeNotifier {
  bool _initialized = false;
  bool _isLoggedIn = false;
  bool _loading = false;
  String? _username;
  String? _accountType;

  bool get initialized => _initialized;
  bool get isLoggedIn => _isLoggedIn;
  bool get loading => _loading;
  String? get username => _username;
  String? get accountType => _accountType;

  Future<void> init() async {
    _loading = true;
    notifyListeners();
    await authService.init();
    final ok = await authService.verifySession();
    await authService.getAccountType();
    _accountType = (await SharedPreferences.getInstance()).getString(ACCOUNT_TYPE_KEY);
    _isLoggedIn = ok;
    if (ok) {
      _username = (await SharedPreferences.getInstance()).getString(USERNAME_KEY);
    }
    _initialized = true;
    _loading = false;
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    _loading = true;
    notifyListeners();
    await authService.login(username, password);
    await authService.getAccountType();
    _accountType = (await SharedPreferences.getInstance()).getString(ACCOUNT_TYPE_KEY);
    _isLoggedIn = true;
    _username = username;
    _loading = false;
    notifyListeners();
  }

  Future<void> logout() async {
    _loading = true;
    notifyListeners();
    await authService.logout();
    _isLoggedIn = false;
    _username = null;
    _loading = false;
    notifyListeners();
  }

  Future<void> register(String username, String password) async {
    _loading = true;
    notifyListeners();
    await authService.register(username, password);
    await authService.getAccountType();
    _accountType = (await SharedPreferences.getInstance()).getString(ACCOUNT_TYPE_KEY);
    _isLoggedIn = true;
    _username = username;
    _loading = false;
    notifyListeners();
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final authModel = AuthModel();
  await authModel.init();

  runApp(
    ChangeNotifierProvider.value(
      value: authModel,
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Team Acedia',
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B0E12),
        cardColor: const Color(0xFF0F1720),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Color(0xFF0C1116),
        ),
      ),
      debugShowCheckedModeBanner: false,
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  AuthModel? _auth;       // make nullable
  bool? _prevLoggedIn;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final newAuth = Provider.of<AuthModel>(context);
    if (_auth != newAuth) {
      // Remove old listener if exists
      _auth?.removeListener(_onAuthChanged);

      _auth = newAuth;
      _prevLoggedIn = _auth!.isLoggedIn;
      _auth!.addListener(_onAuthChanged);
    }
  }

  void _onAuthChanged() {
    if (_auth == null) return;

    if (_prevLoggedIn != _auth!.isLoggedIn) {
      setState(() {
        _selectedIndex = 0; // reset to Home on login/logout
      });
      _prevLoggedIn = _auth!.isLoggedIn;
    }
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuthChanged);
    super.dispose();
  }

  Widget _buildAppBarTitle(BuildContext context) {
    return Row(
      children: [
        Image.asset(
          'assets/logo34.png',
          width: 34,
          height: 34,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
        const SizedBox(width: 12),
        const Text(
          "Team Acedia",
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthModel>(context);
    if (!auth.initialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final pages = <Widget>[
      const HomePage(),
      if (auth.isLoggedIn) const EclipseClientPage(),
      if (auth.isLoggedIn) const CosmeticsPage(),
      if (auth.isLoggedIn && auth._accountType == "Developer") const AdminPage(),
      if (!auth.isLoggedIn) const LoginPage(),
      if (!auth.isLoggedIn) const RegisterPage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: _buildAppBarTitle(context),
        actions: [
          if (!auth.isLoggedIn)
            TextButton.icon(
              onPressed: () {
                  setState(() {
                    _selectedIndex = 1;
                  });
                },
              icon: const Icon(Icons.login),
              label: const Text("Login"),
            ),
          if (!auth.isLoggedIn)
            TextButton.icon(
              onPressed: () {
                  setState(() {
                    _selectedIndex = 2;
                  });
                },
              icon: const Icon(Icons.person_add),
              label: const Text("Register"),
            ),
          if (auth.isLoggedIn)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Center(child: Text("Hi, ${auth.username ?? 'Guest'}")),
            ),
          if (auth.isLoggedIn)
            IconButton(
              tooltip: "Logout",
              onPressed: () {
                _selectedIndex = 0;
                auth.logout();
              },
              icon: const Icon(Icons.logout),
            )
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        transitionBuilder: (child, animation) {
          return FadeTransition(opacity: animation, child: child);
        },
        child: pages[_selectedIndex],
      ),
      drawer: _buildDrawer(context, auth),
    );
  }

  Drawer _buildDrawer(BuildContext context, AuthModel auth) {
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            DrawerHeader(
              child: Row(
                children: [
                  Image.asset(
                    'assets/logo.png',
                    width: 64,
                    height: 64,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      auth.username == null
                          ? "TeamAcedia\nGuest"
                          : "${auth.username}\n${auth.accountType ?? 'Guest'}",
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),

                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.home),
              title: const Text("Home"),
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _selectedIndex = 0;
                });
              }
            ),
            if (!auth.isLoggedIn)
              ListTile(
                leading: const Icon(Icons.login),
                title: const Text("Login"),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _selectedIndex = 1;
                  });
                },
              ),
            if (!auth.isLoggedIn)
              ListTile(
                leading: const Icon(Icons.person_add),
                title: const Text("Register"),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _selectedIndex = 2;
                  });
                },
              ),
            if (auth.isLoggedIn)
              ListTile(
                leading: Image.asset("assets/eclipse.png", width: 24, height: 24),
                title: const Text("Eclipse"),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _selectedIndex = 1;
                  });
                }
              ),
            if (auth.isLoggedIn)
              ListTile(
                leading: const Icon(Icons.style),
                title: const Text("Cosmetics"),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _selectedIndex = 2;
                  });
                }
              ),
              if (auth.isLoggedIn)
              ListTile(
                leading: const Icon(Icons.qr_code),
                title: const Text("Redeem Reward Code"),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const UseCodePage()));
                }
              ),
              if (auth.isLoggedIn && auth._accountType == "Developer")
              ListTile(
                leading: const Icon(Icons.admin_panel_settings),
                title: const Text("Admin Panel"),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _selectedIndex = 3;
                  });
                }
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Text("© 2025 TeamAcedia", style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------- Pages --------------------

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with SingleTickerProviderStateMixin {
  final GlobalKey _scrollKey = GlobalKey();
  bool isLoading = true;
  List<dynamic> repos = [];

  late AnimationController _animationController;
  final List<_FloatingShape> _shapes = [];

  @override
  void initState() {
    super.initState();
    fetchRepos();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    // Create some random shapes for background effect
    for (int i = 0; i < 30; i++) {
      _shapes.add(_FloatingShape(
        position: Offset(Random().nextDouble(), Random().nextDouble()),
        size: Random().nextDouble() * 4 + 2, // tiny 2–6px squares
        speed: 0.1 + Random().nextDouble() * 0.3,
      ));
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> fetchRepos() async {
    final resp = await http.get(Uri.parse("https://api.github.com/orgs/TeamAcedia/repos"));

    if (resp.statusCode == 200) {
      List<dynamic> allRepos = jsonDecode(resp.body);

      allRepos = allRepos.where((repo) {
        final name = (repo['name'] ?? '').toString().toLowerCase();
        return name != '.github' && name != 'namelessclient' && name != 'luanti-no_place_rep_limit';
      }).toList();

      allRepos.sort((a, b) {
        const topRepos = ['CloakV4', 'EclipseClient'];
        final aIndex = topRepos.indexOf(a['name']);
        final bIndex = topRepos.indexOf(b['name']);

        if (aIndex != -1 && bIndex != -1) return aIndex.compareTo(bIndex);
        if (aIndex != -1) return -1;
        if (bIndex != -1) return 1;
        return 0;
      });

      setState(() {
        repos = allRepos;
        isLoading = false;
      });
    } else {
      setState(() {
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Gradient background
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.black87, Colors.black45],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),

          // Animated floating shapes
          AnimatedBuilder(
            animation: _animationController,
            builder: (_, __) {
              return CustomPaint(
                size: MediaQuery.of(context).size,
                painter: _ShapesPainter(_shapes, _animationController.value),
              );
            },
          ),

          // Main scrollable content
          DynMouseScroll(
            builder: (context, controller, physics) {
              return Scrollbar(
                controller: controller,
                thumbVisibility: true,
                interactive: true,
                child: SingleChildScrollView(
                  key: _scrollKey,
                  controller: controller,
                  physics: physics,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          children: [
                            const SizedBox(height: 40),
                            Align(
                              alignment: Alignment.center,
                              child: Text(
                                "Our Clients",
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue[200],
                                ),
                              ),
                            ),
                            const SizedBox(height: 40),
                            Row(
                              children: [
                                Expanded(
                                  child: Card(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    elevation: 6,
                                    clipBehavior: Clip.antiAlias,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [Colors.black45, Colors.black26],
                                            begin: Alignment.bottomRight,
                                            end: Alignment.topLeft,
                                          ),
                                        ),
                                        child: ListTile(
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                          title: const Text(
                                            "CloakV4",
                                            style: TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                          trailing: const Icon(Icons.open_in_new, color: Colors.white),
                                          onTap: () {
                                            openUrl("https://cloak-v4.web.app");
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Card(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    elevation: 6,
                                    clipBehavior: Clip.antiAlias,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [Colors.black45, Colors.black26],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                        ),
                                        child: ListTile(
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                          title: const Text(
                                            "EclipseClient",
                                            style: TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                          trailing: const Icon(Icons.open_in_new, color: Colors.white),
                                          onTap: () {
                                            openUrl("https://github.com/TeamAcedia/EclipseClient");
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 60),
                            
                            Align(
                              alignment: Alignment.center,
                              child: Text(
                                "Our Github Projects",
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue[200],
                                ),
                              ),
                            ),
                            const SizedBox(height: 40),
                            if (isLoading)
                              const CircularProgressIndicator(color: Colors.white)
                            else if (repos.isEmpty)
                              const Text(
                                "No repositories found.",
                                style: TextStyle(color: Colors.white70),
                              )
                            else
                              Column(
                                children: repos.map((repo) {
                                  return Card(
                                    elevation: 6,
                                    margin: const EdgeInsets.symmetric(vertical: 10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: ListTile(
                                      title: Text(repo["name"] ?? "Unnamed"),
                                      subtitle: Text(repo["description"] ?? "No description"),
                                      trailing: IconButton(
                                        icon: const Icon(Icons.open_in_new),
                                        onPressed: () {
                                          final url = repo["html_url"];
                                          openUrl(url); // Make sure you have openUrl implemented
                                        },
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            const SizedBox(height: 60),
                            Align(
                              alignment: Alignment.center,
                              child: Text(
                                "About us",
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue[200],
                                ),
                              ),
                            ),
                            const SizedBox(height: 40),
                            const Text(
                              "Community-driven project focused on building high-quality tools, clients, and experiences for players. Here you'll find our projects, account management, and more.",
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 16, color: Colors.white70),
                            ),
                            const SizedBox(height: 40),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _FloatingShape {
  Offset position;
  double size;
  double speed;
  _FloatingShape({
    required this.position,
    required this.size,
    required this.speed,
  });
}

class _ShapesPainter extends CustomPainter {
  final List<_FloatingShape> shapes;
  final double progress;
  _ShapesPainter(this.shapes, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.white.withOpacity(0.15)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4); // adds blur

    for (var shape in shapes) {
      // Move shape across screen
      double dx = shape.position.dx * size.width + progress * shape.speed * size.width;
      double dy = shape.position.dy * size.height + progress * shape.speed * size.height;

      // Wrap-around only when *fully outside*
      if (dx > size.width + shape.size) dx -= size.width + shape.size * 2;
      if (dy > size.height + shape.size) dy -= size.height + shape.size * 2;

      // Draw as a square
      final rect = Rect.fromLTWH(dx, dy, shape.size, shape.size);
      canvas.drawRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ShapesPainter oldDelegate) => true;
}

class CosmeticsPage extends StatefulWidget {
  const CosmeticsPage({super.key});

  @override
  State<CosmeticsPage> createState() => _CosmeticsPageState();
}

class _CosmeticsPageState extends State<CosmeticsPage> with SingleTickerProviderStateMixin {
  final GlobalKey _scrollKey = GlobalKey();
  late AnimationController _animationController;
  final List<_FloatingShape> _shapes = [];
  final AuthService _authService = AuthService();

  List<Cape> _capes = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();

    // Floating background animation
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    for (int i = 0; i < 30; i++) {
      _shapes.add(_FloatingShape(
        position: Offset(Random().nextDouble(), Random().nextDouble()),
        size: Random().nextDouble() * 4 + 2,
        speed: 0.1 + Random().nextDouble() * 0.3,
      ));
    }

    _authService.init().then((_) => _loadCosmetics());
  }

  Future<void> _loadCosmetics() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final capes = await _authService.getAllowedCosmetics();
      setState(() {
        _capes = capes;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Gradient background
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.black87, Colors.black45],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),

          // Floating shapes
          AnimatedBuilder(
            animation: _animationController,
            builder: (_, __) {
              return CustomPaint(
                size: MediaQuery.of(context).size,
                painter: _ShapesPainter(_shapes, _animationController.value),
              );
            },
          ),

          // Scrollable content
          DynMouseScroll(
            builder: (context, controller, physics) {
              return Scrollbar(
                controller: controller,
                thumbVisibility: true,
                interactive: true,
                child: SingleChildScrollView(
                  key: _scrollKey,
                  controller: controller,
                  physics: physics,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          children: [
                            const SizedBox(height: 40),
                            Text(
                              "Your Cosmetics",
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue[200],
                              ),
                            ),
                            const SizedBox(height: 40),

                            if (_loading)
                              const CircularProgressIndicator(color: Colors.white)
                            else if (_error != null)
                              Text("Error: $_error", style: const TextStyle(color: Colors.redAccent))
                            else if (_capes.isEmpty)
                              const Text("No cosmetics available.",
                                  style: TextStyle(color: Colors.white70))
                            else
                              GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(12),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: 2,
                              ),
                              itemCount: _capes.length,
                              itemBuilder: (context, index) {
                                final cape = _capes[index];
                                final imageBytes = base64Decode(cape.capePreview);

                                return Card(
                                  elevation: 6,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  clipBehavior: Clip.antiAlias,
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [Colors.black45, Colors.black26],
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.all(8.0),
                                            child: Image.memory(
                                              imageBytes,
                                              fit: BoxFit.contain,
                                              filterQuality: FilterQuality.none,
                                            ),
                                          ),
                                        ),

                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                                          child: Text(
                                            cape.capeId,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 60),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}


class UseCodePage extends StatefulWidget {
  const UseCodePage({super.key});

  @override
  State<UseCodePage> createState() => _UseCodePageState();
}

class _UseCodePageState extends State<UseCodePage>
    with SingleTickerProviderStateMixin {
  final _codeCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _submitting = false;
  String? _error;
  String? _success;

  final AuthService _authService = AuthService();

  late final AnimationController _animationController;
  final List<_FloatingShape> _shapes = [];

  @override
  void initState() {
    super.initState();

    // Animation controller for background shapes
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    // Create random shapes
    for (int i = 0; i < 30; i++) {
      _shapes.add(_FloatingShape(
        position: Offset(Random().nextDouble(), Random().nextDouble()),
        size: Random().nextDouble() * 4 + 2, // 2–6px squares
        speed: 0.1 + Random().nextDouble() * 0.3,
      ));
    }

    _authService.init();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _submitCode() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _submitting = true;
      _error = null;
      _success = null;
    });

    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() {
        _error = "Please enter a reward code.";
        _submitting = false;
      });
      return;
    }

    try {
      final result = await _authService.redeemRewardCode(code);
      if (result == "Reward code successfully claimed.") {
        setState(() => _success = result);
      } else {
        setState(() => _error = result);
      }
      
    } catch (e) {
      setState(() {
        _error = "Failed to redeem code: $e";
      });
    } finally {
      setState(() => _submitting = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Redeem Reward Code")),
      body: AnimatedBuilder(
        animation: _animationController,
        builder: (context, _) {
          return Stack(
            children: [
              // Gradient background
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.black87, Colors.black45],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
              // Floating shapes background
              CustomPaint(
                size: MediaQuery.of(context).size,
                painter: _ShapesPainter(_shapes, _animationController.value),
              ),
              // Form content
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Card(
                    margin: const EdgeInsets.all(24),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 6,
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Redeem your reward code',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _codeCtrl,
                              decoration: const InputDecoration(
                                labelText: "Reward Code",
                                hintText: "XXXX-YYYY",
                                border: OutlineInputBorder(),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? "Enter a code"
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(color: Colors.red),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            if (_success != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  _success!,
                                  style: const TextStyle(color: Colors.greenAccent),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ElevatedButton(
                              onPressed: _submitting ? null : _submitCode,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                backgroundColor:
                                    Theme.of(context).colorScheme.onSecondary,
                              ),
                              child: _submitting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child:
                                          CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text("Redeem"),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}



// -------------------- Auth screens --------------------

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with SingleTickerProviderStateMixin {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;
  String? _error;

  // Animated background
  late final AnimationController _animationController;
  final List<_FloatingShape> _shapes = [];

  Future<void> _doLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final auth = Provider.of<AuthModel>(context, listen: false);
      await auth.login(_user.text.trim(), _pass.text);
    } catch (e) {
      setState(() {
        _error = e.toString().replaceAll("Exception: ", "");
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();

    // Background animation
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    for (int i = 0; i < 30; i++) {
      _shapes.add(_FloatingShape(
        position: Offset(Random().nextDouble(), Random().nextDouble()),
        size: Random().nextDouble() * 4 + 2,
        speed: 0.1 + Random().nextDouble() * 0.3,
      ));
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: _animationController,
        builder: (context, _) {
          return Stack(
            children: [
              // Gradient background
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.black87, Colors.black45],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
              // Floating shapes
              CustomPaint(
                size: MediaQuery.of(context).size,
                painter: _ShapesPainter(_shapes, _animationController.value),
              ),
              // Login card
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Card(
                    margin: const EdgeInsets.all(24),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 6,
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Login to existing account',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _user,
                              decoration: const InputDecoration(
                                labelText: "Username",
                                border: OutlineInputBorder(),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty) ? "Enter username" : null,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _pass,
                              decoration: const InputDecoration(
                                labelText: "Password",
                                border: OutlineInputBorder(),
                              ),
                              obscureText: true,
                              validator: (v) {
                                if (v == null || v.isEmpty) return "Enter password";
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(color: Colors.red),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ElevatedButton(
                              onPressed: _loading ? null : _doLogin,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                backgroundColor: Theme.of(context).colorScheme.onSecondary,
                              ),
                              child: _loading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text("Login"),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}


class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> with SingleTickerProviderStateMixin {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;
  String? _error;
  bool _agreedToTos = false;

  // Background animation
  late final AnimationController _animationController;
  final List<_FloatingShape> _shapes = [];

  Future<void> _doRegister() async {
    if (!_formKey.currentState!.validate()) return;
    if (_pass.text != _pass2.text) {
      setState(() => _error = "Passwords do not match");
      return;
    }
    if (!_agreedToTos) {
      setState(() => _error = "You must agree to the Terms of Service");
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final auth = Provider.of<AuthModel>(context, listen: false);
      await auth.register(_user.text.trim(), _pass.text);
    } catch (e) {
      setState(() => _error = e.toString().replaceAll("Exception: ", ""));
    } finally {
      setState(() => _loading = false);
    }
  }

  void _showTosDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Terms of Service"),
        content: const SingleChildScrollView(
          child: Text(
            "By creating an account, you agree to the following:\n\n"
            "We only store your username and a securely hashed password used to log into our services, exclusively for login purposes.\n"
            "We do not collect personal information or IP addresses.\n"
            "We may store cosmetic preferences (such as skins, colors, or avatars) tied to your account to personalize your experience.\n\n"
            "If in-game messaging or social features are introduced, message content may be stored temporarily to support communication.\n"
            "Abuse, impersonation, or malicious behavior may result in account termination.\n"
            "You may request account deletion at any time through our Discord. Upon deletion, all associated account data will be removed within 7 business days.\n"
            "TeamAcedia reserves the right to terminate accounts at any time, with or without notice.\n"
            "This service is provided as-is, without warranty or guarantee of uptime or availability."
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();

    // Animation controller
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    for (int i = 0; i < 30; i++) {
      _shapes.add(_FloatingShape(
        position: Offset(Random().nextDouble(), Random().nextDouble()),
        size: Random().nextDouble() * 4 + 2,
        speed: 0.1 + Random().nextDouble() * 0.3,
      ));
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: _animationController,
        builder: (context, _) {
          return Stack(
            children: [
              // Gradient background
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.black87, Colors.black45],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
              // Floating shapes
              CustomPaint(
                size: MediaQuery.of(context).size,
                painter: _ShapesPainter(_shapes, _animationController.value),
              ),
              // Registration card
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Card(
                    margin: const EdgeInsets.all(24),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 6,
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Create Team Acedia Account',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _user,
                              decoration: const InputDecoration(
                                labelText: "Username",
                                border: OutlineInputBorder(),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty) ? "Enter username" : null,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _pass,
                              decoration: const InputDecoration(
                                labelText: "Password",
                                border: OutlineInputBorder(),
                              ),
                              obscureText: true,
                              validator: (v) {
                                if (v == null || v.isEmpty) return "Enter password";
                                if (v != _pass2.text) return "Passwords do not match";
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _pass2,
                              decoration: const InputDecoration(
                                labelText: "Confirm Password",
                                border: OutlineInputBorder(),
                              ),
                              obscureText: true,
                              validator: (v) {
                                if (v == null || v.isEmpty) return "Confirm password";
                                if (v != _pass.text) return "Passwords do not match";
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            // Terms of Service
                            Row(
                              children: [
                                Checkbox(
                                  value: _agreedToTos,
                                  onChanged: (v) {
                                    setState(() => _agreedToTos = v ?? false);
                                  },
                                ),
                                Expanded(
                                  child: Wrap(
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      const Text("I agree to the "),
                                      HoverLinkText(
                                        text: "Terms of Service & Privacy Policy",
                                        onTap: _showTosDialog,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(color: Colors.red),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ElevatedButton(
                              onPressed: (_loading || !_agreedToTos) ? null : _doRegister,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                backgroundColor: Theme.of(context).colorScheme.onSecondary,
                              ),
                              child: _loading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text("Register"),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}


class EclipseClientPage extends StatefulWidget {
  const EclipseClientPage({super.key});

  @override
  State<EclipseClientPage> createState() => _EclipseClientPageState();
}

class _EclipseClientPageState extends State<EclipseClientPage>
    with SingleTickerProviderStateMixin {
  final GlobalKey _scrollKey = GlobalKey();

  late AnimationController _animationController;
  final List<_FloatingShape> _shapes = [];

  @override
  void initState() {
    super.initState();

    // Animation controller for floating shapes
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    // Random shapes for background effect
    for (int i = 0; i < 30; i++) {
      _shapes.add(_FloatingShape(
        position: Offset(Random().nextDouble(), Random().nextDouble()),
        size: Random().nextDouble() * 4 + 2,
        speed: 0.1 + Random().nextDouble() * 0.3,
      ));
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Gradient background
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.black87, Colors.black45],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          // Floating shapes
          AnimatedBuilder(
            animation: _animationController,
            builder: (_, __) {
              return CustomPaint(
                size: MediaQuery.of(context).size,
                painter: _ShapesPainter(_shapes, _animationController.value),
              );
            },
          ),
          // Main scrollable content
          SingleChildScrollView(
            key: _scrollKey,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    children: [
                      const SizedBox(height: 40),
                      Align(
                        alignment: Alignment.center,
                        child: Text(
                          "Eclipse Client",
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue[200],
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),
                      Row(
                        children: [
                          Expanded(
                            child: Card(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              elevation: 6,
                              clipBehavior: Clip.antiAlias,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [Colors.black45, Colors.black26],
                                      begin: Alignment.bottomRight,
                                      end: Alignment.topLeft,
                                    ),
                                  ),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                    title: const Text(
                                      "Eclipse Client",
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    subtitle: const Text(
                                      "Community-driven Luanti client with lots of cool features.",
                                      style: TextStyle(color: Colors.white70),
                                    ),
                                    trailing: const Icon(
                                      Icons.open_in_new,
                                      color: Colors.white,
                                    ),
                                    onTap: () {
                                      openUrl(
                                          "https://github.com/TeamAcedia/EclipseClient");
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 60),
                      Align(
                        alignment: Alignment.center,
                        child: Text(
                          "About Eclipse Client",
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue[200],
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),
                      const Text(
                        "Eclipse Client is a modern Luanti client developed by TeamAcedia. "
                        "It features enhanced gameplay options, cosmetics, and utilities for an optimized experience.",
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Colors.white70),
                      ),
                      const SizedBox(height: 40),
                      const Text(
                        "Click the card above to visit the GitHub repository for Eclipse Client.",
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Colors.white70),
                      ),
                      const SizedBox(height: 60),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> with SingleTickerProviderStateMixin {
  final GlobalKey _scrollKey = GlobalKey();
  late AnimationController _animationController;
  final List<_FloatingShape> _shapes = [];
  final AuthService _authService = AuthService();
  List<User> _users = [];
  List<RewardCode> _rewardCodes = [];
  final Map<String, TextEditingController> _userControllers = {};
  final Map<String, TextEditingController> _rewardControllers = {};
  final Map<String, TextEditingController> _rewardMaxControllers = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    for (int i = 0; i < 30; i++) {
      _shapes.add(_FloatingShape(
        position: Offset(Random().nextDouble(), Random().nextDouble()),
        size: Random().nextDouble() * 4 + 2,
        speed: 0.1 + Random().nextDouble() * 0.3,
      ));
    }

    _authService.init().then((_) => _loadData());
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final users = await _authService.getAllUsers();
    final rewardCodes = await _authService.getAllRewardCodes();

    setState(() {
      _users = users;
      _rewardCodes = rewardCodes;

      _userControllers.clear();
      for (var u in users) {
        _userControllers[u.username] = TextEditingController(text: u.accountType);
      }

      _rewardControllers.clear();
      _rewardMaxControllers.clear();
      for (var r in rewardCodes) {
        _rewardControllers[r.id] = TextEditingController(text: r.reward);
        _rewardMaxControllers[r.id] = TextEditingController(text: r.maxUses.toString());
      }

      _loading = false;
    });
  }

  Future<void> _updateAccountType(User user) async {
    final newType = _userControllers[user.username]?.text.trim();
    if (newType == null || newType.isEmpty) return;

    try {
      await _authService.setAccountType(user.username, newType);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("${user.username}'s account type updated to $newType")),
      );
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to update: $e")),
      );
    }
  }

  Future<void> _updateRewardCode(RewardCode code, {required String newId}) async {
    final newReward = _rewardControllers[code.id]?.text.trim();
    final newMax = int.tryParse(_rewardMaxControllers[code.id]?.text.trim() ?? '');

    if (newReward == null || newReward.isEmpty || newMax == null || newId.isEmpty) return;

    try {
      await _authService.updateRewardCode(code.id, newReward, newMax, newId);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Reward code ${code.id} updated")),
      );
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to update reward code: $e")),
      );
    }
  }


  Future<void> _deleteRewardCode(String codeId) async {
    try {
      await _authService.deleteRewardCode(codeId);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Reward code $codeId deleted")),
      );
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to delete reward code: $e")),
      );
    }
  }

  Future<void> _createRewardCode() async {
    try {
      await _authService.createRewardCode();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Reward code created")),
      );
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Failed to create reward code: $e")),
      );
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    for (var c in _userControllers.values) c.dispose();
    for (var c in _rewardControllers.values) c.dispose();
    for (var c in _rewardMaxControllers.values) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Gradient background
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.black87, Colors.black45],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),

          // Floating shapes
          AnimatedBuilder(
            animation: _animationController,
            builder: (_, __) {
              return CustomPaint(
                size: MediaQuery.of(context).size,
                painter: _ShapesPainter(_shapes, _animationController.value),
              );
            },
          ),

          // Scrollable content
          DynMouseScroll(
            builder: (context, controller, physics) {
              return Scrollbar(
                controller: controller,
                thumbVisibility: true,
                interactive: true,
                child: SingleChildScrollView(
                  key: _scrollKey,
                  controller: controller,
                  physics: physics,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 40),
                            Text(
                              "Admin Panel",
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue[200],
                              ),
                            ),
                            const SizedBox(height: 40),

                            // Users Section
                            const Text("Users", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 12),
                            if (_loading)
                              const Text("Loading users...", style: TextStyle(color: Colors.white70))
                            else if (_users.isEmpty)
                              const Text("No users found.", style: TextStyle(color: Colors.white70))
                            else
                              Column(
                                children: _users.map((user) {
                                  final controller = _userControllers[user.username]!;
                                  return Card(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    elevation: 6,
                                    clipBehavior: Clip.antiAlias,
                                    margin: const EdgeInsets.symmetric(vertical: 8),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12.0),
                                      child: Row(
                                        children: [
                                          SizedBox(width: 40, child: Text("${user.id}", style: const TextStyle(color: Colors.white))),
                                          const SizedBox(width: 16),
                                          Expanded(flex: 2, child: Text(user.username, style: const TextStyle(color: Colors.white))),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            flex: 2,
                                            child: TextField(
                                              controller: controller,
                                              decoration: const InputDecoration(
                                                labelText: "Account Type",
                                                labelStyle: TextStyle(color: Colors.white70),
                                                filled: true,
                                                fillColor: Colors.black26,
                                                border: OutlineInputBorder(),
                                                isDense: true,
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                              ),
                                              style: const TextStyle(color: Colors.white),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          ElevatedButton(onPressed: () => _updateAccountType(user), child: const Text("Update")),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            const SizedBox(height: 40),

                            // Reward Codes Section
                            const Text("Reward Codes", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 12),
                            if (_loading)
                              const Text("Loading reward codes...", style: TextStyle(color: Colors.white70))
                            else if (_rewardCodes.isEmpty)
                              const Text("No reward codes found.", style: TextStyle(color: Colors.white70))
                            else
                              Column(
                                children: _rewardCodes.map((code) {
                                  // Add controller for code ID
                                  final codeController = TextEditingController(text: code.id);
                                  final rewardController = _rewardControllers[code.id]!;
                                  final maxController = _rewardMaxControllers[code.id]!;

                                  return Card(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    elevation: 6,
                                    clipBehavior: Clip.antiAlias,
                                    margin: const EdgeInsets.symmetric(vertical: 8),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12.0),
                                      child: Row(
                                        children: [
                                          // Editable Code ID
                                          SizedBox(
                                            width: 150,
                                            child: TextField(
                                              controller: codeController,
                                              decoration: const InputDecoration(
                                                labelText: "Code ID",
                                                labelStyle: TextStyle(color: Colors.white70),
                                                filled: true,
                                                fillColor: Colors.black26,
                                                border: OutlineInputBorder(),
                                                isDense: true,
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                              ),
                                              style: const TextStyle(color: Colors.white),
                                            ),
                                          ),
                                          const SizedBox(width: 12),

                                          // Reward
                                          Expanded(
                                            flex: 2,
                                            child: TextField(
                                              controller: rewardController,
                                              decoration: const InputDecoration(
                                                labelText: "Reward",
                                                labelStyle: TextStyle(color: Colors.white70),
                                                filled: true,
                                                fillColor: Colors.black26,
                                                border: OutlineInputBorder(),
                                                isDense: true,
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                              ),
                                              style: const TextStyle(color: Colors.white),
                                            ),
                                          ),
                                          const SizedBox(width: 12),

                                          // Max Uses
                                          SizedBox(
                                            width: 80,
                                            child: TextField(
                                              controller: maxController,
                                              keyboardType: TextInputType.number,
                                              decoration: const InputDecoration(
                                                labelText: "Max Uses",
                                                labelStyle: TextStyle(color: Colors.white70),
                                                filled: true,
                                                fillColor: Colors.black26,
                                                border: OutlineInputBorder(),
                                                isDense: true,
                                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                              ),
                                              style: const TextStyle(color: Colors.white),
                                            ),
                                          ),
                                          const SizedBox(width: 12),

                                          // Total Uses (read-only)
                                          SizedBox(
                                            width: 60,
                                            child: Text(
                                              "${code.uses}",
                                              style: const TextStyle(color: Colors.white70),
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                          const SizedBox(width: 12),

                                          // Update Button
                                          ElevatedButton(
                                            onPressed: () => _updateRewardCode(code, newId: codeController.text.trim()),
                                            child: const Text("Update"),
                                          ),
                                          const SizedBox(width: 8),

                                          // Delete Button
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                            onPressed: () => _deleteRewardCode(code.id),
                                            child: const Text("Delete"),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              if (!_loading) ...[
                                const SizedBox(height: 8),
                                // Create Reward Code Button
                                ElevatedButton(
                                  onPressed: _createRewardCode,
                                  style: ElevatedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                                  ),
                                  child: const Text(
                                    "Create Reward Code",
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.normal,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            const SizedBox(height: 60),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
