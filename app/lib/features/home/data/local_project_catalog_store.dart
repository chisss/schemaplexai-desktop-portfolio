import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';

class LocalProjectCatalogStore {
  const LocalProjectCatalogStore({this.filePath});

  static const statusAvailable = 'available';
  static const statusMissing = 'missing';
  static const statusMoved = 'moved';
  static const statusUnavailable = 'unavailable';

  final String? filePath;

  Future<List<ProjectSummary>> load() async {
    final file = _file();
    if (!await file.exists()) {
      return const <ProjectSummary>[];
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      final projects = _projectsFromJson(decoded);
      return projects;
    } catch (error, stackTrace) {
      developer.log(
        'Unable to read local project catalog; using an empty catalog.',
        name: 'schemaplexai.projects',
        error: error,
        stackTrace: stackTrace,
      );
      return const <ProjectSummary>[];
    }
  }

  Future<List<ProjectSummary>> loadWithPathStatus() async {
    final projects = await load();
    final resolvedProjects = <ProjectSummary>[];
    for (final project in projects) {
      resolvedProjects.add(await resolveProjectPathStatus(project));
    }
    return List<ProjectSummary>.unmodifiable(resolvedProjects);
  }

  Future<ProjectSummary> resolveProjectPathStatus(
      ProjectSummary project) async {
    if (project.path.contains('\u0000') || project.path.trim().isEmpty) {
      return _copyProjectWithStatus(project, statusUnavailable);
    }
    try {
      final directory = Directory(project.path);
      if (await directory.exists()) {
        return _copyProjectWithStatus(project, statusAvailable);
      }
      final parent = directory.parent;
      if (parent.path == directory.path || await parent.exists()) {
        return _copyProjectWithStatus(project, statusMissing);
      }
      return _copyProjectWithStatus(project, statusMoved);
    } catch (error, stackTrace) {
      developer.log(
        'Unable to resolve local project path status.',
        name: 'schemaplexai.projects',
        error: error,
        stackTrace: stackTrace,
      );
      return _copyProjectWithStatus(project, statusUnavailable);
    }
  }

  Future<List<ProjectSummary>> removeById(String projectId) async {
    final projects = await load();
    final nextProjects = projects
        .where((project) => project.id != projectId)
        .toList(growable: false);
    await save(nextProjects);
    return List<ProjectSummary>.unmodifiable(nextProjects);
  }

  Future<List<ProjectSummary>> relinkProject(
    ProjectSummary existing,
    ProjectSummary replacement,
  ) async {
    final projects = await load();
    final nextProjects = projects
        .map(
          (project) => project.id == existing.id
              ? ProjectSummary(
                  id: existing.id,
                  name: replacement.name,
                  path: replacement.path,
                  status: replacement.status,
                  pendingCount: existing.pendingCount,
                )
              : project,
        )
        .toList(growable: false);
    await save(nextProjects);
    return List<ProjectSummary>.unmodifiable(nextProjects);
  }

  Future<void> save(List<ProjectSummary> projects) async {
    final file = _file();
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    final payload = '${encoder.convert({
          'projects': _uniqueProjects(projects)
              .map(_projectSummaryToJson)
              .toList(growable: false),
        })}\n';
    final tempFile = File('${file.path}.tmp');
    await tempFile.writeAsString(payload, flush: true);
    try {
      await tempFile.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) {
        await file.delete();
      }
      await tempFile.rename(file.path);
    }
  }

  File _file() {
    final overridePath = filePath;
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return File(overridePath);
    }
    return File('${_defaultConfigDirectory().path}/projects.json');
  }

  Directory _defaultConfigDirectory() {
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return Directory('$appData/SchemaPlexAI Desktop');
      }
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        return Directory('$userProfile/AppData/Roaming/SchemaPlexAI Desktop');
      }
    }
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      return Directory('$home/.schemaplexai-desktop');
    }
    return Directory('${Directory.current.path}/.schemaplexai-desktop');
  }
}

ProjectSummary _copyProjectWithStatus(ProjectSummary project, String status) {
  return ProjectSummary(
    id: project.id,
    name: project.name,
    path: project.path,
    status: status,
    pendingCount: project.pendingCount,
  );
}

List<ProjectSummary> _projectsFromJson(Object? decoded) {
  final Object? value;
  if (decoded is Map<String, Object?>) {
    value = decoded['projects'];
  } else if (decoded is Map) {
    value = decoded['projects'];
  } else {
    value = decoded;
  }

  if (value is! List) {
    return const <ProjectSummary>[];
  }

  return _uniqueProjects(
    value.map(_projectSummaryFromJson).whereType<ProjectSummary>(),
  );
}

ProjectSummary? _projectSummaryFromJson(Object? value) {
  final Map<String, Object?> json;
  if (value is Map<String, Object?>) {
    json = value;
  } else if (value is Map) {
    json = value.map((key, value) => MapEntry(key.toString(), value));
  } else {
    return null;
  }

  final id = _stringValue(json['id']);
  final name = _stringValue(json['name']);
  final path = _stringValue(json['path']);
  if (id == null || name == null || path == null) {
    return null;
  }

  return ProjectSummary(
    id: id,
    name: name,
    path: path,
    status: _stringValue(json['status']) ?? 'imported',
    pendingCount: _intValue(json['pendingCount']),
  );
}

Map<String, Object?> _projectSummaryToJson(ProjectSummary project) {
  return {
    'id': project.id,
    'name': project.name,
    'path': project.path,
    'status': project.status,
    'pendingCount': project.pendingCount,
  };
}

List<ProjectSummary> _uniqueProjects(Iterable<ProjectSummary> projects) {
  final uniqueProjects = <ProjectSummary>[];
  for (final project in projects) {
    final existingIndex = uniqueProjects.indexWhere(
      (candidate) => candidate.id == project.id,
    );
    if (existingIndex >= 0) {
      uniqueProjects[existingIndex] = project;
    } else {
      uniqueProjects.add(project);
    }
  }
  return List.unmodifiable(uniqueProjects);
}

String? _stringValue(Object? value) {
  return value is String && value.isNotEmpty ? value : null;
}

int _intValue(Object? value) {
  if (value is int) {
    return value;
  }
  return 0;
}
