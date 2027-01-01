import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'skill_file.dart';

const skillTemplate = 'assets/skills/my-skill.txt';
const skillExample = 'assets/skills/guitar-example.txt';

/// Files on this device, chosen by the user each time. It needs no permission.
abstract interface class SkillFiles {
  /// Null if the user chose none. Throws a [SkillFileProblem] if the file is
  /// not text.
  Future<({String name, String text})?> open();

  /// Returns false if the user changed their mind.
  Future<bool> save(String name, String text);
}

class DeviceSkillFiles implements SkillFiles {
  @override
  Future<({String name, String text})?> open() async {
    // Any type, since phones often don't know that a .txt or .md file is text.
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    if ((await file.length() ?? 0) > mostSkillBytes) {
      throw const SkillFileProblem(
        'That file is too big for a skill file. Please choose a text file.',
      );
    }
    return (name: file.name, text: readSkillText(await file.readAsBytes()));
  }

  @override
  Future<bool> save(String name, String text) async {
    // Windows line ends, so that every text editor shows the lines.
    final bytes = utf8.encode(
      const LineSplitter().convert(text).map((l) => '$l\r\n').join(),
    );
    return await FilePicker.saveFile(
          fileName: name,
          bytes: Uint8List.fromList(bytes),
          mimeType: 'text/plain',
        ) !=
        null;
  }
}

final skillFilesProvider = Provider<SkillFiles>((ref) => DeviceSkillFiles());
