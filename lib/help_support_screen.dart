import 'src/analytics.dart';

import 'dart:async';
import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'data_service.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kMintBg = Color(0xFFDFF3E6);
const Color _kDivider = Color(0xFFE7DCC2);

const List<({String q, String a})> _kFaqs = <({String q, String a})>[
  (
    q: 'How do I redeem an offer?',
    a:
        'Open the offer and check “How to redeem”. It’s either show the '
        'screen, mention a code, claim a coupon, or the shop’s own '
        'process. The shop applies the discount.',
  ),
  (
    q: 'The shop didn’t honour an offer',
    a:
        'Show the offer screen or coupon again and ask staff to check '
        'the terms — some offers exclude certain items or days. If '
        'they still refuse, use “Report a problem” on the offer, or '
        'send a message below and we’ll review it.',
  ),
  (
    q: 'Why can’t I see an offer I saved?',
    a:
        'Ended offers move to “No longer available” at the bottom of '
        'Saved. If it vanished from Nearby, check your radius and '
        'locality — it may have ended or been withdrawn by the shop.',
  ),
  (
    q: 'Do I need location turned on?',
    a:
        'No. You can deny location and choose a locality by hand for '
        'the same experience. Turning location on only adds your exact '
        'position and distances.',
  ),
];

/// Help & support (design): FAQ accordion plus a "still stuck?"
/// message form. Sending writes a `supportRequests` doc (with app
/// diagnostics attached) and shows the received banner with its ref.
class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({
    super.key,
    this.dataService,
    this.initialTicketRef,
    this.versionLineOverride,
  });

  final NearZoopDataService? dataService;

  /// Shows the received banner initially (tests / returning state).
  final String? initialTicketRef;

  /// Overrides the attached diagnostics line (tests).
  final String? versionLineOverride;

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  int _expanded = 0;
  final TextEditingController _controller = TextEditingController();
  bool _sending = false;
  String? _ticketRef;
  String _versionLine = 'APP —';

  @override
  void initState() {
    super.initState();
    trackScreen('help_support');
    _ticketRef = widget.initialTicketRef;
    _versionLine = widget.versionLineOverride ?? _versionLine;
    if (widget.versionLineOverride == null) unawaited(_loadVersionLine());
  }

  Future<void> _loadVersionLine() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      String os = 'Unknown';
      if (!kIsWeb) {
        if (Platform.isAndroid) {
          final AndroidDeviceInfo android =
              await DeviceInfoPlugin().androidInfo;
          os = 'ANDROID ${android.version.release}';
        } else if (Platform.isIOS) {
          final IosDeviceInfo ios = await DeviceInfoPlugin().iosInfo;
          os = 'iOS ${ios.systemVersion}';
        } else {
          os = Platform.operatingSystem.toUpperCase();
        }
      }
      if (!mounted) return;
      setState(
        () => _versionLine = 'APP ${info.version} (${info.buildNumber}) · $os',
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  Future<void> _send() async {
    final String message = _controller.text.trim();
    if (message.isEmpty) {
      _snack('Tell us what happened first.');
      return;
    }
    if (_sending) return;
    setState(() => _sending = true);
    try {
      NearZoopDataService? service = widget.dataService;
      if (service == null) {
        try {
          service = NearZoopDataService();
        } catch (_) {
          service = null;
        }
      }
      if (service == null) {
        throw StateError('unavailable');
      }
      track('support_request_sent', <String, Object?>{
        'message_length': message.length,
      });
      final String ref = await service.submitSupportRequest(
        message: message,
        appVersion: _versionLine,
        platformLabel: kIsWeb ? 'web' : Platform.operatingSystem,
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _ticketRef = ref;
        _controller.clear();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      _snack('Couldn’t send that. Check your connection and try again.');
    }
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
                'Help & support',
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
          if (_ticketRef != null) ...<Widget>[
            SizedBox(height: 18 * u),
            Container(
              padding: EdgeInsets.all(14 * u),
              decoration: BoxDecoration(
                color: _kMintBg,
                borderRadius: BorderRadius.circular(16 * u),
                border: Border.all(color: _kInk, width: 1.6 * u),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.check, size: 20 * u, color: _kInk),
                  SizedBox(width: 12 * u),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15 * u,
                          height: 1.35,
                          color: _kInk,
                        ),
                        children: <InlineSpan>[
                          TextSpan(
                            text: 'Request #$_ticketRef received. ',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const TextSpan(
                            text: 'We usually reply within 1 working day, by SMS.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: 22 * u),
          Text(
            'Kemon achhen?\nHow can we help?',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 32 * u,
              height: 1.12,
              letterSpacing: -0.6 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 18 * u),
          _faqCard(u),
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'STILL STUCK?'),
          SizedBox(height: 10 * u),
          _formCard(u),
        ],
      ),
    );
  }

  Widget _faqCard(double u) {
    final List<Widget> children = <Widget>[];
    for (int i = 0; i < _kFaqs.length; i++) {
      if (i > 0) {
        children.add(const Divider(height: 1, thickness: 1, color: _kDivider));
      }
      final bool open = _expanded == i;
      children.add(
        TapFeedback.sticker(
          onTap: () => setState(() => _expanded = open ? -1 : i),
          child: Padding(
            padding: EdgeInsets.all(16 * u),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _kFaqs[i].q,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w800,
                          fontSize: 16.5 * u,
                          color: _kInk,
                        ),
                      ),
                    ),
                    Icon(
                      open
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      size: 22 * u,
                      color: _kInk,
                    ),
                  ],
                ),
                if (open) ...<Widget>[
                  SizedBox(height: 10 * u),
                  Text(
                    _kFaqs[i].a,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w400,
                      fontSize: 15 * u,
                      height: 1.45,
                      color: _kMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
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
      child: Column(children: children),
    );
  }

  Widget _formCard(double u) {
    return Container(
      padding: EdgeInsets.all(16 * u),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(20 * u),
        border: Border.all(color: _kInk, width: 2.2 * u),
        boxShadow: <BoxShadow>[
          BoxShadow(color: _kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Tell us what happened',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w800,
              fontSize: 17 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 12 * u),
          TextField(
            controller: _controller,
            minLines: 4,
            maxLines: 6,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15 * u,
              color: _kInk,
            ),
            decoration: InputDecoration(
              hintText:
                  'e.g. The code PUJO20 wasn’t accepted at Gariahat Saree Ghar',
              hintStyle: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15 * u,
                height: 1.35,
                color: _kMuted,
              ),
              filled: true,
              fillColor: _kCream,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16 * u),
                borderSide: BorderSide(color: _kInk, width: 1.8 * u),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16 * u),
                borderSide: BorderSide(color: _kInk, width: 1.8 * u),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16 * u),
                borderSide: BorderSide(color: _kInk, width: 2.2 * u),
              ),
              contentPadding: EdgeInsets.all(14 * u),
            ),
          ),
          SizedBox(height: 12 * u),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _versionLine.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'IBMPlexMono',
                    fontSize: 11.5 * u,
                    letterSpacing: 0.8 * u,
                    color: _kMuted,
                  ),
                ),
              ),
              Text(
                'attached',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w500,
                  fontSize: 13.5 * u,
                  color: _kMuted,
                ),
              ),
            ],
          ),
          SizedBox(height: 14 * u),
          SignInCta(
            label: _sending ? 'Sending…' : 'Send to support',
            icon: Icons.send_outlined,
            width: double.infinity,
            height: 56 * u,
            fontSize: 17 * u,
            busy: _sending,
            onTap: _sending ? null : _send,
          ),
        ],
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
