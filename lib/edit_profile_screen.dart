import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'data_service.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kError = Color(0xFFC62F1B);

/// Edit profile (design "15 _ Edit profile"): avatar with photo
/// upload, name, verified mobile (read-only — it comes from phone
/// sign-in), optional email, and Save changes.
///
/// Saving uploads a newly picked picture to Firebase Storage
/// (`users/{uid}/profile/avatar.jpg`) and merges name/email/photoUrl
/// into `users/{uid}.profile` — the same doc the website reads.
/// Pops `true` on success.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.phoneNumber,
    this.initialName = '',
    this.initialEmail = '',
    this.initialPhotoUrl = '',
    this.dataService,
  });

  /// Signed-in number in E.164 (`+91…`), shown read-only with a
  /// Verified pill.
  final String phoneNumber;
  final String initialName;
  final String initialEmail;
  final String initialPhotoUrl;

  /// Injectable for tests; defaults to the Firebase implementation.
  final NearZoopDataService? dataService;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initialName,
  );
  late final TextEditingController _emailController = TextEditingController(
    text: widget.initialEmail,
  );
  Uint8List? _pickedBytes;
  String _pickedContentType = 'image/jpeg';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  String get _initial {
    final String name = _nameController.text.trim();
    if (name.isNotEmpty) return name[0].toUpperCase();
    return 'N';
  }

  String get _formattedPhone {
    final String digits = widget.phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final String national = digits.length > 10
        ? digits.substring(digits.length - 10)
        : digits;
    if (national.length == 10) {
      return '+91 ${national.substring(0, 5)} ${national.substring(5)}';
    }
    return widget.phoneNumber;
  }

  Future<void> _pickPicture() async {
    try {
      final XFile? file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;
      final Uint8List bytes = await file.readAsBytes();
      final String mime = file.mimeType ?? '';
      setState(() {
        _pickedBytes = bytes;
        _pickedContentType = mime.isNotEmpty
            ? mime
            : (file.path.toLowerCase().endsWith('.png')
                  ? 'image/png'
                  : 'image/jpeg');
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the photo picker.')),
      );
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final String name = _nameController.text.trim();
    final String email = _emailController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter your name.');
      return;
    }
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'That email doesn’t look right.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final NearZoopDataService service =
          widget.dataService ?? NearZoopDataService();
      String? photoUrl;
      if (_pickedBytes != null) {
        photoUrl = await service.uploadProfilePicture(
          _pickedBytes!,
          contentType: _pickedContentType,
        );
      }
      await service.saveProfile(
        name: name,
        email: email,
        photoUrl:
            photoUrl ??
            (widget.initialPhotoUrl.isEmpty ? null : widget.initialPhotoUrl),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your changes. Try again.'),
        ),
      );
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
                18 * u,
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
                      'Edit profile',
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
                // Avatar + photo picker
                Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Container(
                        width: 104 * u,
                        height: 104 * u,
                        decoration: BoxDecoration(
                          color: _kOrange,
                          shape: BoxShape.circle,
                          border: Border.all(color: _kInk, width: 2 * u),
                        ),
                        child: ClipOval(
                          child: _pickedBytes != null
                              ? Image.memory(
                                  _pickedBytes!,
                                  width: 104 * u,
                                  height: 104 * u,
                                  fit: BoxFit.cover,
                                )
                              : (widget.initialPhotoUrl.isNotEmpty
                                    ? Image.network(
                                        widget.initialPhotoUrl,
                                        width: 104 * u,
                                        height: 104 * u,
                                        fit: BoxFit.cover,
                                        errorBuilder: (
                                          context,
                                          error,
                                          stackTrace,
                                        ) => _avatarInitial(u),
                                      )
                                    : _avatarInitial(u)),
                        ),
                      ),
                      Positioned(
                        right: -2 * u,
                        bottom: -2 * u,
                        child: TapFeedback.pill(
                          onTap: _pickPicture,
                          child: Container(
                            width: 36 * u,
                            height: 36 * u,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _kWhite,
                              shape: BoxShape.circle,
                              border: Border.all(color: _kInk, width: 1.8 * u),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: _kInk,
                                  offset: Offset(1.5 * u, 1.5 * u),
                                  blurRadius: 0,
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.photo_camera_outlined,
                              size: 18 * u,
                              color: _kInk,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 10 * u),
                Center(
                  child: TapFeedback.link(
                    onTap: _pickPicture,
                    child: Text(
                      'Change photo',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                        fontSize: 14 * u,
                        color: _kOrange,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 22 * u),
                _label(u, 'NAME'),
                SizedBox(height: 8 * u),
                _field(
                  u,
                  child: TextField(
                    controller: _nameController,
                    onChanged: (_) => setState(() {}),
                    style: _fieldStyle(u),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      hintText: 'Your name',
                      hintStyle: _hintStyle(u),
                    ),
                  ),
                ),
                SizedBox(height: 18 * u),
                _label(u, 'MOBILE'),
                SizedBox(height: 8 * u),
                _field(
                  u,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(_formattedPhone, style: _fieldStyle(u)),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12 * u,
                          vertical: 5 * u,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDFF3E6),
                          borderRadius: BorderRadius.circular(12 * u),
                        ),
                        child: Text(
                          'Verified',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            fontSize: 12 * u,
                            color: const Color(0xFF1E9E5A),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 18 * u),
                _label(u, 'EMAIL (OPTIONAL)'),
                SizedBox(height: 8 * u),
                _field(
                  u,
                  child: TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    style: _fieldStyle(u),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      hintText: 'For receipts from support',
                      hintStyle: _hintStyle(u),
                    ),
                  ),
                ),
                if (_error != null) ...<Widget>[
                  SizedBox(height: 12 * u),
                  Text(
                    _error!,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5 * u,
                      color: _kError,
                    ),
                  ),
                ],
                SizedBox(height: 16 * u),
                Text(
                  'We only ask for what’s needed to sync saved offers and verify coupons. No birthday, gender or address.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w400,
                    fontSize: 14 * u,
                    height: 1.4,
                    color: _kMuted,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              18 * u,
              8 * u,
              18 * u,
              insets.bottom + 16 * u,
            ),
            child: SignInCta(
              label: 'Save changes',
              onTap: _save,
              busy: _busy,
              width: double.infinity,
              height: 52 * u,
              fontSize: 16 * u,
            ),
          ),
        ],
      ),
    );
  }

  Widget _avatarInitial(double u) {
    return Container(
      width: 104 * u,
      height: 104 * u,
      alignment: Alignment.center,
      color: _kOrange,
      child: Text(
        _initial,
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w900,
          fontSize: 40 * u,
          color: _kWhite,
        ),
      ),
    );
  }

  TextStyle _fieldStyle(double u) => TextStyle(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w600,
    fontSize: 16 * u,
    height: 1.0,
    color: _kInk,
  );

  TextStyle _hintStyle(double u) => TextStyle(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w500,
    fontSize: 16 * u,
    height: 1.0,
    color: const Color(0xFFB4A88F),
  );

  Widget _label(double u, String text) {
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

  Widget _field(double u, {required Widget child}) {
    return Container(
      height: 56 * u,
      padding: EdgeInsets.symmetric(horizontal: 16 * u),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14 * u),
        border: Border.all(color: _kInk, width: 1.8 * u),
      ),
      child: child,
    );
  }
}
