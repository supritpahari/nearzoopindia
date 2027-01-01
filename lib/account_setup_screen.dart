import 'dart:async';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'data_service.dart';
import 'for_you_screen.dart';
import 'src/analytics.dart';
import 'src/interests_store.dart';
import 'src/new_account_store.dart';
import 'sign_in_screen.dart';
import 'widgets/cached_app_image.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);

/// One-time post-signup wizard (three screens, all skippable except
/// the name/email step's validation):
/// 1. Name + email for bills
/// 2. Profile picture (skippable)
/// 3. Interests for better notifications
///
/// Each step saves as you go so a back/arm-kill never loses progress.
class AccountSetupScreen extends StatefulWidget {
  const AccountSetupScreen({
    super.key,
    required this.phoneNumber,
    this.dataService,
    this.onDone,
  });

  final String phoneNumber;
  final NearZoopDataService? dataService;
  final VoidCallback? onDone;

  @override
  State<AccountSetupScreen> createState() => _AccountSetupScreenState();
}

class _AccountSetupScreenState extends State<AccountSetupScreen> {
  int _step = 0; // 0 name/email, 1 photo, 2 interests
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  Set<String> _interests = <String>{};
  String? _photoUrl;
  bool _busy = false;
  String? _error;

  NearZoopDataService? _service;
  bool _serviceTried = false;

  @override
  void initState() {
    super.initState();
    trackScreen('account_setup');
    unawaited(_prefill());
  }

  Future<NearZoopDataService?> _getService() async {
    if (_serviceTried) return _service;
    _serviceTried = true;
    try {
      _service = widget.dataService ?? NearZoopDataService();
    } catch (_) {
      _service = null;
    }
    return _service;
  }

  Future<void> _prefill() async {
    final NearZoopDataService? service = await _getService();
    final CustomerProfile? profile = service == null
        ? null
        : await service.watchProfile().first;
    final Set<String> saved = await loadInterests();
    if (!mounted) return;
    setState(() {
      if (profile != null) {
        _name.text = profile.name ?? '';
        _email.text = profile.email ?? '';
        _photoUrl = profile.photoUrl;
      }
      _interests = saved;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  Future<void> _saveStep1() async {
    final String name = _name.text.trim();
    final String email = _email.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter your name.');
      return;
    }
    if (email.isNotEmpty &&
        !RegExp(r'^[\w\.\-]+@[\w\.\-]+\.\w+$').hasMatch(email)) {
      setState(() => _error = 'That email doesn’t look right.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final NearZoopDataService? service = await _getService();
    try {
      await service?.saveProfile(
        name: name,
        email: email.isEmpty ? null : email,
      );
      track('setup_name_email_saved');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Couldn’t save. Check your connection and try again.';
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _step = 1;
    });
  }

  Future<void> _pickPhoto() async {
    final Uint8List? bytes = await pickProfileImage();
    if (bytes == null || !mounted) return;
    setState(() => _busy = true);
    final NearZoopDataService? service = await _getService();
    try {
      if (service == null) throw StateError('unavailable');
      final String url = await service.uploadProfilePicture(
        bytes,
        contentType: 'image/jpeg',
      );
      if (!mounted) return;
      setState(() {
        _photoUrl = url;
        _busy = false;
      });
      track('setup_photo_uploaded');
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('Couldn’t upload that picture. Try another.');
    }
  }

  Future<void> _finish() async {
    await saveInterests(_interests);
    await savePersonalisedPicks(true);
    await markNewAccountSetupSeen();
    track('setup_completed', <String, Object?>{
      'interests': _interests.length,
      'has_photo': _photoUrl != null ? 1 : 0,
    });
    if (!mounted) return;
    widget.onDone?.call();
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: _kCream,
      body: Column(
        children: <Widget>[
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                18 * u,
                insets.top + 12 * u,
                18 * u,
                20 * u,
              ),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    SignInBackButton(
                      onTap: () {
                        if (_step > 0) {
                          setState(() {
                            _step -= 1;
                            _error = null;
                          });
                        } else if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                      diameter: 48 * u,
                      iconSize: 18 * u,
                    ),
                    SizedBox(width: 14 * u),
                    Expanded(
                      child: Text(
                        'Welcome to NearZoop',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w900,
                          fontSize: 22 * u,
                          letterSpacing: -0.4 * u,
                          color: _kInk,
                        ),
                      ),
                    ),
                    Text(
                      'STEP ${_step + 1} OF 3',
                      style: TextStyle(
                        fontFamily: 'IBMPlexMono',
                        fontWeight: FontWeight.w500,
                        fontSize: 11 * u,
                        letterSpacing: 1.2 * u,
                        color: _kMuted,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 10 * u),
                Row(
                  children: <Widget>[
                    for (int i = 0; i < 3; i++) ...<Widget>[
                      Expanded(
                        child: Container(
                          height: 5 * u,
                          decoration: BoxDecoration(
                            color: i <= _step
                                ? _kOrange
                                : const Color(0xFFE8DCC2),
                            borderRadius: BorderRadius.circular(999 * u),
                          ),
                        ),
                      ),
                      if (i < 2) SizedBox(width: 6 * u),
                    ],
                  ],
                ),
                SizedBox(height: 26 * u),
                if (_step == 0) _stepName(u),
                if (_step == 1) _stepPhoto(u),
                if (_step == 2) _stepInterests(u),
              ],
            ),
          ),
          _bottomCta(u, insets),
        ],
      ),
    );
  }

  Widget _stepName(double u) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'What should we\ncall you?',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 32 * u,
            height: 1.12,
            letterSpacing: -0.6 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 10 * u),
        Text(
          'Your name and email (for bills) stay on your account.',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w400,
            fontSize: 15 * u,
            height: 1.4,
            color: _kMuted,
          ),
        ),
        SizedBox(height: 24 * u),
        _label(u, 'YOUR NAME'),
        SizedBox(height: 8 * u),
        _field(u, _name, 'e.g. Ananya Sharma', keyboard: TextInputType.name),
        SizedBox(height: 18 * u),
        _label(u, 'EMAIL FOR BILLS (OPTIONAL)'),
        SizedBox(height: 8 * u),
        _field(
          u,
          _email,
          'you@example.com',
          keyboard: TextInputType.emailAddress,
        ),
        if (_error != null) ...<Widget>[
          SizedBox(height: 10 * u),
          Text(
            _error!,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w600,
              fontSize: 13.5 * u,
              color: _kOrange,
            ),
          ),
        ],
      ],
    );
  }

  Widget _stepPhoto(double u) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Add a profile\nphoto.',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 32 * u,
            height: 1.12,
            letterSpacing: -0.6 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 10 * u),
        Text(
          'Your photo appears beside your name on your profile. '
          'You can skip this and add one later.',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w400,
            fontSize: 15 * u,
            height: 1.4,
            color: _kMuted,
          ),
        ),
        SizedBox(height: 28 * u),
        Center(
          child: Stack(
            children: <Widget>[
              Container(
                width: 132 * u,
                height: 132 * u,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _kOrange,
                  shape: BoxShape.circle,
                  border: Border.all(color: _kInk, width: 2.4 * u),
                ),
                child: ClipOval(
                  child: (_photoUrl ?? '').isNotEmpty
                      ? CachedAppImage(
                          url: _photoUrl!,
                          width: 132 * u,
                          height: 132 * u,
                          fit: BoxFit.cover,
                          errorWidget: _initialTile(u),
                        )
                      : _initialTile(u),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: TapFeedback.pill(
                  onTap: _busy ? null : _pickPhoto,
                  child: Container(
                    width: 40 * u,
                    height: 40 * u,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _kWhite,
                      shape: BoxShape.circle,
                      border: Border.all(color: _kInk, width: 2 * u),
                    ),
                    child: _busy
                        ? SizedBox(
                            width: 18 * u,
                            height: 18 * u,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _kInk,
                            ),
                          )
                        : Icon(
                            Icons.camera_alt_outlined,
                            size: 20 * u,
                            color: _kInk,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 20 * u),
        Center(
          child: TapFeedback.link(
            onTap: _busy ? null : _pickPhoto,
            child: Text(
              _photoUrl == null ? 'Choose a picture' : 'Change picture',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w800,
                fontSize: 15 * u,
                color: _kInk,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _initialTile(double u) {
    final String initial = _name.text.trim().isNotEmpty
        ? _name.text.trim()[0].toUpperCase()
        : 'N';
    return Center(
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w900,
          fontSize: 48 * u,
          color: _kInk,
        ),
      ),
    );
  }

  Widget _stepInterests(double u) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'What are you\ninto?',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 32 * u,
            height: 1.12,
            letterSpacing: -0.6 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 10 * u),
        Text(
          'Pick the categories you like — we’ll use them for '
          'personalised picks and better notifications.',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w400,
            fontSize: 15 * u,
            height: 1.4,
            color: _kMuted,
          ),
        ),
        SizedBox(height: 22 * u),
        Wrap(
          spacing: 9 * u,
          runSpacing: 10 * u,
          children: <Widget>[
            for (final String c in kInterestCategories)
              _chip(u, c, _interests.contains(c)),
          ],
        ),
      ],
    );
  }

  Widget _chip(double u, String category, bool selected) {
    return TapFeedback.sticker(
      onTap: () => setState(() {
        if (selected) {
          _interests.remove(category);
        } else {
          _interests.add(category);
        }
      }),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16 * u, vertical: 11 * u),
        decoration: BoxDecoration(
          color: selected ? _kInk : _kWhite,
          borderRadius: BorderRadius.circular(999 * u),
          border: Border.all(color: _kInk, width: 1.8 * u),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              selected ? Icons.check : Icons.add,
              size: 16 * u,
              color: selected ? _kWhite : _kInk,
            ),
            SizedBox(width: 6 * u),
            Text(
              category,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 15 * u,
                color: selected ? _kWhite : _kInk,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomCta(double u, EdgeInsets insets) {
    final String label = switch (_step) {
      0 => 'Continue',
      1 => _photoUrl == null ? 'Skip for now' : 'Continue',
      _ => 'Finish setup',
    };
    final VoidCallback action = switch (_step) {
      0 => _saveStep1,
      1 => () {
        setState(() => _step = 2);
      },
      _ => _finish,
    };
    return Container(
      decoration: const BoxDecoration(
        color: _kCream,
        border: Border(top: BorderSide(color: _kInk, width: 1.6)),
      ),
      padding: EdgeInsets.fromLTRB(
        18 * u,
        12 * u,
        18 * u,
        insets.bottom + 12 * u,
      ),
      child: SignInCta(
        label: label,
        icon: _step == 2 ? Icons.check : Icons.arrow_forward,
        width: double.infinity,
        height: 56 * u,
        fontSize: 17 * u,
        busy: _busy,
        onTap: _busy ? null : action,
      ),
    );
  }

  Widget _label(double u, String text) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'IBMPlexMono',
        fontWeight: FontWeight.w500,
        fontSize: 11.5 * u,
        letterSpacing: 1.5 * u,
        color: _kMuted,
      ),
    );
  }

  Widget _field(
    double u,
    TextEditingController controller,
    String hint, {
    TextInputType keyboard = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      style: TextStyle(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w600,
        fontSize: 16 * u,
        color: _kInk,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w400,
          fontSize: 15 * u,
          color: const Color(0xFFB4A88F),
        ),
        filled: true,
        fillColor: _kWhite,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16 * u),
          borderSide: BorderSide(color: _kInk, width: 1.8 * u),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16 * u),
          borderSide: BorderSide(color: _kInk, width: 1.8 * u),
        ),
        contentPadding: EdgeInsets.all(14 * u),
      ),
    );
  }
}

/// Picks an image from the device gallery and returns its JPEG bytes.
Future<Uint8List?> pickProfileImage() async {
  try {
    final XFile? file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
      maxHeight: 1024,
    );
    if (file == null) return null;
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}
