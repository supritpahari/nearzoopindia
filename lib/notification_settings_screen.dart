import 'src/analytics.dart';

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'data_service.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kYellow = Color(0xFFF5B921);
const Color _kGreen = Color(0xFF1E9E5A);
const Color _kSwitchOff = Color(0xFFFFE3B3);
const Color _kTagBeige = Color(0xFFFFEFD2);
const Color _kDivider = Color(0xFFE7DCC2);

/// Notification settings (designs: settings + OS-blocked variant).
///
/// The master "All notifications" switch gates every category
/// (their own values are kept while it's off). Preferences persist
/// to `users/{uid}.profile.notificationPrefs` via
/// [NearZoopDataService]. When the OS-level notification permission
/// is off, the Android-settings banner appears with an **Allow**
/// action that requests permission / deep-links to app settings.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({
    super.key,
    this.initialPrefs,
    this.dataService,
    this.osNotificationsEnabled,
  });

  /// Pre-loaded prefs (tests). When null, prefs stream from
  /// [dataService] (or design defaults when unavailable).
  final NotificationPrefs? initialPrefs;

  final NearZoopDataService? dataService;

  /// Overrides the OS permission probe (tests render the blocked
  /// banner with `false`). Null probes `permission_handler`.
  final bool? osNotificationsEnabled;

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen>
    with WidgetsBindingObserver {
  NotificationPrefs _prefs = const NotificationPrefs();
  StreamSubscription<NotificationPrefs>? _sub;
  bool? _osEnabled;

  @override
  void initState() {
    super.initState();
    trackScreen('notification_settings');
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialPrefs != null) {
      _prefs = widget.initialPrefs!;
    } else {
      NearZoopDataService? service = widget.dataService;
      if (service == null) {
        try {
          service = NearZoopDataService();
        } catch (_) {
          service = null;
        }
      }
      if (service != null) {
        _sub = service.watchNotificationPrefs().listen((
          NotificationPrefs prefs,
        ) {
          if (!mounted) return;
          setState(() => _prefs = prefs);
        }, onError: (Object _) {});
      }
    }
    _osEnabled = widget.osNotificationsEnabled;
    if (_osEnabled == null) unawaited(_refreshOsPermission());
  }

  Future<void> _refreshOsPermission() async {
    bool enabled = true;
    if (!kIsWeb) {
      try {
        enabled = await Permission.notification.isGranted;
      } catch (_) {
        enabled = true;
      }
    }
    if (!mounted) return;
    setState(() => _osEnabled = enabled);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshOsPermission());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  Future<void> _update(NotificationPrefs next) async {
    setState(() => _prefs = next);
    final NearZoopDataService? service = widget.dataService;
    if (service == null) return;
    try {
      await service.saveNotificationPrefs(next);
    } catch (_) {
      if (!mounted) return;
      _snack('Couldn’t save — changes are kept on this device for now.');
    }
  }

  Future<void> _allowOsNotifications() async {
    if (kIsWeb) return;
    PermissionStatus status = await Permission.notification.status;
    if (!status.isGranted) {
      status = await Permission.notification.request();
    }
    if (!mounted) return;
    if (status.isGranted) {
      setState(() => _osEnabled = true);
      return;
    }
    // Denied permanently (or request turned down): the system dialog
    // won't show again — send the user to the OS settings toggle.
    if (status.isPermanentlyDenied) {
      await openAppSettings();
      await _refreshOsPermission();
    } else {
      setState(() => _osEnabled = false);
    }
  }

  String _fmtMinutes(int mins) {
    final int h24 = (mins ~/ 60) % 24;
    final int m = mins % 60;
    final int h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final String ampm = h24 >= 12 ? 'PM' : 'AM';
    return '$h12:${m.toString().padLeft(2, '0')} $ampm';
  }

  String get _osName {
    if (kIsWeb) return 'browser';
    return Platform.isAndroid ? 'Android' : 'iOS';
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: _kCream,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          18 * u,
          insets.top + 12 * u,
          18 * u,
          insets.bottom + 28 * u,
        ),
        children: <Widget>[
          Row(
            children: <Widget>[
              SignInBackButton(
                onTap: () => Navigator.of(context).pop(),
                diameter: 48 * u,
                iconSize: 18 * u,
              ),
              SizedBox(width: 14 * u),
              Text(
                'Notifications',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 24 * u,
                  letterSpacing: -0.5 * u,
                  color: _kInk,
                ),
              ),
            ],
          ),
          SizedBox(height: 18 * u),
          if (_osEnabled == false) ...<Widget>[
            _osBanner(u),
            SizedBox(height: 14 * u),
          ],
          _masterCard(u),
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'WHAT TO SEND'),
          SizedBox(height: 10 * u),
          _categoriesCard(u),
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'QUIET HOURS'),
          SizedBox(height: 10 * u),
          _quietRow(u),
        ],
      ),
    );
  }

  Widget _osBanner(double u) {
    return Container(
      padding: EdgeInsets.all(14 * u),
      decoration: BoxDecoration(
        color: _kTagBeige,
        borderRadius: BorderRadius.circular(16 * u),
        border: Border.all(color: _kInk, width: 1.6 * u),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.notifications_off_outlined, size: 22 * u, color: _kInk),
          SizedBox(width: 12 * u),
          Expanded(
            child: Text(
              'Notifications are turned off for NearZoop in '
              '$_osName settings.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w500,
                fontSize: 15 * u,
                height: 1.35,
                color: _kInk,
              ),
            ),
          ),
          SizedBox(width: 10 * u),
          TapFeedback.link(
            animate: false,
            onTap: _allowOsNotifications,
            child: Text(
              'Allow',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w800,
                fontSize: 15 * u,
                color: _kInk,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _masterCard(double u) {
    return Container(
      padding: EdgeInsets.all(18 * u),
      decoration: BoxDecoration(
        color: _kYellow,
        borderRadius: BorderRadius.circular(20 * u),
        border: Border.all(color: _kInk, width: 2.2 * u),
        boxShadow: <BoxShadow>[
          BoxShadow(color: _kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
        ],
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'All notifications',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w900,
                    fontSize: 21 * u,
                    letterSpacing: -0.3 * u,
                    color: _kInk,
                  ),
                ),
                SizedBox(height: 3 * u),
                Text(
                  'Turn everything off with one switch',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w400,
                    fontSize: 14 * u,
                    color: _kInk.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 12 * u),
          _NzSwitch(
            u: u,
            value: _prefs.all,
            semanticLabel: 'All notifications',
            switchKey: const ValueKey<String>('nz-switch-all'),
            onChanged: (bool v) => _update(_prefs.copyWith(all: v)),
          ),
        ],
      ),
    );
  }

  Widget _categoriesCard(double u) {
    final bool master = _prefs.all;
    final List<({String title, String sub, bool value, ValueChanged<bool> set})>
    rows = <({String title, String sub, bool value, ValueChanged<bool> set})>[
      (
        title: 'New offers nearby',
        sub: 'Max 1 per day, only within your radius',
        value: _prefs.nearby,
        set: (bool v) => _update(_prefs.copyWith(nearby: v)),
      ),
      (
        title: 'Saved offer ending soon',
        sub: '3 hours before it ends',
        value: _prefs.savedEnding,
        set: (bool v) => _update(_prefs.copyWith(savedEnding: v)),
      ),
      (
        title: 'Followed shop updates',
        sub: 'When a shop you follow posts an offer',
        value: _prefs.followedShops,
        set: (bool v) => _update(_prefs.copyWith(followedShops: v)),
      ),
      (
        title: 'Coupon reminders',
        sub: 'Before a claimed coupon expires',
        value: _prefs.couponReminders,
        set: (bool v) => _update(_prefs.copyWith(couponReminders: v)),
      ),
      (
        title: 'Report & support updates',
        sub: 'Status of your reports',
        value: _prefs.reportUpdates,
        set: (bool v) => _update(_prefs.copyWith(reportUpdates: v)),
      ),
    ];
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(20 * u),
        border: Border.all(color: _kInk, width: 2.2 * u),
        boxShadow: <BoxShadow>[
          BoxShadow(color: _kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
        ],
      ),
      child: Column(
        children: <Widget>[
          for (int i = 0; i < rows.length; i++) ...<Widget>[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: _kDivider,
                indent: 18 * u,
              ),
            Padding(
              padding: EdgeInsets.all(16 * u),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          rows[i].title,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            fontSize: 16.5 * u,
                            color: master ? _kInk : _kMuted,
                          ),
                        ),
                        SizedBox(height: 2 * u),
                        Text(
                          rows[i].sub,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w400,
                            fontSize: 13.5 * u,
                            color: _kMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 12 * u),
                  _NzSwitch(
                    u: u,
                    value: master && rows[i].value,
                    semanticLabel: rows[i].title,
                    switchKey: ValueKey<String>('nz-switch-${rows[i].title}'),
                    onChanged: master ? rows[i].set : null,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _quietRow(double u) {
    final String title = _prefs.quietEnabled
        ? '${_fmtMinutes(_prefs.quietStartMin)} – ${_fmtMinutes(_prefs.quietEndMin)}'
        : 'Off';
    final String sub = _prefs.quietEnabled
        ? 'No notifications during this time'
        : 'Notifications can arrive at any time';
    return TapFeedback.sticker(
      onTap: _editQuietHours,
      child: Container(
        padding: EdgeInsets.all(16 * u),
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(20 * u),
          border: Border.all(color: _kInk, width: 2.2 * u),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: _kInk,
              offset: Offset(3 * u, 3 * u),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 48 * u,
              height: 48 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _kTagBeige,
                borderRadius: BorderRadius.circular(14 * u),
              ),
              child: Icon(Icons.schedule, size: 22 * u, color: _kInk),
            ),
            SizedBox(width: 14 * u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 17 * u,
                      color: _kInk,
                    ),
                  ),
                  SizedBox(height: 2 * u),
                  Text(
                    sub,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w400,
                      fontSize: 13.5 * u,
                      color: _kMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20 * u, color: _kMuted),
          ],
        ),
      ),
    );
  }

  Future<void> _editQuietHours() async {
    final double u = MediaQuery.sizeOf(context).width / 396;
    NotificationPrefs draft = _prefs;
    final NotificationPrefs? saved =
        await showModalBottomSheet<NotificationPrefs>(
          context: context,
          backgroundColor: _kCream,
          showDragHandle: true,
          isScrollControlled: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24 * u)),
          ),
          builder: (BuildContext sheetContext) {
            return StatefulBuilder(
              builder: (BuildContext context, StateSetter setSheet) {
                Future<void> pick(bool isStart) async {
                  final int current = isStart
                      ? draft.quietStartMin
                      : draft.quietEndMin;
                  final TimeOfDay? picked = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                      hour: current ~/ 60,
                      minute: current % 60,
                    ),
                  );
                  if (picked == null) return;
                  setSheet(() {
                    draft = isStart
                        ? draft.copyWith(
                            quietStartMin: picked.hour * 60 + picked.minute,
                          )
                        : draft.copyWith(
                            quietEndMin: picked.hour * 60 + picked.minute,
                          );
                  });
                }

                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    20 * u,
                    6 * u,
                    20 * u,
                    MediaQuery.paddingOf(context).bottom + 18 * u,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'Quiet hours',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w900,
                          fontSize: 22 * u,
                          color: _kInk,
                        ),
                      ),
                      SizedBox(height: 6 * u),
                      Text(
                        'No notifications arrive during this window.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w400,
                          fontSize: 14 * u,
                          color: _kMuted,
                        ),
                      ),
                      SizedBox(height: 16 * u),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Quiet hours on',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w700,
                                fontSize: 16 * u,
                                color: _kInk,
                              ),
                            ),
                          ),
                          _NzSwitch(
                            u: u,
                            value: draft.quietEnabled,
                            semanticLabel: 'Quiet hours on',
                            switchKey: const ValueKey<String>(
                              'nz-switch-quiet',
                            ),
                            onChanged: (bool v) => setSheet(
                              () => draft = draft.copyWith(quietEnabled: v),
                            ),
                          ),
                        ],
                      ),
                      if (draft.quietEnabled) ...<Widget>[
                        SizedBox(height: 14 * u),
                        _timeTile(
                          u,
                          label: 'Starts',
                          value: _fmtMinutes(draft.quietStartMin),
                          onTap: () => pick(true),
                        ),
                        SizedBox(height: 10 * u),
                        _timeTile(
                          u,
                          label: 'Ends',
                          value: _fmtMinutes(draft.quietEndMin),
                          onTap: () => pick(false),
                        ),
                        SizedBox(height: 8 * u),
                        Text(
                          'A window past midnight (like 10 PM – 8 AM) is fine.',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13 * u,
                            color: _kMuted,
                          ),
                        ),
                      ],
                      SizedBox(height: 18 * u),
                      SignInCta(
                        label: 'Save quiet hours',
                        icon: Icons.check,
                        width: double.infinity,
                        height: 54 * u,
                        fontSize: 16 * u,
                        onTap: () => Navigator.of(sheetContext).pop(draft),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
    if (saved != null) await _update(saved);
  }

  Widget _timeTile(
    double u, {
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return TapFeedback.sticker(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(14 * u),
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(16 * u),
          border: Border.all(color: _kInk, width: 1.8 * u),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: 15 * u,
                  color: _kInk,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w800,
                fontSize: 16 * u,
                color: _kInk,
              ),
            ),
            SizedBox(width: 8 * u),
            Icon(Icons.schedule, size: 18 * u, color: _kMuted),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(double u, String text) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'IBMPlexMono',
        fontWeight: FontWeight.w500,
        fontSize: 12 * u,
        letterSpacing: 1.6 * u,
        color: _kMuted,
      ),
    );
  }
}

/// NearZoop switch: green when on, beige when off, ink border,
/// white knob with ink border (per the design). Null [onChanged]
/// disables interaction.
class _NzSwitch extends StatelessWidget {
  const _NzSwitch({
    required this.u,
    required this.value,
    this.onChanged,
    this.semanticLabel,
    this.switchKey,
  });

  final double u;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;
  final Key? switchKey;

  @override
  Widget build(BuildContext context) {
    final double w = 58 * u;
    final double h = 34 * u;
    final bool enabled = onChanged != null;
    return Semantics(
      button: true,
      label: semanticLabel ?? '',
      enabled: enabled,
      child: GestureDetector(
        key: switchKey,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: value ? _kGreen : _kSwitchOff,
            borderRadius: BorderRadius.circular(999 * u),
            border: Border.all(color: _kInk, width: 2 * u),
          ),
          child: Stack(
            children: <Widget>[
              AnimatedPositioned(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                top: 2.5 * u,
                bottom: 2.5 * u,
                left: value ? w - 26 * u : 3 * u,
                child: Container(
                  width: 23 * u,
                  decoration: BoxDecoration(
                    color: _kWhite,
                    shape: BoxShape.circle,
                    border: Border.all(color: _kInk, width: 1.8 * u),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
