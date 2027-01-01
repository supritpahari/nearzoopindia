import 'package:material_ui/material_ui.dart';

import 'data_service.dart';
import 'phone_auth_service.dart';
import 'sign_in_screen.dart';
import 'src/analytics.dart';
import 'widgets/tap_feedback.dart';

const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);

const List<String> _kRatingLabels = <String>[
  '',
  'Terrible',
  'Poor',
  'Okay',
  'Good',
  'Great',
];

/// Play-Store-style review card: star rating for the shop (plus
/// optional offer rating on request), a short comment, and Submit.
/// Writes to the same `shops/{uid}/reviews/{offerId}_{uid}` doc the
/// website's `saveReview` uses, so reviews are shared across web/app.
class ReviewSheet extends StatefulWidget {
  const ReviewSheet({
    super.key,
    required this.shopUid,
    required this.shopName,
    required this.offerId,
    this.offerTitle,
    this.askOfferRating = false,
    this.dataService,
    this.signedInPhone,
    this.phoneAuthService,
  });

  final String shopUid;
  final String shopName;
  final String offerId;
  final String? offerTitle;

  /// When true (after claiming), show two rows: the offer and the shop.
  final bool askOfferRating;
  final NearZoopDataService? dataService;
  final String? signedInPhone;
  final PhoneAuthService? phoneAuthService;

  @override
  State<ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<ReviewSheet> {
  int _shopRating = 0;
  int _offerRating = 0;
  final TextEditingController _comment = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final int rating = widget.askOfferRating ? _offerRating : _shopRating;
    if (rating == 0 || _busy) return;
    bool signedIn = (widget.signedInPhone ?? '').isNotEmpty;
    if (!signedIn) {
      final bool? ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => SignInScreen(
            phoneAuthService: widget.phoneAuthService,
            title: 'Sign in to leave a review',
            subtitle: 'Sign in so your review is tied to your account.',
          ),
        ),
      );
      if (ok != true || !mounted) return;
      signedIn = true;
    }
    setState(() => _busy = true);
    try {
      NearZoopDataService? service = widget.dataService;
      if (service == null) {
        try {
          service = NearZoopDataService();
        } catch (_) {
          service = null;
        }
      }
      if (service == null) throw StateError('unavailable');
      await service.saveReview(
        shopUid: widget.shopUid,
        offerId: widget.offerId,
        rating: widget.askOfferRating ? _shopRating.clamp(1, 5) : rating,
        offerRating: widget.askOfferRating ? rating : null,
        comment: _comment.text,
        customerName: widget.signedInPhone != null ? _displayName : null,
      );
      if (!mounted) return;
      track('review_submitted', <String, Object?>{
        'shop_uid': widget.shopUid,
        'rating': rating,
        'has_comment': _comment.text.trim().isNotEmpty ? 1 : 0,
      });
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Couldn’t save that. Check your connection and try again.';
      });
    }
  }

  String? _displayName;

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    return Material(
      color: _kSheetBg(),
      child: Padding(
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
            Align(
              alignment: Alignment.centerLeft,
              child: Transform.rotate(
                angle: -0.05,
                child: Container(
                  width: 64 * u,
                  height: 64 * u,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFC631),
                    borderRadius: BorderRadius.circular(16 * u),
                    border: Border.all(color: _kInk, width: 2 * u),
                  ),
                  child: Icon(Icons.star, size: 30 * u, color: _kInk),
                ),
              ),
            ),
            SizedBox(height: 14 * u),
            Text(
              widget.askOfferRating
                  ? 'How was your experience?'
                  : 'Rate ${widget.shopName}',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w900,
                fontSize: 25 * u,
                height: 1.15,
                letterSpacing: -0.4 * u,
                color: _kInk,
              ),
            ),
            SizedBox(height: 6 * u),
            Text(
              widget.askOfferRating
                  ? 'Your feedback helps other customers and the shop.'
                  : (widget.offerTitle ??
                        'Reviews are public and help others decide.'),
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w400,
                fontSize: 14 * u,
                color: _kMuted,
              ),
            ),
            SizedBox(height: 18 * u),
            if (widget.askOfferRating) ...<Widget>[
              _starRow(
                u,
                label: 'This offer',
                value: _offerRating,
                onChanged: (int v) => setState(() => _offerRating = v),
              ),
              SizedBox(height: 14 * u),
              _starRow(
                u,
                label: widget.shopName,
                value: _shopRating,
                onChanged: (int v) => setState(() => _shopRating = v),
              ),
            ] else
              _starRow(
                u,
                label: 'Your rating',
                value: _shopRating,
                onChanged: (int v) => setState(() => _shopRating = v),
              ),
            SizedBox(height: 14 * u),
            TextField(
              controller: _comment,
              minLines: 3,
              maxLines: 5,
              maxLength: 400,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15 * u,
                color: _kInk,
              ),
              decoration: InputDecoration(
                hintText: 'Tell others what went well (optional)',
                hintStyle: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5 * u,
                  color: _kMuted,
                ),
                filled: true,
                fillColor: _kWhite,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14 * u),
                  borderSide: BorderSide(color: _kInk, width: 1.8 * u),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14 * u),
                  borderSide: BorderSide(color: _kInk, width: 1.8 * u),
                ),
                contentPadding: EdgeInsets.all(13 * u),
              ),
            ),
            if (_error != null) ...<Widget>[
              SizedBox(height: 8 * u),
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
            SizedBox(height: 16 * u),
            SignInCta(
              label: _busy ? 'Sending…' : 'Submit review',
              icon: Icons.star_outline,
              width: double.infinity,
              height: 54 * u,
              fontSize: 16 * u,
              busy: _busy,
              onTap:
                  (_shopRating == 0 && !widget.askOfferRating ||
                      _offerRating == 0 && widget.askOfferRating)
                  ? null
                  : _submit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _starRow(
    double u, {
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    final String hint = value == 0 ? 'Tap a star' : _kRatingLabels[value];
    return Container(
      padding: EdgeInsets.all(14 * u),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(16 * u),
        border: Border.all(color: _kInk, width: 1.8 * u),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 15 * u,
                    color: _kInk,
                  ),
                ),
              ),
              Text(
                hint,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5 * u,
                  color: _kMuted,
                ),
              ),
            ],
          ),
          SizedBox(height: 10 * u),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              for (int i = 1; i <= 5; i++)
                TapFeedback.pill(
                  onTap: () => onChanged(i),
                  child: Icon(
                    Icons.star,
                    size: 34 * u,
                    color: i <= value
                        ? const Color(0xFFF5B921)
                        : const Color(0xFFE3D9C2),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Color _kSheetBg() => const Color(0xFFFFF4E0);
