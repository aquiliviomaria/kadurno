import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/components.dart';
import '../../app/providers.dart';
import '../foundation/foundation_service.dart';
import 'media_tools.dart';
import 'product_thumbnail.dart';

class PhotoPicker extends ConsumerStatefulWidget {
  const PhotoPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.poultry = false,
  });
  final bool poultry;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  ConsumerState<PhotoPicker> createState() => _PhotoPickerState();
}

class _PhotoPickerState extends ConsumerState<PhotoPicker> {
  bool busy = false;
  String? error;
  Future<void> choose({bool camera = false, bool reuse = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final s = ref.read(foundationProvider);
      String? value;
      if (reuse) {
        final photos = await s.photoReferences(
          module: widget.poultry ? 'poultry' : 'shop',
        );
        if (!mounted) return;
        value = await showDialog<String>(
          context: context,
          builder: (dialog) => AlertDialog(
            icon: const DialogEmblem(
              Icons.photo_camera_rounded,
              color: Color(0xFF3478F6),
            ),
            title: const Text('Fotografias guardadas'),
            content: SizedBox(
              width: 500,
              height: 360,
              child: photos.isEmpty
                  ? const Center(
                      child: Text('Ainda não há fotografias guardadas.'),
                    )
                  : GridView.builder(
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 140,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      itemCount: photos.length,
                      itemBuilder: (_, i) => InkWell(
                        onTap: () => Navigator.pop(dialog, photos[i].$2),
                        child: Column(
                          children: [
                            Expanded(
                              child: ProductThumbnail(
                                photo: photos[i].$2,
                                name: photos[i].$1,
                                size: 100,
                              ),
                            ),
                            Text(
                              photos[i].$1,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        );
      } else {
        value = await s.externalActivity(
          () => pickProductPhoto(camera: camera),
        );
      }
      if (value != null && mounted) widget.onChanged(value);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    leading: const Icon(Icons.photo_camera_outlined),
    title: const Text('Fotografia (opcional)'),
    children: [
      if (widget.value.isNotEmpty)
        ProductThumbnail(photo: widget.value, size: 140),
      if (busy) const LinearProgressIndicator(),
      ErrorNotice(error),
      Wrap(
        spacing: 8,
        children: [
          TextButton.icon(
            onPressed: busy ? null : () => choose(),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Escolher imagem'),
          ),
          if (Platform.isAndroid || Platform.isIOS)
            TextButton.icon(
              onPressed: busy ? null : () => choose(camera: true),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Fotografar'),
            ),
          TextButton.icon(
            onPressed: busy ? null : () => choose(reuse: true),
            icon: const Icon(Icons.collections_outlined),
            label: const Text('Reutilizar fotografia'),
          ),
          if (widget.value.isNotEmpty)
            TextButton(
              onPressed: () => widget.onChanged(''),
              child: const Text('Retirar'),
            ),
        ],
      ),
    ],
  );
}
