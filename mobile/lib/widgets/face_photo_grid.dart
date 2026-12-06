import 'package:flutter/material.dart';

import 'common.dart';
import 'evidence_image.dart';

/// Cac anh trong mot ho so dang ky khuon mat, moi anh kem ten tu the; bam anh de phong to.
class FacePhotoGrid extends StatelessWidget {
  const FacePhotoGrid({super.key, required this.photos});

  /// (nhan tu the, URL anh co chu ky hoac null).
  final List<(String, String?)> photos;

  @override
  Widget build(BuildContext context) {
    return ResponsiveGrid(
      minItemWidth: 140,
      maxColumns: 3,
      children: [
        for (final (label, url) in photos)
          Column(
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                  ),
                  child: EvidenceImage(path: url, size: double.infinity),
                ),
              ),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
      ],
    );
  }
}
