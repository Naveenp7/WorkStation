import 'package:flutter/material.dart';

import '../../core/theme.dart';

class BrainType {
  final String key;
  final String label;
  final IconData icon;
  final Color color;
  const BrainType(this.key, this.label, this.icon, this.color);
}

const brainTypes = [
  BrainType('note', 'Note', Icons.sticky_note_2_rounded, AppColors.primary),
  BrainType('voice', 'Voice', Icons.mic_rounded, AppColors.pink),
  BrainType('image', 'Image', Icons.image_rounded, AppColors.teal),
  BrainType('link', 'Link', Icons.link_rounded, AppColors.info),
  BrainType('pdf', 'PDF', Icons.picture_as_pdf_rounded, AppColors.danger),
  BrainType('file', 'File', Icons.insert_drive_file_rounded, AppColors.muted),
  BrainType('code', 'Code', Icons.code_rounded, AppColors.text),
  BrainType('research', 'Research', Icons.science_rounded, AppColors.violet),
];

BrainType brainType(String key) => brainTypes.firstWhere((t) => t.key == key, orElse: () => brainTypes.first);
