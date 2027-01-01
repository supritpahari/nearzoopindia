import 'src/analytics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data_service.dart';
import 'home_screen.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kYellow = Color(0xFFF5B921);
const Color _kDivider = Color(0xFFE7DCC2);

/// The web's fixed report reasons (`REPORT_REASONS` in shop.ts) —
/// the rules pin reports to this shape.
const List<String> kReportReasons = <String>[
  'Offer has expired or ended early',
  'Terms are misleading',
  'Shop didn’t honour it',
  'Wrong business info (address, hours)',
  'Duplicate listing',
  'Looks suspicious or fake',
];

/// Report a problem (design): pick a reason, optional details,
/// submit. Filing mirrors the web's `saveReport` batch — the report
/// lands in the shop's inbox for review.
class ReportProblemScreen extends StatefulWidget {
  const ReportProblemScreen({
    super.key,
    required this.offer,
    this.dataService,
    this.onSubmit,
  });

  final HomeOffer offer;
  final NearZoopDataService? dataService;

  /// Overrides the submitter (tests). Returns the report doc id.
  final Future<String> Function({required String reason, required String note})?
  onSubmit;

  @override
  State<ReportProblemScreen> createState() => _ReportProblemScreenState();
}

class _ReportProblemScreenState extends State<ReportProblemScreen> {
  int _selected = 0;
  final TextEditingController _note = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  String get _rawOfferId {
    final String id = widget.offer.id;
    final String prefix = '${widget.offer.shopUid}_';
    return (widget.offer.shopUid.isNotEmpty && id.startsWith(prefix))
        ? id.substring(prefix.length)
        : id;
  }

  Future<void> _submit() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final String reason = kReportReasons[_selected];
      final Future<String> Function({
        required String reason,
        required String note,
      })
      submit =
          widget.onSubmit ??
          ({required String reason, required String note}) async {
            NearZoopDataService service =
                widget.dataService ?? NearZoopDataService();
            return service.submitReport(
              shopUid: widget.offer.shopUid,
              offerId: _rawOfferId,
              offerTitle: widget.offer.title,
              reason: reason,
              note: note,
            );
          };
      track('report_submitted', <String, Object?>{
        'reason': kReportReasons[_selected],
        'has_note': _note.text.trim().isNotEmpty ? 1 : 0,
      });
      final String docId = await submit(
        reason: reason,
        note: _note.text.trim(),
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute<void>(
          builder: (_) => ReportReceivedScreen(
            offerTitle: widget.offer.title,
            reportId: docId,
            at: DateTime.now(),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      _snack('Couldn’t send that report. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    final HomeOffer offer = widget.offer;
    return Scaffold(
      backgroundColor: _kCream,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: _kCream,
          border: Border(top: BorderSide(color: _kInk, width: 1.6)),
        ),
        padding: EdgeInsets.fromLTRB(
          18 * u,
          14 * u,
          18 * u,
          insets.bottom + 14 * u,
        ),
        child: _sending
            ? Container(
                height: 56 * u,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8DCC2),
                  borderRadius: BorderRadius.circular(18 * u),
                  border: Border.all(
                    color: _kInk.withValues(alpha: 0.4),
                    width: 1.8 * u,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.refresh, size: 20 * u, color: _kMuted),
                    SizedBox(width: 8 * u),
                    Text(
                      'Sending…',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 17 * u,
                        color: _kMuted,
                      ),
                    ),
                  ],
                ),
              )
            : SignInCta(
                label: 'Submit report',
                icon: Icons.flag_outlined,
                width: double.infinity,
                height: 56 * u,
                fontSize: 17 * u,
                onTap: _submit,
              ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          18 * u,
          insets.top + 12 * u,
          18 * u,
          24 * u,
        ),
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SignInBackButton(
                onTap: () => Navigator.of(context).pop(),
                diameter: 48 * u,
                iconSize: 18 * u,
              ),
              SizedBox(width: 14 * u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Report a problem',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: 24 * u,
                        letterSpacing: -0.5 * u,
                        color: _kInk,
                      ),
                    ),
                    SizedBox(height: 2 * u),
                    Text(
                      '${offer.title} · ${offer.shopName}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w500,
                        fontSize: 13.5 * u,
                        color: _kMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'WHAT’S WRONG?'),
          SizedBox(height: 10 * u),
          Container(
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
            child: Column(
              children: <Widget>[
                for (int i = 0; i < kReportReasons.length; i++) ...<Widget>[
                  if (i > 0)
                    const Divider(height: 1, thickness: 1, color: _kDivider),
                  TapFeedback.sticker(
                    onTap: () => setState(() => _selected = i),
                    child: Padding(
                      padding: EdgeInsets.all(16 * u),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 28 * u,
                            height: 28 * u,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _selected == i
                                    ? _kInk
                                    : const Color(0xFFB8A888),
                                width: 2 * u,
                              ),
                            ),
                            child: _selected == i
                                ? Container(
                                    width: 13 * u,
                                    height: 13 * u,
                                    decoration: const BoxDecoration(
                                      color: _kOrange,
                                      shape: BoxShape.circle,
                                    ),
                                  )
                                : null,
                          ),
                          SizedBox(width: 14 * u),
                          Expanded(
                            child: Text(
                              kReportReasons[i],
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w700,
                                fontSize: 16 * u,
                                color: _kInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'DETAILS (OPTIONAL)'),
          SizedBox(height: 10 * u),
          TextField(
            controller: _note,
            minLines: 4,
            maxLines: 6,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15 * u,
              color: _kInk,
            ),
            decoration: InputDecoration(
              hintText:
                  'What did you see? e.g. Shop said offer ended on Sunday',
              hintStyle: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15 * u,
                height: 1.35,
                color: _kMuted,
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
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16 * u),
                borderSide: BorderSide(color: _kInk, width: 2.2 * u),
              ),
              contentPadding: EdgeInsets.all(14 * u),
            ),
          ),
          SizedBox(height: 14 * u),
          Text(
            'Reports are reviewed by people. Misuse of reporting can limit your account.',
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

/// Report received (design): yellow check tile, ref + timestamp,
/// "Back to offer".
class ReportReceivedScreen extends StatelessWidget {
  const ReportReceivedScreen({
    super.key,
    required this.offerTitle,
    required this.reportId,
    required this.at,
    this.onBack,
  });

  final String offerTitle;
  final String reportId;
  final DateTime at;
  final VoidCallback? onBack;

  String get _ref {
    final String digits = reportId.replaceAll(RegExp(r'[^0-9]'), '');
    final String tail = digits.length >= 5
        ? digits.substring(digits.length - 5)
        : reportId.length >= 5
        ? reportId.substring(reportId.length - 5)
        : reportId;
    return 'RPT-$tail';
  }

  String get _stamp {
    const List<String> months = <String>[
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    final DateTime d = at.toLocal();
    final int h24 = d.hour;
    final int h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final String ampm = h24 >= 12 ? 'PM' : 'AM';
    return '${d.day} ${months[d.month - 1]} ${d.year}, '
        '$h12:${d.minute.toString().padLeft(2, '0')} $ampm';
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
          24 * u,
        ),
        children: <Widget>[
          Align(
            alignment: Alignment.centerRight,
            child: TapFeedback.sticker(
              onTap: onBack ?? () => Navigator.of(context).pop(),
              child: Container(
                width: 48 * u,
                height: 48 * u,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _kWhite,
                  shape: BoxShape.circle,
                  border: Border.all(color: _kInk, width: 2.4 * u),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: _kInk,
                      offset: Offset(3 * u, 3 * u),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Icon(Icons.close, size: 20 * u, color: _kInk),
              ),
            ),
          ),
          SizedBox(height: 36 * u),
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.rotate(
              angle: -0.055,
              child: Container(
                width: 112 * u,
                height: 112 * u,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _kYellow,
                  borderRadius: BorderRadius.circular(26 * u),
                  border: Border.all(color: _kInk, width: 2.2 * u),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: _kInk,
                      offset: Offset(3 * u, 3 * u),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Icon(Icons.check, size: 52 * u, color: _kInk),
              ),
            ),
          ),
          SizedBox(height: 26 * u),
          Text(
            'Report received.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 34 * u,
              letterSpacing: -0.6 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 12 * u),
          Text(
            'Thanks. Our team will review “$offerTitle” within 48 hours. '
            'If something’s wrong, we’ll update or remove it.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              fontSize: 16 * u,
              height: 1.45,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 18 * u),
          Text(
            'REF  ·  $_ref  ·  $_stamp',
            style: TextStyle(
              fontFamily: 'IBMPlexMono',
              fontWeight: FontWeight.w500,
              fontSize: 13 * u,
              letterSpacing: 1.2 * u,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 22 * u),
          SignInCta(
            label: 'Back to offer',
            width: double.infinity,
            height: 56 * u,
            fontSize: 17 * u,
            onTap: onBack ?? () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
