import 'dart:io';

import 'package:flutter/material.dart';

import 'animal_photo_store.dart';

/// Фото животного: сначала снимок с этого телефона, потом картинка с сервера, потом заглушка.
class AnimalPhoto extends StatefulWidget {
  const AnimalPhoto({
    super.key,
    required this.animalId,
    required this.placeholder,
    this.url,
    this.fit = BoxFit.cover,
  });

  final int animalId;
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

  Widget _remote() {
    final url = widget.url;
    if (url == null || url.isEmpty) return widget.placeholder;
    return Image.network(
      url,
      fit: widget.fit,
      errorBuilder: (_, __, ___) => widget.placeholder,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AnimalPhotoStore.instance,
      builder: (context, _) {
        final path = AnimalPhotoStore.instance.pathFor(widget.animalId);
        if (path == null) return _remote();
        return Image.file(
          File(path),
          fit: widget.fit,
          errorBuilder: (_, __, ___) => _remote(),
        );
      },
    );
  }
}
