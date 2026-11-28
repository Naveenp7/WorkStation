import 'package:flutter/material.dart';

import '../../core/icons.dart';
import '../../core/theme.dart';

class BrainType {
  final String key;
  final String label;
  final IconData icon;
  final Color color;
  const BrainType(this.key, this.label, this.icon, this.color);
}

const brainTypes = [
  BrainType('note', 'Notes', Ic.note, AppColors.amber),
  BrainType('voice', 'Voice', Ic.mic, AppColors.pink),
  BrainType('image', 'Images', Ic.image, AppColors.teal),
  BrainType('link', 'Links', Ic.link, AppColors.blue),
  BrainType('pdf', 'PDFs', Ic.pdf, AppColors.danger),
  BrainType('file', 'Files', Ic.file, AppColors.purple),
  BrainType('code', 'Code', Ic.code, AppColors.green),
  BrainType('research', 'Research', Ic.research, AppColors.accent),
];

BrainType brainType(String key) => brainTypes.firstWhere((t) => t.key == key, orElse: () => brainTypes.first);

String brainTypeSingular(String key) => switch (key) {
      'note' => 'Note',
      'voice' => 'Voice memo',
      'image' => 'Image',
      'link' => 'Link',
      'pdf' => 'PDF',
      'file' => 'File',
      'code' => 'Code snippet',
      'research' => 'Research',
      _ => 'Item',
    };
