// lib/main.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:media_kit/media_kit.dart';

import 'firebase_config.dart';
import 'api_service.dart';
import 'episode_screen.dart';
import 'models.dart';
import 'movie_detail_screen.dart';
import 'profile_screen.dart';
import 'vip_service.dart';
import 'wavy_title.dart';
import 'app_theme.dart';
import 'app_dialogs.dart';
import 'widgets/app_bar_actions.dart';
import 'widgets/app_bottom_nav.dart';
import 'widgets/category_chooser_view.dart';
import 'widgets/highlight_dialog.dart';
import 'widgets/home_hub_view.dart';
import 'widgets/movie_tab_view.dart';
import 'widgets/tv_streaming_view.dart';
import 'favorite_manager.dart';
import 'device_manager.dart' as dm;
import 'watch_history_screen.dart';
import 'short_player_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  try {
    await FirebaseSetup.initialize();
  } catch (e) {
    debugPrint("Firebase Initialize Error: $e");
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: MovieListScreen(),
    );
  }
}

class MovieListScreen extends StatefulWidget {
  const MovieListScreen({super.key});

  @override
  State<MovieListScreen> createState() => _MovieListScreenState();
}

class _MovieListScreenState extends State<MovieListScreen>
    with SingleTickerProviderStateMixin {
  Map<String, List<dynamic>> rawData = {};
  Map<String, List<dynamic>> originalRawData = {};
  List<dynamic> favoriteItems = [];
  List<dynamic> allItems = [];

  bool isLoading = true;
  bool isUserVip = false;
  bool isAdultUnlocked = false;
  bool _showCategoryChooser = false;
  bool _hasShownStartupHighlight = false;
  bool _isHighlightDialogOpen = false;
  bool _isForceUpdateRequired = false;
  bool _isTvFullscreen = false;
  int _bottomNavIndex = 0;

  AppThemeOption currentTheme = AppThemeOption.themes[0];
  late TabController _tabController;

  final Map<String, String> selectedSubCategories = {};
  final Random _random = Random();
  StreamSubscription<bool>? _deviceSessionSubscription;
  String? _lastVerifiedUid;

  @override
  void initState() {
    super.initState();

    _tabController = TabController(
      length: ApiService.categoryUrls.length,
      vsync: this,
    );

    _initializeAppDataSafely();

    _tabController.addListener(() {
      if (!mounted) return;

      if (!_tabController.indexIsChanging) {
        final currentCategory =
            ApiService.categoryUrls.keys.elementAt(_tabController.index);

        if (currentCategory == '18+' || currentCategory == 'ซีรีย์จอตั้ง 18+') {
          setState(() {
            isAdultUnlocked = false;
          });
          _showCombinedAdultVpnDialog();
        }
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForceUpdate();
    });
  }

  @override
  void dispose() {
    _deviceSessionSubscription?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  // ============================================================
  // INITIALIZE
  // ============================================================

  Future<void> _initializeAppDataSafely() async {
    try {
      await _loadSavedTheme();
    } catch (e) {
      debugPrint("Theme Load Error (Handled): $e");
    }

    try {
      await _checkVipStatusOnStartup();
    } catch (e) {
      debugPrint("VIP Check Error (Handled): $e");
    }

    try {
      _verifyDeviceSession();
    } catch (e) {
      debugPrint("Device Session Error (Handled): $e");
    }

    try {
      await fetchData();
    } catch (e) {
      debugPrint("Fetch Data Error (Handled): $e");
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // DEVICE SESSION
  // ============================================================

  void _verifyDeviceSession({bool forceRegister = false}) async {
    try {
      User? user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        await Future.delayed(const Duration(seconds: 2));
        user = FirebaseAuth.instance.currentUser;
      }

      if (user == null) {
        _lastVerifiedUid = null;
        return;
      }

      final bool uidChanged = _lastVerifiedUid != user.uid;
      if (forceRegister || uidChanged || _deviceSessionSubscription == null) {
        await dm.DeviceManager.checkAndRegisterDevice();
        _lastVerifiedUid = user.uid;
      }

      if (!mounted || FirebaseAuth.instance.currentUser == null) {
        return;
      }

      if (uidChanged || _deviceSessionSubscription == null) {
        await _deviceSessionSubscription?.cancel();

        _deviceSessionSubscription =
            dm.DeviceManager.watchDeviceSession().listen((isStillActive) {
          if (!isStillActive &&
              mounted &&
              FirebaseAuth.instance.currentUser != null) {
            FirebaseAuth.instance.signOut();

            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (context) => AlertDialog(
                backgroundColor: currentTheme.cardColor,
                title: Text(
                  'แจ้งเตือนการเข้าสู่ระบบ',
                  style: TextStyle(color: currentTheme.textColor),
                ),
                content: Text(
                  'มีการเข้าสู่ระบบบัญชีนี้ครบ 4 เครื่องแล้ว คุณถูกออกจากระบบจากอุปกรณ์นี้',
                  style: TextStyle(color: currentTheme.subtitleColor),
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      if (mounted) setState(() {});
                    },
                    child: Text(
                      'ตกลง',
                      style: TextStyle(color: currentTheme.accentColor),
                    ),
                  ),
                ],
              ),
            );
          }
        });
      }
    } catch (e) {
      debugPrint("Verify Device Session Error: $e");
    }
  }

  // ============================================================
  // ADULT DIALOG
  // ============================================================

  void _showCombinedAdultVpnDialog() {
    showAdultVpnDialog(
      context: context,
      theme: currentTheme,
      onConfirm: () {
        if (!mounted) return;
        setState(() {
          isAdultUnlocked = true;
        });
      },
      onCancel: () {
        if (!mounted) return;
        setState(() {
          isAdultUnlocked = false;
        });
      },
    );
  }

  // ============================================================
  // STARTUP RANDOM HIGHLIGHT POPUP (EXCLUDING 18+)
  // ============================================================

  void _maybeShowStartupHighlightDialog() {
    if (!mounted ||
        isLoading ||
        rawData.isEmpty ||
        _hasShownStartupHighlight ||
        _isHighlightDialogOpen ||
        _isForceUpdateRequired) {
      return;
    }
    if (_bottomNavIndex != 0 || _showCategoryChooser) {
      return;
    }

    _hasShownStartupHighlight = true;

    StartupHighlightDialog.show(
      context: context,
      rawData: rawData,
      theme: currentTheme,
      onWatchNow: (categoryKey, item) {
        _openItemDetail(categoryKey, item);
      },
      onOpen: () {
        if (mounted) {
          setState(() => _isHighlightDialogOpen = true);
        }
      },
      onClose: () {
        if (mounted) {
          setState(() => _isHighlightDialogOpen = false);
        }
      },
    );
  }

  // ============================================================
  // THEME
  // ============================================================

  Future<void> _loadSavedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeId = prefs.getString('selected_theme_id');

      if (themeId != null && mounted) {
        setState(() {
          currentTheme = AppThemeOption.getTheme(themeId);
        });
      }
    } catch (e) {
      debugPrint("Load Theme Error: $e");
    }
  }

  Future<void> _changeTheme(AppThemeOption newTheme) async {
    if (!mounted) return;

    setState(() {
      currentTheme = newTheme;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('selected_theme_id', newTheme.id);
    } catch (e) {
      debugPrint("Save Theme Error: $e");
    }
  }

  // ============================================================
  // FAVORITES
  // ============================================================

  Future<void> _loadAndMatchFavorites() async {
    try {
      final loadedFavs = await FavoriteManager.loadAndMatchFavorites(rawData);
      if (mounted) {
        setState(() {
          favoriteItems = loadedFavs;
        });
      }
    } catch (e) {
      debugPrint("Load Favorites Error: $e");
    }
  }

  bool isFavorite(dynamic item) {
    return favoriteItems.contains(item);
  }

  void toggleFavorite(dynamic item) {
    if (!mounted) return;

    setState(() {
      if (isFavorite(item)) {
        favoriteItems.remove(item);
      } else {
        favoriteItems.add(item);
      }
    });

    try {
      FavoriteManager.saveFavorites(favoriteItems);
    } catch (e) {
      debugPrint("Save Favorites Error: $e");
    }
  }

  // ============================================================
  // VIP
  // ============================================================

  Future<void> _checkVipStatusOnStartup() async {
    try {
      final vipStatus = await VipService.checkAndUpdateVipStatus();
      if (mounted) {
        setState(() {
          isUserVip = vipStatus;
        });
      }
    } catch (e) {
      debugPrint("VIP Status Check Error: $e");
    }
  }

  // ============================================================
  // FORCE UPDATE
  // ============================================================

  Future<void> _checkForceUpdate() async {
    try {
      final updateInfo = await ApiService.checkAppVersion();

      if (updateInfo != null && mounted) {
        final updateUrl = updateInfo['update_url'];
        if (updateUrl != null && updateUrl.isNotEmpty) {
          setState(() {
            _isForceUpdateRequired = true;
          });
          AppDialogs.showForceUpdate(context, currentTheme, updateUrl);
        }
      }
    } catch (e) {
      debugPrint("Check Force Update Error: $e");
    }
  }

  // ============================================================
  // FETCH DATA & BUILD ITEMS
  // ============================================================

  List<dynamic> _buildAllItems(Map<String, List<dynamic>> data) {
    final result = <dynamic>[];
    for (final list in data.values) {
      result.addAll(list);
    }
    return result;
  }

  Future<void> fetchData() async {
    try {
      final result = await ApiService.fetchAllData();

      if (!mounted) return;

      final newRawData = result['rawData'] as Map<String, List<dynamic>>? ?? {};
      final newOriginalRawData =
          result['originalRawData'] as Map<String, List<dynamic>>? ?? {};
      final newAllItems = _buildAllItems(newRawData);

      setState(() {
        rawData = newRawData;
        originalRawData = newOriginalRawData;
        allItems = newAllItems;
        isLoading = false;
      });

      if (result['hasError'] == true) {
        AppDialogs.showTopBanner(
          context,
          "อินเทอร์เน็ตมีปัญหาหรือเชื่อมต่อไม่ได้ กรุณาเปิด-ปิดเน็ตใหม่ หรือลากหน้าจอลงเพื่อรีเฟรช",
        );
      }

      await _loadAndMatchFavorites();

      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _maybeShowStartupHighlightDialog();
        });
      }
    } catch (e) {
      debugPrint("Fetch Data Main Error: $e");
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> fetchSubCategoryData(
      String categoryKey, String subCategory) async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      final fetchedItems = await ApiService.fetchSubCategoryItems(
        categoryKey: categoryKey,
        subCategory: subCategory,
        originalRawData: originalRawData,
      );

      if (!mounted) return;

      if (fetchedItems != null) {
        rawData[categoryKey] = fetchedItems;
        final newAllItems = _buildAllItems(rawData);

        setState(() {
          allItems = newAllItems;
          isLoading = false;
        });
      } else {
        setState(() {
          isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Fetch SubCategory Error: $e");
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  void _openItemDetail(String categoryKey, dynamic item) {
    if (_isForceUpdateRequired) return;
    final categoryItems = rawData[categoryKey] ?? const [];
    if (item is SeriesGroup && item.stations.length > 1) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EpisodeScreen(
            group: item,
            theme: currentTheme,
            categoryKey: categoryKey,
            categoryItems: categoryItems,
            allItems: allItems,
            isFavorite: isFavorite,
            onFavoriteToggle: toggleFavorite,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MovieDetailScreen(
            item: item,
            categoryKey: categoryKey,
            categoryItems: categoryItems,
            allItems: allItems,
            theme: currentTheme,
            isFavorite: isFavorite,
            onFavoriteToggle: toggleFavorite,
          ),
        ),
      );
    }
  }

  void _openCategoryTabByName(String categoryKey) {
    if (_isForceUpdateRequired) return;
    final keys = ApiService.categoryUrls.keys.toList();
    final idx = keys.indexOf(categoryKey);
    if (idx != -1 && _tabController.length > idx) {
      setState(() {
        _showCategoryChooser = false;
        _bottomNavIndex = 2;
        _isTvFullscreen = false;
      });
      _tabController.animateTo(idx);
    }
  }

  void _selectCategoryFromChooser(int tabIndex) {
    if (_isForceUpdateRequired) return;
    if (tabIndex < 0 || tabIndex >= _tabController.length) return;
    setState(() {
      _showCategoryChooser = false;
      _bottomNavIndex = 2;
      _isTvFullscreen = false;
    });
    _tabController.animateTo(tabIndex);
  }

  bool _hasPlayableStation(dynamic item) {
    if (item is Station) {
      return item.url.trim().isNotEmpty;
    }
    if (item is SeriesGroup && item.stations.isNotEmpty) {
      return item.stations.any((s) => s.url.trim().isNotEmpty);
    }
    return false;
  }

  List<dynamic> _getVerticalSeriesPool() {
    final pool = <dynamic>[];
    pool.addAll(rawData['ซีรีส์จอตั้ง'] ?? const []);
    pool.addAll(rawData['ซีรีย์จอตั้ง 18+'] ?? const []);
    return pool.where(_hasPlayableStation).toList();
  }

  void _playRandomShort() {
    if (_isForceUpdateRequired) return;
    if (isLoading) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กำลังโหลดข้อมูลซีรีส์จอตั้ง...')),
      );
      return;
    }

    final pool = _getVerticalSeriesPool();
    if (pool.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('ไม่พบรายการที่เล่นได้ในหมวดซีรีส์จอตั้ง')),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShortPlayerScreen(
          pool: pool,
          theme: currentTheme,
        ),
      ),
    );
  }

  Future<void> _openProfilePage() async {
    if (_isForceUpdateRequired) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(
          isVip: isUserVip,
          currentTheme: currentTheme,
          rawData: rawData,
          onThemeChanged: (newTheme) {
            _changeTheme(newTheme);
          },
          onVipChanged: (s) {
            if (!mounted) return;
            setState(() {
              isUserVip = s;
            });
          },
        ),
      ),
    );

    await _checkVipStatusOnStartup();
    await _loadAndMatchFavorites();
    _verifyDeviceSession();
  }

  void _handleBottomNavTap(int index) {
    if (_isForceUpdateRequired) return;
    if (index == 4) {
      _playRandomShort();
      return;
    }

    if (index == 2) {
      setState(() {
        _bottomNavIndex = 2;
        _showCategoryChooser = true;
        _isTvFullscreen = false;
      });
      return;
    }

    setState(() {
      _bottomNavIndex = index;
      _showCategoryChooser = false;
      if (index != 1) {
        _isTvFullscreen = false;
      }
    });

    if (index == 0 && _tabController.length > 0) {
      _tabController.animateTo(0);
    }
  }

  Widget _buildActiveBody() {
    if (_bottomNavIndex == 2 && _showCategoryChooser) {
      return CategoryChooserView(
        rawData: rawData,
        theme: currentTheme,
        selectedCategoryIndex: _tabController.index,
        onSelectCategory: _selectCategoryFromChooser,
      );
    }

    if (_bottomNavIndex == 3) {
      return BottomSecondaryTabView(
        theme: currentTheme,
        icon: Icons.rocket_launch_outlined,
        title: 'รอติดตามอัปเดตฟีเจอร์ใหม่',
        subtitle:
            'กำลังเตรียมฟีเจอร์ กิจกรรม และลูกเล่นใหม่ ๆ เพิ่มเติมเร็ว ๆ นี้',
      );
    }

    if (isLoading) {
      return Center(
        child: CircularProgressIndicator(
          color: currentTheme.accentColor,
        ),
      );
    }

    if (_bottomNavIndex == 1) {
      final tvItems = rawData['TV'] ?? rawData['ทีวี'] ?? const [];
      return TvStreamingView(
        items: tvItems,
        theme: currentTheme,
        onRefresh: fetchData,
        onFullscreenChanged: (fullscreen) {
          if (!mounted) return;
          setState(() {
            _isTvFullscreen = fullscreen;
          });
        },
        onBackToHome: () {
          setState(() {
            _bottomNavIndex = 0;
            _showCategoryChooser = false;
            _isTvFullscreen = false;
          });
        },
      );
    }

    if (_bottomNavIndex == 0) {
      return HomeHubView(
        rawData: rawData,
        theme: currentTheme,
        isAdultUnlocked: isAdultUnlocked,
        onRefresh: fetchData,
        onItemTap: _openItemDetail,
        onViewAllCategory: _openCategoryTabByName,
        onAdultLockTriggered: _showCombinedAdultVpnDialog,
      );
    }

    return TabBarView(
      controller: _tabController,
      children: ApiService.categoryUrls.keys.map((k) {
        final items = rawData[k] ?? [];

        return MovieTabView(
          categoryKey: k,
          items: items,
          allCategoryItemsMap: rawData,
          theme: currentTheme,
          selectedSubCategories: selectedSubCategories,
          isAdultUnlocked: isAdultUnlocked,
          onSubCategorySelected: (catKey, label) {
            setState(() {
              selectedSubCategories[catKey] = label;
            });
            fetchSubCategoryData(catKey, label);
          },
          onRefresh: fetchData,
          isFavorite: isFavorite,
          onFavoriteToggle: toggleFavorite,
          onAdultLockTriggered: _showCombinedAdultVpnDialog,
        );
      }).toList(),
    );
  }

  // ============================================================
  // BUILD UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final isStreamingTab = _bottomNavIndex == 1;
    final showCategoryTabs = _bottomNavIndex == 2 && !_showCategoryChooser;

    return Scaffold(
      backgroundColor: currentTheme.backgroundColor,
      body: CustomPaint(
        painter: GridBackgroundPainter(theme: currentTheme),
        child: Scaffold(
          backgroundColor: Colors.transparent,

          // ==================================================
          // APP BAR
          // ==================================================
          appBar: isStreamingTab
              ? null
              : AppBar(
                  backgroundColor:
                      currentTheme.backgroundColor.withValues(alpha: 0.9),
                  elevation: 0,
                  title: const WavyAppBarTitle(title: 'Meow Series'),
                  actions: [
                    IconButton(
                      icon: Icon(Icons.history, color: currentTheme.textColor),
                      tooltip: 'ประวัติการรับชม',
                      onPressed: () {
                        if (_isForceUpdateRequired) return;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => WatchHistoryScreen(
                              theme: currentTheme,
                              rawData: rawData,
                            ),
                          ),
                        );
                      },
                    ),
                    MovieAppBarActions(
                      allItems: allItems,
                      favoriteItems: favoriteItems,
                      isUserVip: isUserVip,
                      theme: currentTheme,
                      onFavoriteToggle: toggleFavorite,
                    ),
                    const SizedBox(width: 4),
                  ],
                  bottom: showCategoryTabs
                      ? TabBar(
                          controller: _tabController,
                          isScrollable: true,
                          indicatorColor: currentTheme.accentColor,
                          labelColor: currentTheme.accentColor,
                          unselectedLabelColor: currentTheme.subtitleColor,
                          tabs: ApiService.categoryUrls.keys
                              .map((k) => Tab(text: k))
                              .toList(),
                        )
                      : null,
                ),

          // ==================================================
          // FLOATING ACTION BUTTON (PROFILE)
          // ==================================================
          floatingActionButton: isStreamingTab
              ? null
              : SizedBox(
                  width: 60,
                  height: 64,
                  child: FloatingActionButton(
                    backgroundColor: currentTheme.accentColor,
                    foregroundColor: Colors.white,
                    elevation: 4,
                    onPressed: _openProfilePage,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.person,
                          color: isUserVip ? Colors.amber : Colors.white,
                          size: 24,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'โปรไฟล์',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.fade,
                          style: TextStyle(
                            color: isUserVip ? Colors.amber : Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            height: 1.05,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

          // ==================================================
          // BODY & BOTTOM NAV
          // ==================================================
          body: _buildActiveBody(),
          bottomNavigationBar: (isStreamingTab && _isTvFullscreen)
              ? null
              : AppBottomNavBar(
                  currentIndex: _bottomNavIndex,
                  theme: currentTheme,
                  onTap: _handleBottomNavTap,
                ),
        ),
      ),
    );
  }
}
