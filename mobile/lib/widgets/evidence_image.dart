import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';

/// Anh bang chung/anh doi chieu (URL co chu ky tu API). Cham de phong to.
class EvidenceImage extends StatelessWidget {
  const EvidenceImage({super.key, required this.path, this.size = 48, this.radius = 8});

  final String? path;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final url = context.read<ApiClient>().mediaUrl(path);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    if (url.isEmpty) {
      return SizedBox(width: size, height: size, child: Icon(Icons.image_not_supported_outlined, color: muted));
    }
    return InkWell(
      borderRadius: BorderRadius.circular(radius),
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              InteractiveViewer(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stack) => const SizedBox.square(dimension: 240, child: _Broken()),
                ),
              ),
              Positioned(
                right: 4,
                top: 4,
                child: IconButton.filledTonal(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ),
            ],
          ),
        ),
      ),
      // width/height cua Image.network khong ap cho widget errorBuilder tra ve: anh tai
      // hong (file da bi xoa, het han...) thi icon thay the gian het cho cha cho phep -
      // trong ListTile.leading la ca chieu ngang hang. Khung SizedBox giu dung o vuong.
      child: SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.network(url, fit: BoxFit.cover, errorBuilder: (context, error, stack) => const _Broken()),
        ),
      ),
    );
  }
}

class _Broken extends StatelessWidget {
  const _Broken();

  @override
  Widget build(BuildContext context) => const Center(child: Icon(Icons.broken_image_outlined));
}
