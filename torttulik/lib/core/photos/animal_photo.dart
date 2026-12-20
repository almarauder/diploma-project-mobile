import 'dart:io';

import 'package:flutter/material.dart';

import '../network/image_url.dart';
import 'animal_photo_store.dart';

/// Фото животного: картинка с сервера (она одинакова на всех телефонах),
/// а пока фото не ушло на сервер или нет связи — снимок с этого телефона.
class AnimalPhoto extends StatefulWidget {
  const AnimalPhoto({
    super.key,
    required this.animalId,
    required this.placeholder,
    this.url,
    this.fit = BoxFit.cover,
  });

  final int animalId;

  /// photo_url из ответа сервера: `https://…` или старый `/uploads/…`.
  final String? url;
  final Widget placeholder;
  final BoxFit fit;

  @override
  State<AnimalPhoto> createState() => _AnimalPhotoState();
}

class _AnimalPhotoState extends State<AnimalPhoto> {
  @override
  void initState() {
    super.initState();
    AnimalPhotoStore.instance.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AnimalPhotoStore.instance,
      builder: (context, _) {
        final store = AnimalPhotoStore.instance;
        final id = widget.animalId;

        if (store.isDeleted(id)) return widget.placeholder;

        final local = store.pathFor(id);
        Widget localImage() => local == null
            ? widget.placeholder
            : Image.file(
                File(local),
                fit: widget.fit,
                errorBuilder: (_, __, ___) => widget.placeholder,
              );

        // фото ещё не на сервере — показываем снимок с телефона
        if (local != null && store.prefersLocal(id)) return localImage();

        final remote = resolveImageUrl(store.remoteFor(id) ?? widget.url);
        if (remote.isEmpty) return localImage();

        return Image.network(
          remote,
          fit: widget.fit,
          // пока грузится или нет сети — снимок с телефона, если он есть
          loadingBuilder: (_, child, progress) =>
              progress == null ? child : localImage(),
          errorBuilder: (_, __, ___) => localImage(),
        );
      },
    );
  }
}
