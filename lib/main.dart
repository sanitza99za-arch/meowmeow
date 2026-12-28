// lib/main.dart
import 'dart:async';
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
import 'widgets/adult_pin_dialog.dart';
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
  bool _isPinDialogOpen = false;
  bool _showCategoryChooser = false;
  bool _hasShownStartupHighlight = false;
  bool _isHighlightDialogOpen = false;
  bool _isForceUpdateRequired = false;
  bool _isTvFullscreen = false;
  int _bottomNavIndex = 0;
  int _lastTappedTabIndex = 0;

  final ValueNotifier<int> _favoriteRevision = ValueNotifier<int>(0);

  AppThemeOption currentTheme = AppThemeOption.themes[0];
  late TabController _tabController;
  final Map<int, ScrollController> _tabScrollControllers = {};

  final Map<String, String> selectedSubCategories = {};
  StreamSubscription<bool>? _deviceSessionSubscription;
  String? _lastVerifiedUid;

  @override
  void initState() {
    super.initState();

    final tabCount = ApiService.categoryUrls.length;
    _tabController = TabController(
      length: tabCount,
      vsync: this,
    );

    for (int i = 0; i < tabCount; i++) {
      _tabScrollControllers[i] = ScrollController();
    }

    _initializeAppDataSafely();

    _tabController.addListener(() {
      if (!mounted) return;
      final keys = ApiService.categoryUrls.keys.toList();
      if (_tabController.index < 0 || _tabController.index >= keys.length) {
        return;
      }

      if (!_tabController.indexIsChanging) {
        _lastTappedTabIndex = _tabController.index;
      }

      final currentCategory = keys[_tabController.index];

      // ออกจากหมวด 18+/20+ ให้รีเซ็ตสถานะปลดล็อกทันที
      if (!_isAdultCategoryKey(currentCategory) && isAdultUnlocked) {
        setState(() {
          isAdultUnlocked = false;
        });
      }

      if (!_tabController.indexIsChanging &&
          _isAdultCategoryKey(currentCategory) &&
          !isAdultUnlocked) {
        _handleAdultLockTriggered();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForceUpdate();
    });
  }

  @override
  void dispose() {
    _favoriteRevision.dispose();
    _deviceSessionSubscription?.cancel();
    for (final controller in _tabScrollControllers.values) {
      controller.dispose();
    }
    _tabScrollControllers.clear();
    _tabController.dispose();
    super.dispose();
  }

  ScrollController _scrollControllerForTab(int index) {
    return _tabScrollControllers.putIfAbsent(index, () => ScrollController());
  }

  void _scrollTabToTop(int index) {
    final controller = _tabScrollControllers[index];
    if (controller != null &&
        controller.hasClients &&
        controller.positions.length == 1 &&
        controller.offset > 0) {
      controller.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  bool _canScrollCurrentCategoryTabToTop() {
    if (_bottomNavIndex != 2 || _showCategoryChooser || isLoading) {
      return false;
    }
    final controller = _tabScrollControllers[_tabController.index];
    if (controller == null ||
        !controller.hasClients ||
        controller.positions.length != 1) {
      return false;
    }
    return controller.offset > 600;
  }

  bool _isAdultCategoryKey(String categoryKey) {
    final k = categoryKey.trim().toLowerCase();
    return k.contains('18+') ||
        k.contains('20+') ||
        k.contains('ผู้ใหญ่') ||
        k.contains('adult') ||
        k.contains('xxx') ||
        RegExp(r'(^|[^a-z])av([^a-z]|$)').hasMatch(k);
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
  // ADULT PIN DIALOG
  // ============================================================

  Future<void> _handleAdultLockTriggered({
    String? pendingCategoryKey,
    dynamic pendingItem,
    bool openViewAll = false,
    bool openRandomShort = false,
  }) async {
    if (!mounted || _isPinDialogOpen) return;

    _isPinDialogOpen = true;
    bool unlocked = false;
    try {
      unlocked = await AdultPinDialog.show(
        context: context,
        theme: currentTheme,
      );
    } finally {
      _isPinDialogOpen = false;
    }

    if (!mounted) return;

    if (!unlocked) {
      setState(() {
        isAdultUnlocked = false;
      });
      return;
    }

    setState(() {
      isAdultUnlocked = true;
    });

    if (openRandomShort) {
      _playRandomShort();
      return;
    }

    if (pendingCategoryKey != null) {
      if (openViewAll) {
        _openCategoryTabByName(pendingCategoryKey);
      } else if (pendingItem != null) {
        await _openItemDetail(pendingCategoryKey, pendingItem);
      }
    }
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

  String _favKey(dynamic item) {
    if (item is SeriesGroup) {
      final name = item.groupName.trim();
      return name.isEmpty ? item.hashCode.toString() : 'group:$name';
    }
    if (item is Station) {
      final name = item.name.trim();
      return name.isEmpty ? item.hashCode.toString() : 'station:$name';
    }
    return item.hashCode.toString();
  }

  Future<void> _loadAndMatchFavorites() async {
    try {
      final loadedFavs = await FavoriteManager.loadAndMatchFavorites(rawData);
      if (mounted) {
        setState(() {
          favoriteItems = loadedFavs;
          _favoriteRevision.value++;
        });
      }
    } catch (e) {
      debugPrint("Load Favorites Error: $e");
    }
  }

  bool isFavorite(dynamic item) {
    final targetKey = _favKey(item);
    return favoriteItems.any((fav) => _favKey(fav) == targetKey);
  }

  void toggleFavorite(dynamic item) {
    if (!mounted) return;

    final targetKey = _favKey(item);
    setState(() {
      final existingIndex =
          favoriteItems.indexWhere((fav) => _favKey(fav) == targetKey);
      if (existingIndex >= 0) {
        favoriteItems.removeAt(existingIndex);
      } else {
        favoriteItems.insert(0, item);
      }
      _favoriteRevision.value++;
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
        final updateUrl = updateInfo['update_url']?.toString();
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

      final newRawData =
          (result['rawData'] as Map?)?.cast<String, List<dynamic>>() ?? {};
      final newOriginalRawData =
          (result['originalRawData'] as Map?)?.cast<String, List<dynamic>>() ??
              {};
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

      rawData[categoryKey] = fetchedItems;
      final newAllItems = _buildAllItems(rawData);

      setState(() {
        allItems = newAllItems;
        isLoading = false;
      });
    } catch (e) {
      debugPrint("Fetch SubCategory Error: $e");
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  Future<void> _openItemDetail(String categoryKey, dynamic item) async {
    if (_isForceUpdateRequired) return;
    final categoryItems = rawData[categoryKey] ?? const [];
    final isAdult = _isAdultCategoryKey(categoryKey);

    if (item is SeriesGroup && item.stations.length > 1) {
      await Navigator.push(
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
      await Navigator.push(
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

    if (isAdult && mounted && _bottomNavIndex == 0) {
      setState(() {
        isAdultUnlocked = false;
      });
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
        _lastTappedTabIndex = idx;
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
      _lastTappedTabIndex = tabIndex;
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

  List<dynamic> _getVerticalSeriesPool({bool includeAdult = true}) {
    final pool = <dynamic>[];
    pool.addAll(rawData['ซีรีส์จอตั้ง'] ?? const []);
    if (includeAdult) {
      pool.addAll(rawData['ซีรีย์จอตั้ง 20+'] ?? const []);
    }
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

    final adultItems = (rawData['ซีรีย์จอตั้ง 20+'] ?? const [])
        .where(_hasPlayableStation)
        .toList();
    final safePool = _getVerticalSeriesPool(includeAdult: false);

    if (safePool.isEmpty && adultItems.isNotEmpty && !isAdultUnlocked) {
      _handleAdultLockTriggered(openRandomShort: true);
      return;
    }

    final pool = _getVerticalSeriesPool(includeAdult: isAdultUnlocked);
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
        isAdultUnlocked = false;
        _bottomNavIndex = 2;
        _showCategoryChooser = true;
        _isTvFullscreen = false;
      });
      return;
    }

    setState(() {
      isAdultUnlocked = false;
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
        onItemTap: (categoryKey, item) async {
          if (_isAdultCategoryKey(categoryKey) && !isAdultUnlocked) {
            await _handleAdultLockTriggered(
              pendingCategoryKey: categoryKey,
              pendingItem: item,
            );
            return;
          }
          await _openItemDetail(categoryKey, item);
        },
        onViewAllCategory: (categoryKey) {
          if (_isAdultCategoryKey(categoryKey) && !isAdultUnlocked) {
            _handleAdultLockTriggered(
              pendingCategoryKey: categoryKey,
              openViewAll: true,
            );
            return;
          }
          _openCategoryTabByName(categoryKey);
        },
        onAdultLockTriggered: () => _handleAdultLockTriggered(),
      );
    }

    final keys = ApiService.categoryUrls.keys.toList();
    return TabBarView(
      controller: _tabController,
      children: List.generate(keys.length, (index) {
        final k = keys[index];
        final items = rawData[k] ?? [];

        return KeyedSubtree(
          key: ValueKey('tab_$k'),
          child: MovieTabView(
            categoryKey: k,
            items: items,
            allCategoryItemsMap: rawData,
            theme: currentTheme,
            selectedSubCategories: selectedSubCategories,
            isAdultUnlocked: isAdultUnlocked,
            scrollController: _scrollControllerForTab(index),
            onSubCategorySelected: (catKey, label) {
              setState(() {
                selectedSubCategories[catKey] = label;
              });
              fetchSubCategoryData(catKey, label);
            },
            onRefresh: fetchData,
            isFavorite: isFavorite,
            onFavoriteToggle: toggleFavorite,
            onAdultLockTriggered: () => _handleAdultLockTriggered(),
          ),
        );
      }),
    );
  }

  // ============================================================
  // BUILD UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final isStreamingTab = _bottomNavIndex == 1;
    final showCategoryTabs = _bottomNavIndex == 2 && !_showCategoryChooser;
    final scrollListenables = Listenable.merge([
      _tabController,
      ..._tabScrollControllers.values,
    ]);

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
                    ValueListenableBuilder<int>(
                      valueListenable: _favoriteRevision,
                      builder: (context, rev, _) {
                        return MovieAppBarActions(
                          key: ValueKey('fav_rev_$rev'),
                          allItems: allItems,
                          favoriteItems: favoriteItems,
                          isUserVip: isUserVip,
                          theme: currentTheme,
                          onFavoriteToggle: toggleFavorite,
                        );
                      },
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
                          onTap: (index) {
                            final keys = ApiService.categoryUrls.keys.toList();
                            if (index < 0 || index >= keys.length) return;
                            final key = keys[index];

                            if (_isAdultCategoryKey(key) && !isAdultUnlocked) {
                              final prevIndex = _tabController.previousIndex;
                              if (prevIndex >= 0 &&
                                  prevIndex != index &&
                                  !_isAdultCategoryKey(keys[prevIndex])) {
                                _tabController.index = prevIndex;
                              }
                              _handleAdultLockTriggered(
                                pendingCategoryKey: key,
                                openViewAll: true,
                              );
                              return;
                            }

                            if (index == _lastTappedTabIndex &&
                                index == _tabController.index) {
                              _scrollTabToTop(index);
                            }
                            _lastTappedTabIndex = index;
                          },
                          tabs: ApiService.categoryUrls.keys
                              .map((k) => Tab(text: k))
                              .toList(),
                        )
                      : null,
                ),

          // ==================================================
          // FLOATING ACTION BUTTON (SCROLL TO TOP + PROFILE)
          // ==================================================
          floatingActionButton: isStreamingTab
              ? null
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListenableBuilder(
                      listenable: scrollListenables,
                      builder: (context, _) {
                        final visible = _canScrollCurrentCategoryTabToTop();
                        return AnimatedOpacity(
                          opacity: visible ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 200),
                          child: IgnorePointer(
                            ignoring: !visible,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: SizedBox(
                                width: 42,
                                height: 42,
                                child: FloatingActionButton.small(
                                  heroTag: 'scroll_to_top_fab',
                                  backgroundColor: currentTheme.cardColor,
                                  foregroundColor: currentTheme.textColor,
                                  elevation: 3,
                                  tooltip: 'กลับไปบนสุด',
                                  onPressed: () =>
                                      _scrollTabToTop(_tabController.index),
                                  child: const Icon(
                                    Icons.keyboard_arrow_up_rounded,
                                    size: 24,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    SizedBox(
                      width: 60,
                      height: 64,
                      child: FloatingActionButton(
                        heroTag: 'profile_fab',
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
                  ],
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
