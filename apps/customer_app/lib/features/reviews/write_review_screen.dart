import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/theme.dart';
import '../../core/api/api_exception.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_service.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import 'models.dart';
import 'providers.dart';
import 'widgets.dart';

const maxReviewPhotos = 2;
const maxReviewChars = 2000;
const _maxPhotoBytes = 5 * 1024 * 1024; // the Storage bucket limit

class ReviewPhoto {
  ReviewPhoto(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
  String get extension {
    final e = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    return const {'jpg', 'jpeg', 'png', 'webp'}.contains(e)
        ? (e == 'jpeg' ? 'jpg' : e)
        : 'jpg';
  }

  String get contentType => switch (extension) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };
}

/// Opens the camera or gallery for at most [slots] photos. Photos over 5 MB are skipped.
Future<List<ReviewPhoto>> pickReviewPhotos(
  BuildContext context,
  int slots,
) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return const [];
  final picker = ImagePicker();
  Future<List<XFile>> one() async {
    final f = await picker.pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1600,
    );
    return [?f];
  }

  final files = source == ImageSource.camera || slots == 1
      ? await one()
      : await picker.pickMultiImage(
          imageQuality: 80,
          maxWidth: 1600,
          limit: slots,
        );
  final out = <ReviewPhoto>[];
  for (final f in files.take(slots)) {
    final bytes = await f.readAsBytes();
    if (bytes.length <= _maxPhotoBytes) out.add(ReviewPhoto(f.name, bytes));
  }
  if (out.length < files.take(slots).length && context.mounted) {
    showSnack(context, 'Photos must be smaller than 5 MB.', error: true);
  }
  return out;
}

typedef PhotoPicker = Future<List<ReviewPhoto>> Function(BuildContext, int);

/// Write a new review, or edit [ReviewTarget.existing]. Photos are optional (max 2): they are uploaded straight to Storage, then their paths are
/// sent with the review, which the backend verifies again.
class WriteReviewScreen extends ConsumerStatefulWidget {
  const WriteReviewScreen({
    super.key,
    required this.target,
    this.pickPhotos = pickReviewPhotos,
  });
  final ReviewTarget target;
  final PhotoPicker pickPhotos;
  @override
  ConsumerState<WriteReviewScreen> createState() => _WriteReviewScreenState();
}

class _WriteReviewScreenState extends ConsumerState<WriteReviewScreen> {
  late int _rating;
  late final TextEditingController _body;
  late final List<ReviewImage> _kept; // photos already on the review
  final List<ReviewPhoto> _added = [];
  bool _busy = false, _submitted = false;

  bool get _editing => widget.target.existing != null;
  int get _photoCount => _kept.length + _added.length;

  @override
  void initState() {
    super.initState();
    final e = widget.target.existing;
    _rating = e?.rating ?? 0;
    _body = TextEditingController(text: e?.body ?? '');
    _kept = [...?e?.images];
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  String? get _ratingError =>
      _submitted && _rating == 0 ? 'Please choose a star rating.' : null;
  String? get _bodyError {
    if (!_submitted) return null;
    final t = _body.text.trim();
    if (t.length < 3) {
      return 'Please write a few words about the product.';
    }
    if (t.length > maxReviewChars) {
      return 'Please keep it under $maxReviewChars characters.';
    }
    return null;
  }

  Future<void> _addPhotos() async {
    final slots = maxReviewPhotos - _photoCount;
    if (slots <= 0 || _busy) return;
    final picked = await widget.pickPhotos(context, slots);
    if (!mounted || picked.isEmpty) return;
    setState(() => _added.addAll(picked.take(slots)));
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (_ratingError != null || _bodyError != null || _busy) return;
    setState(() => _busy = true);
    try {
      final uid = ref.read(currentUserIdProvider)!;
      final paths = [for (final k in _kept) k.path];
      for (final p in _added) {
        paths.add(
          await ref
              .read(imageStorageProvider)
              .uploadReviewImage(
                userId: uid,
                orderItemId: widget.target.orderItemId,
                bytes: p.bytes,
                extension: p.extension,
                contentType: p.contentType,
              ),
        );
      }
      final repo = ref.read(reviewRepositoryProvider);
      final body = _body.text.trim();
      final review = _editing
          ? await repo.update(
              widget.target.existing!.id,
              rating: _rating,
              body: body,
              imagePaths: paths,
            )
          : await repo.create(
              orderItemId: widget.target.orderItemId,
              rating: _rating,
              body: body,
              imagePaths: paths,
            );
      ref.invalidate(myProductReviewProvider(review.productId));
      if (!mounted) return;
      setState(() => _busy = false); // stop the spinner behind the confirmation
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          icon: Icon(Icons.check_circle, size: 48, color: AppColors.success),
          title: Text(_editing ? 'Review updated' : 'Thank you!'),
          content: Text(
            _editing
                ? 'Your changes are now live.'
                : 'Your review has been posted. It helps other riders choose.',
            textAlign: TextAlign.center,
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      if (mounted) context.pop(true);
    } on AuthFailure catch (e) {
      if (mounted) {
        showSnack(context, 'Photo upload failed: ${e.message}', error: true);
      }
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.target;
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit your review' : 'Write a review'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: AppNetworkImage(t.imageUrl, radius: 10),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        t.productName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  'Your rating',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                StarPicker(
                  value: _rating,
                  onChanged: (v) => setState(() => _rating = v),
                ),
                if (_ratingError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _ratingError!,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 12,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                Text(
                  'Your review',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _body,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: maxReviewChars,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText:
                        'What did you like or dislike? How is the quality and ride?',
                    errorText: _bodyError,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Add photos',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '(optional, up to $maxReviewPhotos)',
                      style: TextStyle(color: p.muted, fontSize: 13),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final k in _kept)
                      _Thumb(
                        key: ValueKey(k.path),
                        onTap: () => showPhoto(context, k.url),
                        onRemove: _busy
                            ? null
                            : () => setState(() => _kept.remove(k)),
                        child: AppNetworkImage(k.url, radius: 12),
                      ),
                    for (final a in _added)
                      _Thumb(
                        key: ObjectKey(a),
                        onRemove: _busy
                            ? null
                            : () => setState(() => _added.remove(a)),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(a.bytes, fit: BoxFit.cover),
                        ),
                      ),
                    if (_photoCount < maxReviewPhotos)
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _busy ? null : _addPhotos,
                        child: Container(
                          width: 92,
                          height: 92,
                          decoration: BoxDecoration(
                            border: Border.all(color: p.line),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_a_photo_outlined,
                                color: p.primary,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Add',
                                style: TextStyle(
                                  color: p.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(_editing ? 'Save changes' : 'Submit review'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({super.key, required this.child, this.onTap, this.onRemove});
  final Widget child;
  final VoidCallback? onTap, onRemove;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 92,
    height: 92,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: GestureDetector(onTap: onTap, child: child),
        ),
        Positioned(
          top: -8,
          right: -8,
          child: Material(
            color: Colors.black87,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onRemove,
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(
                  Icons.close,
                  size: 16,
                  color: Colors.white,
                  semanticLabel: 'Remove photo',
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
