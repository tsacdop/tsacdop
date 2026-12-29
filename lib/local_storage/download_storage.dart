import 'dart:io';

const int _statBatchSize = 32;

Future<({int bytes, int files})> measureDownloadStorage(
  Iterable<Directory> directories,
) async {
  final dirList = directories.toList(growable: false);
  if (dirList.isEmpty) return (bytes: 0, files: 0);

  final existsFlags = await Future.wait(dirList.map((d) => d.exists()));
  final existingDirs = <Directory>[
    for (var i = 0; i < dirList.length; i++)
      if (existsFlags[i]) dirList[i],
  ];
  if (existingDirs.isEmpty) return (bytes: 0, files: 0);

  final results = await Future.wait(existingDirs.map(_measureDirectory));
  var bytes = 0;
  var files = 0;
  for (final result in results) {
    bytes += result.bytes;
    files += result.files;
  }
  return (bytes: bytes, files: files);
}

Future<({int bytes, int files})> _measureDirectory(Directory directory) async {
  var bytes = 0;
  var files = 0;
  final batch = <File>[];

  Future<void> flushBatch() async {
    if (batch.isEmpty) return;
    final stats = await Future.wait(batch.map((file) => file.stat()));
    batch.clear();
    for (final stat in stats) {
      if (stat.type != FileSystemEntityType.file) continue;
      bytes += stat.size;
      files++;
    }
  }

  await for (final entity in directory.list(
    recursive: true,
    followLinks: false,
  )) {
    if (entity is! File) continue;
    batch.add(entity);
    if (batch.length >= _statBatchSize) {
      await flushBatch();
    }
  }
  await flushBatch();
  return (bytes: bytes, files: files);
}
