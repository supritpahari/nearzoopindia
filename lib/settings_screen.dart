import 'src/analytics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'data_service.dart';
import 'delete_account_screen.dart';
import 'help_support_screen.dart';
import 'notification_settings_screen.dart';
import 'phone_auth_service.dart';
import 'privacy_terms_screen.dart';
import 'sign_in_screen.dart';
import 'widgets/radius_slider.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kTagBeige = Color(0xFFFFEFD2);
const Color _kDivider = Color(0xFFE7DCC2);

/// Settings hub (design "Settings"): location defaults, app
/// preferences, and about links. Radius edits persist through
/// [onRadiusChanged]; personalised picks persist via
/// [NearZoopDataService] profile prefs are not used here — the
/// toggle is device-local (see interests store in For you).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.locality = '',
    this.radiusKm = 2,
    this.onRadiusChanged,
    this.onOpenLocation,
    this.dataService,
    this.phoneAuthService,
    this.signedInPhone,
    this.initialPersonalised,
    this.locationStatusOverride,
  });

  final String locality;
  final double radiusKm;
  final ValueChanged<double>? onRadiusChanged;
  final VoidCallback? onOpenLocation;
  final NearZoopDataService? dataService;
  final PhoneAuthService? phoneAuthService;
  final String? signedInPhone;
  final bool? initialPersonalised;

  /// Overrides the live OS location-permission label (tests).
  final String? locationStatusOverride;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  double _radiusKm = 2;
  bool _personalised = true;
  String? _locationStatus;

  @override
  void initState() {
    super.initState();
    trackScreen('settings');
    _radiusKm = widget.radiusKm;
    _personalised = widget.initialPersonalised ?? true;
    _locationStatus = widget.locationStatusOverride;
    if (_locationStatus == null) unawaited(_loadLocationStatus());
  }

  Future<void> _loadLocationStatus() async {
    String label = 'Allowed while using the app';
    try {
      final PermissionStatus status = await Permission.locationWhenInUse.status;
      label = status.isGranted || status.isLimited
          ? 'Allowed while using the app'
          : status.isPermanentlyDenied
          ? 'Blocked in settings'
          : 'Not allowed';
    } catch (_) {}
    if (!mounted) return;
    setState(() => _locationStatus = label);
  }

  String get _radiusLabel {
    final String v = _radiusKm % 1 == 0
        ? _radiusKm.toStringAsFixed(0)
        : _radiusKm.toStringAsFixed(1);
    return '$v km';
  }

  Future<void> _editRadius() async {
    final double u = MediaQuery.sizeOf(context).width / 396;
    double draft = _radiusKm;
    final double? saved = await showModalBottomSheet<double>(
      context: context,
      backgroundColor: _kCream,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24 * u)),
      ),
      builder: (BuildContext sheetContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setSheet) => Padding(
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
                'Default radius',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 22 * u,
                  color: _kInk,
                ),
              ),
              SizedBox(height: 6 * u),
              Text(
                'Offers farther than this stay off your map, list and notifications.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w400,
                  fontSize: 14 * u,
                  color: _kMuted,
                ),
              ),
              SizedBox(height: 18 * u),
              Center(
                child: Text(
                  draft < 1
                      ? '${(draft * 1000).round()} m'
                      : '${draft.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')} km',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w900,
                    fontSize: 26 * u,
                    color: _kInk,
                  ),
                ),
              ),
              SizedBox(height: 10 * u),
              SizedBox(
                height: 44 * u,
                child: RadiusSlider(
                  progress: ((draft - 0.5) / 9.5).clamp(0.0, 1.0),
                  onChanged: (double p) =>
                      setSheet(() => draft = ((0.5 + p * 9.5) * 2).round() / 2),
                ),
              ),
              SizedBox(height: 6 * u),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    '500 m',
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontSize: 12 * u,
                      color: _kMuted,
                    ),
                  ),
                  Text(
                    '10 km',
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontSize: 12 * u,
                      color: _kMuted,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 18 * u),
              SignInCta(
                label: 'Save radius',
                icon: Icons.check,
                width: double.infinity,
                height: 54 * u,
                fontSize: 16 * u,
                onTap: () => Navigator.of(sheetContext).pop(draft),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == null) return;
    setState(() => _radiusKm = saved);
    widget.onRadiusChanged?.call(saved);
  }

  Future<void> _showLanguage() async {
    final double u = MediaQuery.sizeOf(context).width / 396;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _kCream,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24 * u)),
      ),
      builder: (BuildContext sheetContext) => Padding(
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
              'Language',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w900,
                fontSize: 22 * u,
                color: _kInk,
              ),
            ),
            SizedBox(height: 14 * u),
            _langRow(u, 'English', selected: true),
            SizedBox(height: 10 * u),
            _langRow(u, 'বাংলা', selected: false, comingSoon: true),
          ],
        ),
      ),
    );
  }

  Widget _langRow(
    double u,
    String label, {
    required bool selected,
    bool comingSoon = false,
  }) {
    return Container(
      padding: EdgeInsets.all(16 * u),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(16 * u),
        border: Border.all(color: _kInk, width: 1.8 * u),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              comingSoon ? '$label · coming soon' : label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 16 * u,
                color: comingSoon ? _kMuted : _kInk,
              ),
            ),
          ),
          if (selected) Icon(Icons.check, size: 20 * u, color: _kOrange),
        ],
      ),
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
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
                'Settings',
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
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'LOCATION'),
          SizedBox(height: 10 * u),
          _card(u, <Widget>[
            _row(
              u,
              icon: Icons.location_on_outlined,
              title: 'Default location',
              sub: widget.locality.isNotEmpty
                  ? widget.locality
                  : 'Use device location when available',
              onTap: widget.onOpenLocation ?? () => Navigator.of(context).pop(),
            ),
            _row(
              u,
              icon: Icons.my_location,
              title: 'Default radius',
              sub: _radiusLabel,
              onTap: _editRadius,
            ),
            _row(
              u,
              icon: Icons.verified_user_outlined,
              title: 'Location permission',
              sub: _locationStatus ?? 'Checking…',
              onTap: () async {
                await openAppSettings();
                await _loadLocationStatus();
              },
            ),
          ]),
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'APP'),
          SizedBox(height: 10 * u),
          _card(u, <Widget>[
            _row(
              u,
              icon: Icons.notifications_none,
              title: 'Notifications',
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => NotificationSettingsScreen(
                    dataService: widget.dataService,
                  ),
                ),
              ),
            ),
            _row(
              u,
              icon: Icons.language,
              title: 'Language',
              sub: 'English · বাংলা coming soon',
              onTap: _showLanguage,
            ),
            _row(
              u,
              icon: Icons.auto_awesome_outlined,
              title: 'Personalised picks',
              sub: 'Based on your interests',
              toggle: _personalised,
              onToggle: (bool v) => setState(() => _personalised = v),
            ),
          ]),
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'ABOUT'),
          SizedBox(height: 10 * u),
          _card(u, <Widget>[
            _row(
              u,
              icon: Icons.description_outlined,
              title: 'Privacy policy',
              onTap: () => _openLegal(0),
            ),
            _row(
              u,
              icon: Icons.description_outlined,
              title: 'Terms of service',
              onTap: () => _openLegal(1),
            ),
            _row(
              u,
              icon: Icons.help_outline,
              title: 'Help & support',
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      HelpSupportScreen(dataService: widget.dataService),
                ),
              ),
            ),
          ]),
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'ACCOUNT'),
          SizedBox(height: 10 * u),
          _card(u, <Widget>[
            _row(
              u,
              icon: Icons.delete_outline,
              title: 'Delete account',
              sub: 'Remove your profile, saves and coupons',
              onTap: _openDelete,
            ),
          ]),
        ],
      ),
    );
  }

  void _openLegal(int tab) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PrivacyTermsScreen(initialTab: tab),
      ),
    );
  }

  void _openDelete() {
    final String phone = widget.signedInPhone ?? '';
    if (phone.isEmpty) {
      _snack('Sign in first — deletion confirms by OTP to your number.');
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DeleteAccountScreen(
          phoneNumber: phone,
          phoneAuthService: widget.phoneAuthService,
          dataService: widget.dataService,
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

  Widget _card(double u, List<Widget> children) {
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(height: 1, thickness: 1, color: _kDivider, indent: 18 * u),
        );
      }
      rows.add(children[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(20 * u),
        border: Border.all(color: _kInk, width: 2.2 * u),
        boxShadow: <BoxShadow>[
          BoxShadow(color: _kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
        ],
      ),
      child: Column(children: rows),
    );
  }

  Widget _row(
    double u, {
    required IconData icon,
    required String title,
    String? sub,
    VoidCallback? onTap,
    bool? toggle,
    ValueChanged<bool>? onToggle,
  }) {
    return TapFeedback.sticker(
      onTap: onTap ?? () {},
      child: Padding(
        padding: EdgeInsets.all(16 * u),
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
              child: Icon(icon, size: 22 * u, color: _kInk),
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
                      fontSize: 16.5 * u,
                      color: _kInk,
                    ),
                  ),
                  if (sub != null) ...<Widget>[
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
                ],
              ),
            ),
            if (toggle != null)
              _MiniSwitch(u: u, value: toggle, onChanged: onToggle ?? (_) {})
            else
              Icon(Icons.chevron_right, size: 20 * u, color: _kMuted),
          ],
        ),
      ),
    );
  }
}

/// Small green/beige switch matching the design (same treatment as
/// the notification settings switches).
class _MiniSwitch extends StatelessWidget {
  const _MiniSwitch({
    required this.u,
    required this.value,
    required this.onChanged,
  });

  final double u;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final double w = 58 * u;
    return GestureDetector(
      key: const ValueKey<String>('settings-personalised-switch'),
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: w,
        height: 34 * u,
        decoration: BoxDecoration(
          color: value ? const Color(0xFF1E9E5A) : const Color(0xFFFFE3B3),
          borderRadius: BorderRadius.circular(999 * u),
          border: Border.all(color: _kInk, width: 2 * u),
        ),
        child: Stack(
          children: <Widget>[
            AnimatedPositioned(
              duration: const Duration(milliseconds: 160),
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
    );
  }
}
