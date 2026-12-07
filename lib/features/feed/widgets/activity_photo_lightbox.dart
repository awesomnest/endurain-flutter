import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen zoomable lightbox for an uploaded Endurain activity photo or
/// a live-matched Immich photo.
class ActivityPhotoLightbox extends StatefulWidget {
  const ActivityPhotoLightbox({
    super.key,
    required this.imageUrl,
    this.titleLabel,
    this.caption,
    this.takenAt,
    this.isImmich = false,
    this.canMutate = false,
    this.onSaveCopyToActivity,
    this.onDeletePhoto,
  });

  factory ActivityPhotoLightbox.uploaded({
    required ActivityMediaItem item,
    required bool canMutate,
    Future<bool> Function()? onDeletePhoto,
  }) {
    final isVideo = item.mediaType.trim().toLowerCase() == 'video';
    return ActivityPhotoLightbox(
      imageUrl: item.url,
      titleLabel: isVideo ? 'Activity Video' : 'Activity Photo',
      canMutate: canMutate,
      onDeletePhoto: onDeletePhoto,
    );
  }

  factory ActivityPhotoLightbox.immich({
    required ImmichActivityPhoto photo,
    required bool canMutate,
    Future<ActivityMediaItem?> Function()? onSaveCopyToActivity,
  }) {
    final coords = (photo.latitude != null && photo.longitude != null)
        ? '${photo.latitude!.toStringAsFixed(4)}, '
              '${photo.longitude!.toStringAsFixed(4)}'
        : null;
    final caption = <String>[
      if (photo.originalFilename != null && photo.originalFilename!.isNotEmpty)
        photo.originalFilename!,
      ?coords,
    ].join(' · ');
    return ActivityPhotoLightbox(
      imageUrl: photo.originalUrl,
      titleLabel: 'From Immich',
      caption: caption.isEmpty ? null : caption,
      takenAt: photo.takenAt,
      isImmich: true,
      canMutate: canMutate,
      onSaveCopyToActivity: onSaveCopyToActivity,
    );
  }

  final String imageUrl;
  final String? titleLabel;
  final String? caption;
  final DateTime? takenAt;
  final bool isImmich;
  final bool canMutate;
  final Future<ActivityMediaItem?> Function()? onSaveCopyToActivity;
  final Future<bool> Function()? onDeletePhoto;

  @override
  State<ActivityPhotoLightbox> createState() => _ActivityPhotoLightboxState();
}

class _ActivityPhotoLightboxState extends State<ActivityPhotoLightbox> {
  bool _busy = false;
  bool _savedCopy = false;

  Future<void> _handleSaveCopy() async {
    final handler = widget.onSaveCopyToActivity;
    if (handler == null || _busy) {
      return;
    }
    setState(() => _busy = true);
    final result = await handler();
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      if (result != null) {
        _savedCopy = true;
      }
    });
  }

  Future<void> _handleDelete() async {
    final handler = widget.onDeletePhoto;
    if (handler == null || _busy) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Photo'),
        content: const Text('Remove this photo from the activity?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _busy = true);
    final deleted = await handler();
    if (!mounted) {
      return;
    }
    if (deleted) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final timeLabel = widget.takenAt != null
        ? DateFormat.yMMMd().add_jm().format(widget.takenAt!.toLocal())
        : null;
    final captionParts = <String>[
      if (widget.caption != null && widget.caption!.isNotEmpty) widget.caption!,
      ?timeLabel,
    ];

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.titleLabel ??
              (widget.isImmich ? 'From Immich' : 'Activity Photo'),
        ),
        actions: [
          if (widget.canMutate &&
              !widget.isImmich &&
              widget.onDeletePhoto != null)
            IconButton(
              tooltip: 'Delete photo',
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: AdaptiveLoadingIndicator(),
                    )
                  : const Icon(Icons.delete_outline_rounded),
              onPressed: _busy ? null : _handleDelete,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Image.network(
                  widget.imageUrl,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) {
                      return child;
                    }
                    return const Center(child: AdaptiveLoadingIndicator());
                  },
                  errorBuilder: (_, _, _) => const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (captionParts.isNotEmpty ||
              (widget.isImmich &&
                  widget.canMutate &&
                  widget.onSaveCopyToActivity != null))
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                color: Colors.black87,
                padding: const EdgeInsets.all(UIConstants.paddingStandard),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (captionParts.isNotEmpty)
                      Text(
                        captionParts.join(' · '),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    if (widget.isImmich &&
                        widget.canMutate &&
                        widget.onSaveCopyToActivity != null) ...[
                      if (captionParts.isNotEmpty) const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: (_busy || _savedCopy)
                            ? null
                            : _handleSaveCopy,
                        icon: _busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: AdaptiveLoadingIndicator(),
                              )
                            : Icon(
                                _savedCopy
                                    ? Icons.check_rounded
                                    : Icons.download_rounded,
                              ),
                        label: Text(
                          _savedCopy
                              ? 'Saved to Activity'
                              : 'Save copy to Activity',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
