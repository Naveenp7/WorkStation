import 'package:flutter/widgets.dart';

/// Single place for every icon in the app (Phosphor icon font, bundled via
/// the phosphor_flutter package; plain IconData because Flutter 3.47 made
/// IconData final). Regenerate codepoints from that package if adding icons.
/// Single place for every icon in the app (Phosphor). Keeps the visual
/// language consistent: regular weight everywhere, fill for selected states.
class Ic {
  // navigation
  static const IconData today = IconData(0xe2c2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData todayFill = IconData(0xe2c2, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData work = IconData(0xe186, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData workFill = IconData(0xe186, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData assistant = IconData(0xe16c, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData assistantFill = IconData(0xe16c, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData pc = IconData(0xe560, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData pcFill = IconData(0xe560, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData vault = IconData(0xe76e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData vaultFill = IconData(0xe76e, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');

  // actions
  static const IconData add = IconData(0xe3d4, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData search = IconData(0xe30c, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData settings = IconData(0xe272, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData close = IconData(0xe4f6, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData check = IconData(0xe182, fontFamily: 'PhosphorBold', fontPackage: 'phosphor_flutter');
  static const IconData send = IconData(0xe08e, fontFamily: 'PhosphorBold', fontPackage: 'phosphor_flutter');
  static const IconData back = IconData(0xe058, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData chevron = IconData(0xe13a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData chevronDown = IconData(0xe136, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData chevronLeft = IconData(0xe138, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData more = IconData(0xe1fe, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData edit = IconData(0xe3b4, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData trash = IconData(0xe4a6, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData copy = IconData(0xe1ca, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData share = IconData(0xeaf0, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData refresh = IconData(0xe036, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData open = IconData(0xe5de, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData pin = IconData(0xe3e2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData pinFill = IconData(0xe3e2, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData filter = IconData(0xe268, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData history = IconData(0xe1a0, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData newChat = IconData(0xe34c, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData drag = IconData(0xeae2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData undo = IconData(0xe038, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData download = IconData(0xe20c, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData upload = IconData(0xe4c0, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData scan = IconData(0xe0f2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData link = IconData(0xe2e6, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData globe = IconData(0xe28e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');

  // work
  static const IconData task = IconData(0xe184, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData calendar = IconData(0xe10a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData clock = IconData(0xe19a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData bell = IconData(0xe0ce, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData repeat = IconData(0xe3f6, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData flag = IconData(0xe244, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData flagFill = IconData(0xe244, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData tag = IconData(0xe2a2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData hourglass = IconData(0xe2ba, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData folder = IconData(0xe25a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData journal = IconData(0xe34e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData idea = IconData(0xe2dc, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData focus = IconData(0xe492, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData insights = IconData(0xe150, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData streak = IconData(0xe242, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData subtasks = IconData(0xeadc, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData plan = IconData(0xe5b6, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData sort = IconData(0xe444, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData extract = IconData(0xe484, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData summary = IconData(0xe0a8, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData ask = IconData(0xe178, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData play = IconData(0xe3d0, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData pause = IconData(0xe39e, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData stop = IconData(0xe46c, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData target = IconData(0xe47c, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData warning = IconData(0xe4e0, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData info = IconData(0xe2ce, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData rocket = IconData(0xe3fe, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData box = IconData(0xe00c, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData wand = IconData(0xe6b6, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');

  // pc
  static const IconData cpu = IconData(0xe610, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData memory = IconData(0xe9c4, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData disk = IconData(0xe2a0, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData gpu = IconData(0xe612, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData network = IconData(0xe4ea, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData process = IconData(0xe2f4, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData server = IconData(0xe29e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData terminal = IconData(0xeae8, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData power = IconData(0xe3da, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData lock = IconData(0xe308, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData moon = IconData(0xe330, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData sun = IconData(0xe472, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData mute = IconData(0xe45a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData screen = IconData(0xe32e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData clipboard = IconData(0xe198, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData launch = IconData(0xe5da, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData health = IconData(0xe2ac, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData battery = IconData(0xe0c2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData charging = IconData(0xe0ba, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData plug = IconData(0xeb56, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData plugOff = IconData(0xeb5a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData logs = IconData(0xeb7a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData arrowUp = IconData(0xe08e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData arrowDown = IconData(0xe03e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData uptime = IconData(0xe19e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData bookmark = IconData(0xe0ea, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');

  // standby
  static const IconData standby = IconData(0xe006, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData music = IconData(0xe340, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData skipBack = IconData(0xe5a4, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData skipForward = IconData(0xe5a6, fontFamily: 'PhosphorFill', fontPackage: 'phosphor_flutter');
  static const IconData volUp = IconData(0xe44a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData volDown = IconData(0xe44c, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData phone = IconData(0xe1e0, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData dim = IconData(0xe58e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');

  // vault
  static const IconData note = IconData(0xe348, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData mic = IconData(0xe326, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData image = IconData(0xe2ca, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData camera = IconData(0xe10e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData pdf = IconData(0xe702, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData file = IconData(0xe230, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData code = IconData(0xe1bc, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData research = IconData(0xe79e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData paste = IconData(0xe196, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData connections = IconData(0xeb58, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData waveform = IconData(0xe802, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData eye = IconData(0xe220, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData eyeOff = IconData(0xe224, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');

  // settings
  static const IconData user = IconData(0xe4c2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData key = IconData(0xe2d6, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData model = IconData(0xe1da, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData palette = IconData(0xe6c8, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData backup = IconData(0xe1ae, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData restore = IconData(0xe1a0, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData erase = IconData(0xe4a8, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData speed = IconData(0xe628, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');
  static const IconData coffee = IconData(0xe1c2, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter');

  // mood
  static const List<IconData> mood = [
    IconData(0xe43e, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter'),
    IconData(0xe43a, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter'),
    IconData(0xe438, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter'),
    IconData(0xe436, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter'),
    IconData(0xe666, fontFamily: 'PhosphorRegular', fontPackage: 'phosphor_flutter'),
  ];
}
