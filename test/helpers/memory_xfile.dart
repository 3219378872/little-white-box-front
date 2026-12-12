import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

/// A picker result that completes in the widget test clock, without a browser
/// FileReader or a filesystem. Repository tests still exercise real XFiles.
class MemoryXFile extends XFile {
  final Uint8List _bytes;
  final int? reportedLength;

  MemoryXFile(List<int> bytes, {required String name, this.reportedLength})
    : _bytes = Uint8List.fromList(bytes),
      super(name, name: name);

  @override
  Future<int> length() async => reportedLength ?? _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;
}
