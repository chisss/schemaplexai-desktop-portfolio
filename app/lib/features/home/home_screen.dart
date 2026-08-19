import 'dart:async';

import 'package:flutter/material.dart';
import 'package:schemaplexai_desktop/features/home/data/home_repository.dart';
import 'package:schemaplexai_desktop/features/home/data/local_approval_decision_store.dart';
import 'package:schemaplexai_desktop/features/home/data/local_memory_store.dart';
import 'package:schemaplexai_desktop/features/home/data/local_provider_execution_audit_package_store.dart';
import 'package:schemaplexai_desktop/features/home/data/local_project_catalog_store.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/home/models/home_task_intent.dart';
import 'package:schemaplexai_desktop/features/home/models/local_memory_injection_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_pending_approval.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_context_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_audit_package_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_policy_simulator.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_execution_runbook_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_prompt_request_draft_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_adapter_dry_run_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_approval_gate.dart';
import 'package:schemaplexai_desktop/features/home/models/local_provider_request_export_package_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/local_tool_approval_preview.dart';
import 'package:schemaplexai_desktop/features/home/models/work_session_activity.dart';
import 'package:schemaplexai_desktop/features/home/widgets/action_list.dart';
import 'package:schemaplexai_desktop/features/home/widgets/conversation_list.dart';
import 'package:schemaplexai_desktop/features/home/widgets/project_list.dart';
import 'package:schemaplexai_desktop/features/home/widgets/prompt_composer.dart';
import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';
import 'package:schemaplexai_desktop/features/settings/local_model_route_planner.dart';
import 'package:schemaplexai_desktop/features/settings/local_settings_store.dart';
import 'package:schemaplexai_desktop/features/settings/local_tool_trust_store.dart';
import 'package:schemaplexai_desktop/features/settings/settings_screen.dart';
import 'package:schemaplexai_desktop/native/native_desktop_client.dart';
import 'package:schemaplexai_desktop/shared/widgets/section_title.dart';

const _desktopLayoutBreakpoint = 1080.0;

enum _HomeDestination {
  commandCenter,
  projects,
  specs,
  database,
  testRuns,
  settings,
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.client = const SampleNativeDesktopClient(),
    this.projectCatalogStore = const LocalProjectCatalogStore(),
    this.localMemoryStore = const LocalMemoryStore(),
    this.localApprovalDecisionStore = const LocalApprovalDecisionStore(),
    this.localProviderExecutionAuditPackageStore =
        const LocalProviderExecutionAuditPackageStore(),
    this.settingsStore = const LocalSettingsStore(),
    this.localConfigDiscovery = const LocalConfigDiscovery(),
    this.localToolTrustStore = const LocalToolTrustStore(),
  });

  final NativeDesktopClient client;
  final LocalProjectCatalogStore projectCatalogStore;
  final LocalMemoryStore localMemoryStore;
  final LocalApprovalDecisionStore localApprovalDecisionStore;
  final LocalProviderExecutionAuditPackageStore
      localProviderExecutionAuditPackageStore;
  final LocalSettingsStore settingsStore;
  final LocalConfigDiscovery localConfigDiscovery;
  final LocalToolTrustStore localToolTrustStore;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Future<HomeSnapshot> _snapshotFuture;
  var _importedProjects = <ProjectSummary>[];
  var _localMemories = <LocalMemoryEntry>[];
  ModelRuntimeSnapshot? _modelRuntimeSnapshot;
  var _modelProvider = 'model-gpt-41';
  var _requestedReasoningEffort = 'medium';
  var _disabledModelIds = <String>{};
  var _localSettingsPreferences = LocalSettingsPreferences.defaults();
  var _approvalDecisionRevision = 0;
  LocalConfigDiscoverySnapshot? _localConfigSnapshot;
  HomeTaskIntent? _lastTaskIntent;
  String? _selectedProjectId;
  RoleWorkflowProfile? _selectedWorkflow;
  _HomeDestination _selectedDestination = _HomeDestination.commandCenter;

  @override
  void initState() {
    super.initState();
    _snapshotFuture = HomeRepository(widget.client).loadSnapshot();
    unawaited(_loadImportedProjects());
    unawaited(_loadLocalMemories());
    unawaited(_loadSettingsPreferences());
    unawaited(_loadModelRuntimeSnapshot());
    unawaited(_loadLocalConfigSnapshot());
  }

  Future<void> _loadSettingsPreferences() async {
    try {
      final preferences = await widget.settingsStore.load();
      if (!mounted) {
        return;
      }
      setState(() {
        _localSettingsPreferences = preferences;
        _modelProvider = preferences.modelProvider;
        _requestedReasoningEffort = preferences.reasoningEffort;
        _disabledModelIds = {...preferences.disabledModelIds};
      });
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('loading local reasoning preferences'),
        ),
      );
    }
  }

  Future<void> _loadModelRuntimeSnapshot() async {
    try {
      final snapshot = await widget.client.loadModelRuntimeSnapshot();
      if (!mounted) {
        return;
      }
      setState(() {
        _modelRuntimeSnapshot = snapshot;
      });
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('loading local model runtime for prompt'),
        ),
      );
    }
  }

  Future<void> _loadLocalConfigSnapshot() async {
    try {
      final snapshot = await widget.localConfigDiscovery.discover();
      if (!mounted) {
        return;
      }
      setState(() {
        _localConfigSnapshot = snapshot;
      });
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('loading local provider adapter config'),
        ),
      );
    }
  }

  Future<void> _loadImportedProjects() async {
    try {
      final importedProjects =
          await widget.projectCatalogStore.loadWithPathStatus();
      if (!mounted || importedProjects.isEmpty) {
        return;
      }
      setState(() {
        _importedProjects = _mergeProjects(
          _importedProjects,
          importedProjects,
        );
      });
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('loading imported local project catalog'),
        ),
      );
    }
  }

  Future<void> _loadLocalMemories() async {
    try {
      final memories = await widget.localMemoryStore.load();
      if (!mounted) {
        return;
      }
      setState(() {
        _localMemories = memories;
      });
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('loading local memories'),
        ),
      );
    }
  }

  void _handleTaskIntent(HomeTaskIntent intent) {
    setState(() {
      _lastTaskIntent = intent;
    });
    final prompt = intent.prompt.length > 80
        ? '${intent.prompt.substring(0, 80)}...'
        : intent.prompt;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${intent.mode.label} task staged for ${intent.projectName}: $prompt',
            ),
            Text('${_reasoningEffortLabel(intent.reasoningEffort)} reasoning'),
          ],
        ),
      ),
    );
  }

  AiModelProfile? _selectedReasoningModel() {
    final snapshot = _modelRuntimeSnapshot;
    return snapshot == null ? null : _reasoningModel(snapshot);
  }

  LocalReasoningEffortResolution _reasoningResolution(
    AiModelProfile? selectedModel,
  ) {
    return LocalModelRoutePlanner.resolveReasoningEffort(
      selectedModel: selectedModel,
      requestedEffort: _requestedReasoningEffort,
    );
  }

  AiModelProfile? _reasoningModel(ModelRuntimeSnapshot snapshot) {
    final preferredModel = _modelById(snapshot, _modelProvider);
    if (preferredModel != null &&
        !_disabledModelIds.contains(preferredModel.id)) {
      return preferredModel;
    }
    final route = _activeRoute(snapshot);
    if (route == null) {
      return null;
    }
    return LocalModelRoutePlanner.plan(
      route: route,
      snapshot: snapshot,
      disabledModelIds: _disabledModelIds,
    ).selectedModel;
  }

  ProjectSummary? _selectedProject(HomeSnapshot snapshot) {
    if (snapshot.projects.isEmpty) {
      return null;
    }
    final selectedProjectId = _selectedProjectId;
    if (selectedProjectId == null) {
      return snapshot.projects.first;
    }
    for (final project in snapshot.projects) {
      if (project.id == selectedProjectId) {
        return project;
      }
    }
    return snapshot.projects.first;
  }

  void _handleProjectSelected(ProjectSummary project) {
    setState(() {
      _selectedProjectId = project.id;
    });
  }

  void _handleWorkflowSelected(RoleWorkflowProfile workflow) {
    setState(() {
      _selectedWorkflow = workflow;
    });
  }

  void _handleDestinationSelected(_HomeDestination destination) {
    setState(() {
      _selectedDestination = destination;
    });
  }

  Future<void> _handleRevealProjectPath(ProjectSummary project) async {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Local path'),
            Text(project.path),
          ],
        ),
      ),
    );
  }

  Future<void> _handleRelinkProject(ProjectSummary project) async {
    if (!_isCatalogManagedProject(project)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Only imported local projects can be relinked'),
        ),
      );
      return;
    }
    final replacement = await showDialog<ProjectSummary>(
      context: context,
      builder: (context) => _ProjectRelinkDialog(
        client: widget.client,
        currentPath: project.path,
      ),
    );
    if (replacement == null || !mounted) {
      return;
    }
    final resolvedReplacement =
        await widget.projectCatalogStore.resolveProjectPathStatus(
      ProjectSummary(
        id: project.id,
        name: replacement.name,
        path: replacement.path,
        status: replacement.status,
        pendingCount: project.pendingCount,
      ),
    );
    try {
      final projects = await widget.projectCatalogStore.relinkProject(
        project,
        resolvedReplacement,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _importedProjects = projects;
        _selectedProjectId = project.id;
        _selectedDestination = _HomeDestination.projects;
      });
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Relinked ${resolvedReplacement.name}')),
      );
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('relinking local project catalog entry'),
        ),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to relink local project')),
      );
    }
  }

  Future<void> _handleRemoveProjectFromCatalog(ProjectSummary project) async {
    if (!_isCatalogManagedProject(project)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Only imported local projects can be removed'),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove from Catalog'),
        content: Text(
          'Remove ${project.name} from the local project catalog? Files stay on disk.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            key: const Key('project-remove-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.remove_circle_outline),
            label: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      final projects = await widget.projectCatalogStore.removeById(project.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _importedProjects = projects;
        if (_selectedProjectId == project.id) {
          _selectedProjectId = null;
        }
        _selectedDestination = _HomeDestination.projects;
      });
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Removed ${project.name} from local catalog')),
      );
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('removing local project catalog entry'),
        ),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to remove local project from catalog'),
        ),
      );
    }
  }

  HomeSnapshot _effectiveSnapshot(HomeSnapshot snapshot) {
    final importedProjects = _importedProjects;
    if (importedProjects.isEmpty) {
      return snapshot;
    }
    final projects = [...snapshot.projects];
    for (final importedProject in importedProjects) {
      final existingIndex = projects.indexWhere(
        (project) => project.id == importedProject.id,
      );
      if (existingIndex >= 0) {
        projects[existingIndex] = importedProject;
      } else {
        projects.add(importedProject);
      }
    }
    return HomeSnapshot(
      projects: projects,
      conversations: snapshot.conversations,
      pendingActions: snapshot.pendingActions,
      roleWorkflows: snapshot.roleWorkflows,
    );
  }

  Future<void> _handleImportProject() async {
    final importedProject = await showDialog<ProjectSummary>(
      context: context,
      builder: (context) => _ProjectImportDialog(client: widget.client),
    );
    if (importedProject == null || !mounted) {
      return;
    }
    final nextImportedProjects = _mergeProjects(
      _importedProjects,
      [importedProject],
    );
    try {
      final persistedProjects = await widget.projectCatalogStore.load();
      await widget.projectCatalogStore.save(
        _mergeProjects(persistedProjects, nextImportedProjects),
      );
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('saving imported local project catalog'),
        ),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to save imported project catalog'),
        ),
      );
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _importedProjects = nextImportedProjects;
      _selectedProjectId = importedProject.id;
      _selectedDestination = _HomeDestination.projects;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Imported ${importedProject.name}')),
    );
  }

  Future<void> _handlePromoteMemory(
    ProjectSummary project,
    ConversationSummary conversation,
  ) async {
    final entry = LocalMemoryEntry.projectConversation(
      projectId: project.id,
      projectName: project.name,
      conversationId: conversation.id,
      conversationTitle: conversation.title,
    );
    try {
      final memories = await widget.localMemoryStore.promote(entry);
      if (!mounted) {
        return;
      }
      setState(() {
        _localMemories = memories;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Memory saved for ${project.name}')),
      );
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('saving local memory'),
        ),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to save local memory')),
      );
    }
  }

  Future<void> _handleEditMemory(
    LocalMemoryEntry memory,
    String content,
  ) async {
    try {
      final memories = await widget.localMemoryStore.updateContent(
        memory.id,
        content,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _localMemories = memories;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Memory updated for ${memory.projectName}')),
      );
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('updating local memory'),
        ),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to update local memory')),
      );
      rethrow;
    }
  }

  Future<void> _handleDeleteMemory(LocalMemoryEntry memory) async {
    try {
      final memories = await widget.localMemoryStore.deleteById(memory.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _localMemories = memories;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Memory deleted for ${memory.projectName}')),
      );
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('deleting local memory'),
        ),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to delete local memory')),
      );
    }
  }

  void _handleLocalApprovalDecisionChanged() {
    setState(() {
      _approvalDecisionRevision += 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<HomeSnapshot>(
          future: _snapshotFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: Text('Loading workspace...'));
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return const Center(child: Text('Unable to load workspace'));
            }
            final effectiveSnapshot = _effectiveSnapshot(snapshot.data!);
            final selectedModelProfile = _selectedReasoningModel();
            final reasoningResolution =
                _reasoningResolution(selectedModelProfile);
            return Padding(
              padding: const EdgeInsets.all(16),
              child: _HomeLayout(
                client: widget.client,
                settingsStore: widget.settingsStore,
                localConfigDiscovery: widget.localConfigDiscovery,
                localToolTrustStore: widget.localToolTrustStore,
                localApprovalDecisionStore: widget.localApprovalDecisionStore,
                localProviderExecutionAuditPackageStore:
                    widget.localProviderExecutionAuditPackageStore,
                approvalDecisionRevision: _approvalDecisionRevision,
                snapshot: effectiveSnapshot,
                localMemories: _localMemories,
                localConfigSnapshot: _localConfigSnapshot,
                localSettingsPreferences: _localSettingsPreferences,
                selectedModelProfile: selectedModelProfile,
                selectedProject: _selectedProject(effectiveSnapshot),
                selectedWorkflow: _selectedWorkflow,
                selectedDestination: _selectedDestination,
                lastTaskIntent: _lastTaskIntent,
                reasoningResolution: reasoningResolution,
                onDestinationSelected: _handleDestinationSelected,
                onProjectSelected: _handleProjectSelected,
                onWorkflowSelected: _handleWorkflowSelected,
                onImportProject: _handleImportProject,
                onRevealProjectPath: _handleRevealProjectPath,
                onRelinkProject: _handleRelinkProject,
                onRemoveProjectFromCatalog: _handleRemoveProjectFromCatalog,
                onPromoteMemory: _handlePromoteMemory,
                onEditMemory: _handleEditMemory,
                onDeleteMemory: _handleDeleteMemory,
                onLocalApprovalDecisionChanged:
                    _handleLocalApprovalDecisionChanged,
                onReasoningEffortChanged: (value) {
                  setState(() {
                    _requestedReasoningEffort = value;
                  });
                },
                onSubmit: _handleTaskIntent,
              ),
            );
          },
        ),
      ),
    );
  }
}

List<ProjectSummary> _mergeProjects(
  List<ProjectSummary> existingProjects,
  List<ProjectSummary> incomingProjects,
) {
  final projects = [...existingProjects];
  for (final incomingProject in incomingProjects) {
    final existingIndex = projects.indexWhere(
      (project) => project.id == incomingProject.id,
    );
    if (existingIndex >= 0) {
      projects[existingIndex] = incomingProject;
    } else {
      projects.add(incomingProject);
    }
  }
  return projects;
}

bool _isCatalogManagedProject(ProjectSummary project) {
  return project.status == 'imported' ||
      project.status == LocalProjectCatalogStore.statusAvailable ||
      project.status == LocalProjectCatalogStore.statusMissing ||
      project.status == LocalProjectCatalogStore.statusMoved ||
      project.status == LocalProjectCatalogStore.statusUnavailable;
}

AiModelRoutePlan? _activeRoute(ModelRuntimeSnapshot snapshot) {
  for (final route in snapshot.routes) {
    if (route.id == snapshot.activeRouteId) {
      return route;
    }
  }
  return snapshot.routes.isEmpty ? null : snapshot.routes.first;
}

AiModelProfile? _modelById(ModelRuntimeSnapshot snapshot, String id) {
  for (final model in snapshot.models) {
    if (model.id == id) {
      return model;
    }
  }
  return null;
}

String _reasoningEffortLabel(String effort) {
  return switch (effort) {
    'low' => 'Quick',
    'high' => 'Deep',
    _ => 'Balanced',
  };
}

class _ProjectImportDialog extends StatefulWidget {
  const _ProjectImportDialog({required this.client});

  final NativeDesktopClient client;

  @override
  State<_ProjectImportDialog> createState() => _ProjectImportDialogState();
}

class _ProjectImportDialogState extends State<_ProjectImportDialog> {
  late final TextEditingController _pathController;
  bool _isImporting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _pathController = TextEditingController();
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final path = _pathController.text.trim();
    if (path.isEmpty) {
      setState(() {
        _errorText = 'Enter a local project path.';
      });
      return;
    }
    setState(() {
      _isImporting = true;
      _errorText = null;
    });
    try {
      final project = await widget.client.importProject(path);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(project);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isImporting = false;
        _errorText = _projectImportErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Import Local Project'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Reference an existing local workspace directory. Desktop keeps this import local and read-only until an action is explicitly approved.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('project-import-path-input'),
              controller: _pathController,
              enabled: !_isImporting,
              textInputAction: TextInputAction.go,
              decoration: InputDecoration(
                labelText: 'Local project path',
                hintText: '/Users/name/projects/service',
                errorText: _errorText,
              ),
              onSubmitted: (_) {
                if (!_isImporting) {
                  _submit();
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          key: const Key('project-import-submit'),
          onPressed: _isImporting ? null : _submit,
          icon: _isImporting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.folder_open_outlined),
          label: Text(_isImporting ? 'Importing' : 'Import'),
        ),
      ],
    );
  }
}

class _ProjectRelinkDialog extends StatefulWidget {
  const _ProjectRelinkDialog({
    required this.client,
    required this.currentPath,
  });

  final NativeDesktopClient client;
  final String currentPath;

  @override
  State<_ProjectRelinkDialog> createState() => _ProjectRelinkDialogState();
}

class _ProjectRelinkDialogState extends State<_ProjectRelinkDialog> {
  late final TextEditingController _pathController;
  bool _isRelinking = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _pathController = TextEditingController();
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final path = _pathController.text.trim();
    if (path.isEmpty) {
      setState(() {
        _errorText = 'Enter a local project path.';
      });
      return;
    }
    setState(() {
      _isRelinking = true;
      _errorText = null;
    });
    try {
      final project = await widget.client.importProject(path);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(project);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isRelinking = false;
        _errorText = _projectImportErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Relink Local Project'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Bind this catalog entry to a new local directory. Desktop keeps the same project identity and only updates the local path.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            ),
            const SizedBox(height: 8),
            Text(
              widget.currentPath,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 11),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('project-relink-path-input'),
              controller: _pathController,
              enabled: !_isRelinking,
              textInputAction: TextInputAction.go,
              decoration: InputDecoration(
                labelText: 'New local project path',
                hintText: '/Users/name/projects/service',
                errorText: _errorText,
              ),
              onSubmitted: (_) {
                if (!_isRelinking) {
                  _submit();
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isRelinking ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          key: const Key('project-relink-submit'),
          onPressed: _isRelinking ? null : _submit,
          icon: _isRelinking
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.link_outlined),
          label: Text(_isRelinking ? 'Relinking' : 'Relink'),
        ),
      ],
    );
  }
}

String _projectImportErrorMessage(Object error) {
  final message = error.toString();
  if (message.contains('project path must be a directory')) {
    return 'Project path must be an existing directory.';
  }
  if (message.contains('project path is required')) {
    return 'Enter a local project path.';
  }
  if (message.contains('No such file') ||
      message.contains('cannot find') ||
      message.contains('does not exist')) {
    return 'Project path was not found.';
  }
  return 'Unable to import local project.';
}

class _HomeLayout extends StatelessWidget {
  const _HomeLayout({
    required this.snapshot,
    required this.localMemories,
    required this.localConfigSnapshot,
    required this.localSettingsPreferences,
    required this.selectedModelProfile,
    required this.client,
    required this.settingsStore,
    required this.localConfigDiscovery,
    required this.localToolTrustStore,
    required this.localApprovalDecisionStore,
    required this.localProviderExecutionAuditPackageStore,
    required this.approvalDecisionRevision,
    required this.selectedProject,
    required this.selectedWorkflow,
    required this.selectedDestination,
    required this.lastTaskIntent,
    required this.reasoningResolution,
    required this.onDestinationSelected,
    required this.onProjectSelected,
    required this.onWorkflowSelected,
    required this.onImportProject,
    required this.onRevealProjectPath,
    required this.onRelinkProject,
    required this.onRemoveProjectFromCatalog,
    required this.onPromoteMemory,
    required this.onEditMemory,
    required this.onDeleteMemory,
    required this.onLocalApprovalDecisionChanged,
    required this.onReasoningEffortChanged,
    required this.onSubmit,
  });

  final HomeSnapshot snapshot;
  final List<LocalMemoryEntry> localMemories;
  final LocalConfigDiscoverySnapshot? localConfigSnapshot;
  final LocalSettingsPreferences localSettingsPreferences;
  final AiModelProfile? selectedModelProfile;
  final NativeDesktopClient client;
  final LocalSettingsStore settingsStore;
  final LocalConfigDiscovery localConfigDiscovery;
  final LocalToolTrustStore localToolTrustStore;
  final LocalApprovalDecisionStore localApprovalDecisionStore;
  final LocalProviderExecutionAuditPackageStore
      localProviderExecutionAuditPackageStore;
  final int approvalDecisionRevision;
  final ProjectSummary? selectedProject;
  final RoleWorkflowProfile? selectedWorkflow;
  final _HomeDestination selectedDestination;
  final HomeTaskIntent? lastTaskIntent;
  final LocalReasoningEffortResolution reasoningResolution;
  final ValueChanged<_HomeDestination> onDestinationSelected;
  final ValueChanged<ProjectSummary> onProjectSelected;
  final ValueChanged<RoleWorkflowProfile> onWorkflowSelected;
  final VoidCallback onImportProject;
  final ValueChanged<ProjectSummary> onRevealProjectPath;
  final ValueChanged<ProjectSummary> onRelinkProject;
  final ValueChanged<ProjectSummary> onRemoveProjectFromCatalog;
  final Future<void> Function(ProjectSummary, ConversationSummary)
      onPromoteMemory;
  final Future<void> Function(LocalMemoryEntry, String) onEditMemory;
  final Future<void> Function(LocalMemoryEntry) onDeleteMemory;
  final VoidCallback onLocalApprovalDecisionChanged;
  final ValueChanged<String> onReasoningEffortChanged;
  final ValueChanged<HomeTaskIntent> onSubmit;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= _desktopLayoutBreakpoint;
        final isSettings = selectedDestination == _HomeDestination.settings;
        final selectedConversation = selectedProject == null
            ? null
            : _conversationForSelectedProject(snapshot, selectedProject!);
        final mainContent = KeyedSubtree(
          key: ValueKey(
            'workspace-${selectedDestination.name}-$approvalDecisionRevision',
          ),
          child: _DestinationWorkspace(
            client: client,
            settingsStore: settingsStore,
            localConfigDiscovery: localConfigDiscovery,
            localToolTrustStore: localToolTrustStore,
            localApprovalDecisionStore: localApprovalDecisionStore,
            localProviderExecutionAuditPackageStore:
                localProviderExecutionAuditPackageStore,
            snapshot: snapshot,
            localMemories: localMemories,
            localConfigSnapshot: localConfigSnapshot,
            localSettingsPreferences: localSettingsPreferences,
            selectedModelProfile: selectedModelProfile,
            selectedProject: selectedProject,
            selectedWorkflow: selectedWorkflow,
            selectedDestination: selectedDestination,
            lastTaskIntent: lastTaskIntent,
            reasoningResolution: reasoningResolution,
            onProjectSelected: onProjectSelected,
            onWorkflowSelected: onWorkflowSelected,
            onRevealProjectPath: onRevealProjectPath,
            onRelinkProject: onRelinkProject,
            onRemoveProjectFromCatalog: onRemoveProjectFromCatalog,
            onPromoteMemory: onPromoteMemory,
            onEditMemory: onEditMemory,
            onDeleteMemory: onDeleteMemory,
            onReasoningEffortChanged: onReasoningEffortChanged,
            onSubmit: onSubmit,
          ),
        );
        final rightRail = isSettings
            ? SettingsStatusRail(
                selectedProject: selectedProject,
                runtimeMode: client.runtimeMode,
              )
            : _RightRail(
                key: ValueKey(
                  'right-rail-${lastTaskIntent?.prompt ?? 'empty'}-$approvalDecisionRevision',
                ),
                snapshot: snapshot,
                client: client,
                localMemories: localMemories,
                localConfigSnapshot: localConfigSnapshot,
                selectedModelProfile: selectedModelProfile,
                lastTaskIntent: lastTaskIntent,
                reasoningResolution: reasoningResolution,
                localConfigDiscovery: localConfigDiscovery,
                localToolTrustStore: localToolTrustStore,
                localApprovalDecisionStore: localApprovalDecisionStore,
                onDecisionRecorded: onLocalApprovalDecisionChanged,
                selectedProject: selectedProject,
                selectedConversation: selectedConversation,
              );

        if (!isWide) {
          return SingleChildScrollView(
            child: Column(
              children: [
                _CommandHeader(
                  destination: selectedDestination,
                  onImportProject: onImportProject,
                ),
                const SizedBox(height: 12),
                _CompactDestinationBar(
                  selectedDestination: selectedDestination,
                  onDestinationSelected: onDestinationSelected,
                ),
                const SizedBox(height: 14),
                mainContent,
                const SizedBox(height: 18),
                if (!isSettings) ...[
                  _SectionPanel(
                    title: 'Recent Projects',
                    child: ProjectList(
                      projects: snapshot.projects,
                      selectedProjectId: selectedProject?.id,
                      onProjectSelected: onProjectSelected,
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                rightRail,
              ],
            ),
          );
        }

        final compactDesktop = constraints.maxWidth < 1240;
        final leftRailWidth = compactDesktop ? 232.0 : 248.0;
        final rightRailWidth = compactDesktop ? 296.0 : 320.0;
        final columnGap = compactDesktop ? 14.0 : 18.0;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: leftRailWidth,
              child: _WorkspaceRail(
                snapshot: snapshot,
                selectedProject: selectedProject,
                selectedDestination: selectedDestination,
                onDestinationSelected: onDestinationSelected,
                onProjectSelected: onProjectSelected,
              ),
            ),
            SizedBox(width: columnGap),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _CommandHeader(
                      destination: selectedDestination,
                      onImportProject: onImportProject,
                    ),
                    const SizedBox(height: 14),
                    mainContent,
                  ],
                ),
              ),
            ),
            SizedBox(width: columnGap),
            SizedBox(
              width: rightRailWidth,
              child: rightRail,
            ),
          ],
        );
      },
    );
  }
}

class _WorkspaceRail extends StatelessWidget {
  const _WorkspaceRail({
    required this.snapshot,
    required this.selectedProject,
    required this.selectedDestination,
    required this.onDestinationSelected,
    required this.onProjectSelected,
  });

  final HomeSnapshot snapshot;
  final ProjectSummary? selectedProject;
  final _HomeDestination selectedDestination;
  final ValueChanged<_HomeDestination> onDestinationSelected;
  final ValueChanged<ProjectSummary> onProjectSelected;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: _BrandBlock(),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(10),
            child: _NavigationList(
              selectedDestination: selectedDestination,
              onDestinationSelected: onDestinationSelected,
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionTitle('Recent Projects'),
                  const SizedBox(height: 10),
                  ProjectList(
                    projects: snapshot.projects,
                    selectedProjectId: selectedProject?.id,
                    onProjectSelected: onProjectSelected,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandBlock extends StatelessWidget {
  const _BrandBlock();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SchemaPlexAI Desktop',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w900,
            color: Color(0xFF142033),
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Local AI engineering workspace',
          style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
        ),
      ],
    );
  }
}

class _NavigationList extends StatelessWidget {
  const _NavigationList({
    required this.selectedDestination,
    required this.onDestinationSelected,
  });

  final _HomeDestination selectedDestination;
  final ValueChanged<_HomeDestination> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _RailDestination(
          icon: Icons.auto_awesome_outlined,
          label: 'Command Center',
          selected: selectedDestination == _HomeDestination.commandCenter,
          key: const Key('home-destination-command-center'),
          onTap: () => onDestinationSelected(_HomeDestination.commandCenter),
        ),
        _RailDestination(
          icon: Icons.folder_open_outlined,
          label: 'Projects',
          selected: selectedDestination == _HomeDestination.projects,
          key: const Key('home-destination-projects'),
          onTap: () => onDestinationSelected(_HomeDestination.projects),
        ),
        _RailDestination(
          icon: Icons.description_outlined,
          label: 'Specs',
          selected: selectedDestination == _HomeDestination.specs,
          key: const Key('home-destination-specs'),
          onTap: () => onDestinationSelected(_HomeDestination.specs),
        ),
        _RailDestination(
          icon: Icons.storage_outlined,
          label: 'Database',
          selected: selectedDestination == _HomeDestination.database,
          key: const Key('home-destination-database'),
          onTap: () => onDestinationSelected(_HomeDestination.database),
        ),
        _RailDestination(
          icon: Icons.science_outlined,
          label: 'Test Runs',
          selected: selectedDestination == _HomeDestination.testRuns,
          key: const Key('home-destination-test-runs'),
          onTap: () => onDestinationSelected(_HomeDestination.testRuns),
        ),
        _RailDestination(
          icon: Icons.settings_outlined,
          label: 'Settings',
          selected: selectedDestination == _HomeDestination.settings,
          onTap: () => onDestinationSelected(_HomeDestination.settings),
        ),
      ],
    );
  }
}

class _RailDestination extends StatelessWidget {
  const _RailDestination({
    super.key,
    required this.icon,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final contentColor =
        selected ? colorScheme.primary : const Color(0xFF142033);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? colorScheme.primaryContainer.withAlpha(100) : null,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Icon(icon, size: 18, color: contentColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: contentColor,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommandHeader extends StatelessWidget {
  const _CommandHeader({
    required this.destination,
    required this.onImportProject,
  });

  final _HomeDestination destination;
  final VoidCallback onImportProject;

  @override
  Widget build(BuildContext context) {
    final title = switch (destination) {
      _HomeDestination.commandCenter => 'Command Center',
      _HomeDestination.projects => 'Projects',
      _HomeDestination.specs => 'Specs',
      _HomeDestination.database => 'Database',
      _HomeDestination.testRuns => 'Test Runs',
      _HomeDestination.settings => 'Settings',
    };
    final subtitle = switch (destination) {
      _HomeDestination.commandCenter =>
        'Start from a project, then move through spec, database, and tests.',
      _HomeDestination.projects =>
        'Review local workspaces, conversations, and pending approvals.',
      _HomeDestination.specs =>
        'Draft and review project-scoped specs with local approval gates.',
      _HomeDestination.database =>
        'Inspect schema context and safe Text2SQL drafts before execution.',
      _HomeDestination.testRuns =>
        'Plan approved test commands and review captured quality signals.',
      _HomeDestination.settings =>
        'Tune model runtime, safety gates, indexing, and local data.',
    };
    final secondaryAction = switch (destination) {
      _HomeDestination.commandCenter => const _HeaderAction(
          icon: Icons.add_to_drive_outlined,
          label: 'Import',
          message: 'Import a local read-only workspace.',
          kind: _HeaderActionKind.importProject,
          buttonKey: Key('home-import-project'),
        ),
      _HomeDestination.projects => const _HeaderAction(
          icon: Icons.folder_open_outlined,
          label: 'Open',
          message: 'Select a local workspace from the project list.',
        ),
      _HomeDestination.specs => const _HeaderAction(
          icon: Icons.rule_folder_outlined,
          label: 'Review',
          message: 'Spec review gates stay local until explicitly approved.',
        ),
      _HomeDestination.database => const _HeaderAction(
          icon: Icons.security_outlined,
          label: 'Risk Gate',
          message: 'Write SQL remains blocked in the local desktop policy.',
        ),
      _HomeDestination.testRuns => const _HeaderAction(
          icon: Icons.fact_check_outlined,
          label: 'Quality Gate',
          message: 'Test commands require approval before shell execution.',
        ),
      _HomeDestination.settings => const _HeaderAction(
          icon: Icons.health_and_safety_outlined,
          label: 'Check Toolchain',
          message:
              'Toolchain checks run from the local desktop diagnostics path.',
        ),
    };
    final primaryAction = switch (destination) {
      _HomeDestination.commandCenter => const _HeaderAction(
          icon: Icons.add_task_outlined,
          label: 'New Task',
          message: 'Use the task composer below to stage the first local task.',
        ),
      _HomeDestination.projects => const _HeaderAction(
          icon: Icons.add_to_drive_outlined,
          label: 'Import',
          message: 'Project import will add a local read-only workspace.',
          kind: _HeaderActionKind.importProject,
          buttonKey: Key('home-import-project'),
        ),
      _HomeDestination.specs => const _HeaderAction(
          icon: Icons.note_add_outlined,
          label: 'New Spec',
          message: 'Create specs from the Product Manager workflow.',
        ),
      _HomeDestination.database => const _HeaderAction(
          icon: Icons.search_outlined,
          label: 'Text2SQL',
          message: 'Use the Data Engineer workflow to draft safe SQL.',
        ),
      _HomeDestination.testRuns => const _HeaderAction(
          icon: Icons.playlist_add_check_outlined,
          label: 'Plan Test',
          message: 'Use the QA workflow to prepare an approved test run.',
        ),
      _HomeDestination.settings => const _HeaderAction(
          icon: Icons.restart_alt_outlined,
          label: 'Reset',
          message: 'Settings reset will restore local runtime defaults.',
        ),
    };
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 10,
      children: [
        SizedBox(
          width: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'SchemaPlexAI Desktop',
                style: TextStyle(
                  color: Color(0xFF2457D6),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF142033),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              key: secondaryAction.buttonKey,
              onPressed: () => _showHeaderAction(context, secondaryAction),
              icon: Icon(secondaryAction.icon),
              label: Text(secondaryAction.label),
            ),
            FilledButton.icon(
              key: primaryAction.buttonKey,
              onPressed: () => _showHeaderAction(context, primaryAction),
              icon: Icon(primaryAction.icon),
              label: Text(primaryAction.label),
            ),
          ],
        ),
      ],
    );
  }

  void _showHeaderAction(BuildContext context, _HeaderAction action) {
    if (action.kind == _HeaderActionKind.importProject) {
      onImportProject();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(action.message)),
    );
  }
}

enum _HeaderActionKind { message, importProject }

class _HeaderAction {
  const _HeaderAction({
    required this.icon,
    required this.label,
    required this.message,
    this.kind = _HeaderActionKind.message,
    this.buttonKey,
  });

  final IconData icon;
  final String label;
  final String message;
  final _HeaderActionKind kind;
  final Key? buttonKey;
}

class _CompactDestinationBar extends StatelessWidget {
  const _CompactDestinationBar({
    required this.selectedDestination,
    required this.onDestinationSelected,
  });

  final _HomeDestination selectedDestination;
  final ValueChanged<_HomeDestination> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _CompactDestinationButton(
            key: const Key('home-destination-command-center'),
            icon: Icons.auto_awesome_outlined,
            label: 'Command',
            selected: selectedDestination == _HomeDestination.commandCenter,
            onTap: () => onDestinationSelected(_HomeDestination.commandCenter),
          ),
          _CompactDestinationButton(
            key: const Key('home-destination-projects'),
            icon: Icons.folder_open_outlined,
            label: 'Projects',
            selected: selectedDestination == _HomeDestination.projects,
            onTap: () => onDestinationSelected(_HomeDestination.projects),
          ),
          _CompactDestinationButton(
            key: const Key('home-destination-specs'),
            icon: Icons.description_outlined,
            label: 'Specs',
            selected: selectedDestination == _HomeDestination.specs,
            onTap: () => onDestinationSelected(_HomeDestination.specs),
          ),
          _CompactDestinationButton(
            key: const Key('home-destination-database'),
            icon: Icons.storage_outlined,
            label: 'Database',
            selected: selectedDestination == _HomeDestination.database,
            onTap: () => onDestinationSelected(_HomeDestination.database),
          ),
          _CompactDestinationButton(
            key: const Key('home-destination-test-runs'),
            icon: Icons.science_outlined,
            label: 'Tests',
            selected: selectedDestination == _HomeDestination.testRuns,
            onTap: () => onDestinationSelected(_HomeDestination.testRuns),
          ),
          _CompactDestinationButton(
            key: const Key('home-destination-settings'),
            icon: Icons.settings_outlined,
            label: 'Settings',
            selected: selectedDestination == _HomeDestination.settings,
            onTap: () => onDestinationSelected(_HomeDestination.settings),
          ),
        ],
      ),
    );
  }
}

class _CompactDestinationButton extends StatelessWidget {
  const _CompactDestinationButton({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final button = selected
        ? FilledButton.icon(
            onPressed: onTap,
            icon: Icon(icon),
            label: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onTap,
            icon: Icon(icon),
            label: Text(label),
          );
    return SizedBox(height: 36, child: button);
  }
}

class _DestinationWorkspace extends StatelessWidget {
  const _DestinationWorkspace({
    required this.client,
    required this.settingsStore,
    required this.localConfigDiscovery,
    required this.localToolTrustStore,
    required this.localApprovalDecisionStore,
    required this.localProviderExecutionAuditPackageStore,
    required this.snapshot,
    required this.localMemories,
    required this.localConfigSnapshot,
    required this.localSettingsPreferences,
    required this.selectedModelProfile,
    required this.selectedProject,
    required this.selectedWorkflow,
    required this.selectedDestination,
    required this.lastTaskIntent,
    required this.reasoningResolution,
    required this.onProjectSelected,
    required this.onWorkflowSelected,
    required this.onRevealProjectPath,
    required this.onRelinkProject,
    required this.onRemoveProjectFromCatalog,
    required this.onPromoteMemory,
    required this.onEditMemory,
    required this.onDeleteMemory,
    required this.onReasoningEffortChanged,
    required this.onSubmit,
  });

  final NativeDesktopClient client;
  final LocalSettingsStore settingsStore;
  final LocalConfigDiscovery localConfigDiscovery;
  final LocalToolTrustStore localToolTrustStore;
  final LocalApprovalDecisionStore localApprovalDecisionStore;
  final LocalProviderExecutionAuditPackageStore
      localProviderExecutionAuditPackageStore;
  final HomeSnapshot snapshot;
  final List<LocalMemoryEntry> localMemories;
  final LocalConfigDiscoverySnapshot? localConfigSnapshot;
  final LocalSettingsPreferences localSettingsPreferences;
  final AiModelProfile? selectedModelProfile;
  final ProjectSummary? selectedProject;
  final RoleWorkflowProfile? selectedWorkflow;
  final _HomeDestination selectedDestination;
  final HomeTaskIntent? lastTaskIntent;
  final LocalReasoningEffortResolution reasoningResolution;
  final ValueChanged<ProjectSummary> onProjectSelected;
  final ValueChanged<RoleWorkflowProfile> onWorkflowSelected;
  final ValueChanged<ProjectSummary> onRevealProjectPath;
  final ValueChanged<ProjectSummary> onRelinkProject;
  final ValueChanged<ProjectSummary> onRemoveProjectFromCatalog;
  final Future<void> Function(ProjectSummary, ConversationSummary)
      onPromoteMemory;
  final Future<void> Function(LocalMemoryEntry, String) onEditMemory;
  final Future<void> Function(LocalMemoryEntry) onDeleteMemory;
  final ValueChanged<String> onReasoningEffortChanged;
  final ValueChanged<HomeTaskIntent> onSubmit;

  @override
  Widget build(BuildContext context) {
    final project = selectedProject;
    final conversation = project == null
        ? null
        : _conversationForSelectedProject(snapshot, project);

    return switch (selectedDestination) {
      _HomeDestination.commandCenter => _CommandCenter(
          client: client,
          localApprovalDecisionStore: localApprovalDecisionStore,
          localProviderExecutionAuditPackageStore:
              localProviderExecutionAuditPackageStore,
          snapshot: snapshot,
          localMemories: localMemories,
          localConfigSnapshot: localConfigSnapshot,
          localSettingsPreferences: localSettingsPreferences,
          selectedModelProfile: selectedModelProfile,
          selectedProject: project,
          selectedWorkflow: selectedWorkflow,
          lastTaskIntent: lastTaskIntent,
          reasoningResolution: reasoningResolution,
          onWorkflowSelected: onWorkflowSelected,
          onReasoningEffortChanged: onReasoningEffortChanged,
          onSubmit: onSubmit,
        ),
      _HomeDestination.projects => _ProjectWorkspace(
          snapshot: snapshot,
          selectedProject: project,
          selectedConversation: conversation,
          memories: project == null
              ? const <LocalMemoryEntry>[]
              : localMemories
                  .where((memory) => memory.projectId == project.id)
                  .toList(growable: false),
          onProjectSelected: onProjectSelected,
          onRevealProjectPath: onRevealProjectPath,
          onRelinkProject: onRelinkProject,
          onRemoveProjectFromCatalog: onRemoveProjectFromCatalog,
          onPromoteMemory: onPromoteMemory,
          onEditMemory: onEditMemory,
          onDeleteMemory: onDeleteMemory,
        ),
      _HomeDestination.specs => project == null || conversation == null
          ? const _NoProjectWorkspace(title: 'Spec Workbench')
          : _SpecWorkflowWorkbench(
              client: client,
              selectedProject: project,
              conversation: conversation,
            ),
      _HomeDestination.database => project == null || conversation == null
          ? const _NoProjectWorkspace(title: 'Data Workbench')
          : _DataWorkflowWorkbench(
              client: client,
              selectedProject: project,
              conversation: conversation,
            ),
      _HomeDestination.testRuns => project == null || conversation == null
          ? const _NoProjectWorkspace(title: 'QA Workbench')
          : _QaWorkflowWorkbench(
              client: client,
              localApprovalDecisionStore: localApprovalDecisionStore,
              selectedProject: project,
              conversation: conversation,
            ),
      _HomeDestination.settings => SettingsScreen(
          client: client,
          settingsStore: settingsStore,
          localConfigDiscovery: localConfigDiscovery,
          localToolTrustStore: localToolTrustStore,
          selectedProject: project,
        ),
    };
  }
}

ConversationSummary _conversationForSelectedProject(
    HomeSnapshot snapshot, ProjectSummary project) {
  for (final conversation in snapshot.conversations) {
    if (conversation.projectName == project.name) {
      return conversation;
    }
  }
  return snapshot.conversations.isNotEmpty
      ? snapshot.conversations.first
      : ConversationSummary(
          id: 'conversation_empty',
          title: 'New local task',
          projectName: project.name,
          updatedAt: '',
        );
}

class _NoProjectWorkspace extends StatelessWidget {
  const _NoProjectWorkspace({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(title),
          const SizedBox(height: 8),
          const Text(
            'Select or import a project before opening this workspace.',
            style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _ProjectWorkspace extends StatelessWidget {
  const _ProjectWorkspace({
    required this.snapshot,
    required this.selectedProject,
    required this.selectedConversation,
    required this.memories,
    required this.onProjectSelected,
    required this.onRevealProjectPath,
    required this.onRelinkProject,
    required this.onRemoveProjectFromCatalog,
    required this.onPromoteMemory,
    required this.onEditMemory,
    required this.onDeleteMemory,
  });

  final HomeSnapshot snapshot;
  final ProjectSummary? selectedProject;
  final ConversationSummary? selectedConversation;
  final List<LocalMemoryEntry> memories;
  final ValueChanged<ProjectSummary> onProjectSelected;
  final ValueChanged<ProjectSummary> onRevealProjectPath;
  final ValueChanged<ProjectSummary> onRelinkProject;
  final ValueChanged<ProjectSummary> onRemoveProjectFromCatalog;
  final Future<void> Function(ProjectSummary, ConversationSummary)
      onPromoteMemory;
  final Future<void> Function(LocalMemoryEntry, String) onEditMemory;
  final Future<void> Function(LocalMemoryEntry) onDeleteMemory;

  @override
  Widget build(BuildContext context) {
    final project = selectedProject;
    final catalogManaged =
        project == null ? false : _isCatalogManagedProject(project);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Project Workspace'),
        const SizedBox(height: 10),
        _Panel(
          key: project == null
              ? null
              : Key('project-workspace-selected-${project.id}'),
          padding: const EdgeInsets.all(14),
          child: project == null
              ? const Text(
                  'No local project is available yet.',
                  style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primary
                                .withAlpha(20),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(
                            Icons.folder_open_outlined,
                            color: Theme.of(context).colorScheme.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                project.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF142033),
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                project.path,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF5D6B7D),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        _StatusPill(
                          label: project.status,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SizedBox(
                          width: 140,
                          child: _WorkflowMeta(
                            label: 'Pending actions',
                            value: '${project.pendingCount}',
                          ),
                        ),
                        SizedBox(
                          width: 180,
                          child: _WorkflowMeta(
                            label: 'Context source',
                            value: 'Local workspace',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _ProjectWorkspaceActions(
                      project: project,
                      catalogManaged: catalogManaged,
                      onRevealProjectPath: onRevealProjectPath,
                      onRelinkProject: onRelinkProject,
                      onRemoveProjectFromCatalog: onRemoveProjectFromCatalog,
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 18),
        _MetricStrip(snapshot: snapshot),
        const SizedBox(height: 18),
        _SectionPanel(
          title: 'Local Projects',
          child: ProjectList(
            projects: snapshot.projects,
            selectedProjectId: project?.id,
            onProjectSelected: onProjectSelected,
          ),
        ),
        const SizedBox(height: 18),
        if (project == null || selectedConversation == null)
          const _SectionPanel(
            title: 'Local Memory',
            child: Text(
              'Select a project before saving local memories.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            ),
          )
        else
          _ProjectMemoryPanel(
            project: project,
            conversation: selectedConversation!,
            memories: memories,
            onPromoteMemory: onPromoteMemory,
            onEditMemory: onEditMemory,
            onDeleteMemory: onDeleteMemory,
          ),
        const SizedBox(height: 18),
        _ActivityPanels(snapshot: snapshot),
      ],
    );
  }
}

class _ProjectWorkspaceActions extends StatelessWidget {
  const _ProjectWorkspaceActions({
    required this.project,
    required this.catalogManaged,
    required this.onRevealProjectPath,
    required this.onRelinkProject,
    required this.onRemoveProjectFromCatalog,
  });

  final ProjectSummary project;
  final bool catalogManaged;
  final ValueChanged<ProjectSummary> onRevealProjectPath;
  final ValueChanged<ProjectSummary> onRelinkProject;
  final ValueChanged<ProjectSummary> onRemoveProjectFromCatalog;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          key: const Key('project-reveal-path'),
          onPressed: () => onRevealProjectPath(project),
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Reveal Path'),
        ),
        OutlinedButton.icon(
          key: const Key('project-relink'),
          onPressed: catalogManaged ? () => onRelinkProject(project) : null,
          icon: const Icon(Icons.link_outlined),
          label: const Text('Relink'),
        ),
        OutlinedButton.icon(
          key: const Key('project-remove-from-catalog'),
          onPressed:
              catalogManaged ? () => onRemoveProjectFromCatalog(project) : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: errorColor,
            side: BorderSide(color: errorColor.withAlpha(150)),
          ),
          icon: const Icon(Icons.remove_circle_outline),
          label: const Text('Remove from Catalog'),
        ),
      ],
    );
  }
}

class _ProjectMemoryPanel extends StatefulWidget {
  const _ProjectMemoryPanel({
    required this.project,
    required this.conversation,
    required this.memories,
    required this.onPromoteMemory,
    required this.onEditMemory,
    required this.onDeleteMemory,
  });

  final ProjectSummary project;
  final ConversationSummary conversation;
  final List<LocalMemoryEntry> memories;
  final Future<void> Function(ProjectSummary, ConversationSummary)
      onPromoteMemory;
  final Future<void> Function(LocalMemoryEntry, String) onEditMemory;
  final Future<void> Function(LocalMemoryEntry) onDeleteMemory;

  @override
  State<_ProjectMemoryPanel> createState() => _ProjectMemoryPanelState();
}

class _ProjectMemoryPanelState extends State<_ProjectMemoryPanel> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final filteredMemories = _filterLocalMemories(widget.memories, _query);
    final preview = buildLocalMemoryInjectionPreview(
      projectId: widget.project.id,
      conversationId: widget.conversation.id,
      memories: widget.memories,
    );
    return _SectionPanel(
      title: 'Local Memory',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Manual promotion only',
                      style: TextStyle(
                        color: Color(0xFF142033),
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Visible conversation summary',
                      style: TextStyle(
                        color: Color(0xFF5D6B7D),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.conversation.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF5D6B7D),
                        fontSize: 12,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                key: const Key('project-memory-promote'),
                onPressed: () => unawaited(
                  widget.onPromoteMemory(widget.project, widget.conversation),
                ),
                icon: const Icon(Icons.push_pin_outlined, size: 16),
                label: const Text('Promote Current Summary'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _MemoryContextPreview(preview: preview),
          const SizedBox(height: 12),
          if (widget.memories.isEmpty)
            const Text(
              'No local memories saved for this project yet.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            )
          else ...[
            TextField(
              key: const Key('project-memory-search'),
              onChanged: (value) {
                setState(() {
                  _query = value;
                });
              },
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 18),
                labelText: 'Search local memories',
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Search is local only',
              style: TextStyle(
                color: Color(0xFF6D7C8F),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            if (filteredMemories.isEmpty)
              const Text(
                'No local memories match this search.',
                style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
              )
            else
              for (final memory in filteredMemories) ...[
                _ProjectMemoryRow(
                  memory: memory,
                  onEditMemory: widget.onEditMemory,
                  onDeleteMemory: widget.onDeleteMemory,
                ),
                if (memory != filteredMemories.last) const SizedBox(height: 9),
              ],
          ],
        ],
      ),
    );
  }
}

class _MemoryContextPreview extends StatelessWidget {
  const _MemoryContextPreview({required this.preview});

  final LocalMemoryInjectionPreview preview;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Memory Context Preview',
          style: TextStyle(
            color: Color(0xFF142033),
            fontSize: 13,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 3),
        const Text(
          'Attribution preview only',
          style: TextStyle(
            color: Color(0xFF5D6B7D),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _memoryReferenceCountText(preview.includedMemories.length),
          style: const TextStyle(
            color: Color(0xFF142033),
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (preview.includedMemories.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final memory in preview.includedMemories) ...[
            _MemoryContextPreviewRow(memory: memory),
            if (memory != preview.includedMemories.last)
              const SizedBox(height: 7),
          ],
        ],
        if (preview.excludedCount > 0) ...[
          const SizedBox(height: 8),
          Text(
            'Excluded ${preview.excludedCount} local memories',
            style: const TextStyle(
              color: Color(0xFF6D7C8F),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: 6),
        const Text(
          'No prompt is sent in P2 preview mode.',
          style: TextStyle(
            color: Color(0xFF6D7C8F),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _MemoryContextPreviewRow extends StatelessWidget {
  const _MemoryContextPreviewRow({required this.memory});

  final LocalMemoryInjectionCandidate memory;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.format_quote_outlined,
          size: 16,
          color: Color(0xFF0F8F7F),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                memory.content,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF142033),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                memory.reason,
                style: const TextStyle(
                  color: Color(0xFF0F766E),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProjectMemoryRow extends StatelessWidget {
  const _ProjectMemoryRow({
    required this.memory,
    required this.onEditMemory,
    required this.onDeleteMemory,
  });

  final LocalMemoryEntry memory;
  final Future<void> Function(LocalMemoryEntry, String) onEditMemory;
  final Future<void> Function(LocalMemoryEntry) onDeleteMemory;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(top: 6),
          decoration: const BoxDecoration(
            color: Color(0xFF0F8F7F),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                memory.content,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF142033),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${memory.kind} · ${memory.scope} · ${memory.createdAt}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF6D7C8F),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          key: Key('project-memory-edit-${memory.id}'),
          tooltip: 'Edit local memory',
          onPressed: () => unawaited(
            _showEditMemoryDialog(
              context: context,
              memory: memory,
              onEditMemory: onEditMemory,
            ),
          ),
          icon: const Icon(Icons.edit_outlined, size: 18),
        ),
        IconButton(
          key: Key('project-memory-delete-${memory.id}'),
          tooltip: 'Delete local memory',
          color: Theme.of(context).colorScheme.error,
          onPressed: () => unawaited(
            _showDeleteMemoryDialog(
              context: context,
              memory: memory,
              onDeleteMemory: onDeleteMemory,
            ),
          ),
          icon: const Icon(Icons.delete_outline, size: 18),
        ),
      ],
    );
  }
}

List<LocalMemoryEntry> _filterLocalMemories(
  List<LocalMemoryEntry> memories,
  String query,
) {
  final normalizedQuery = query.trim().toLowerCase();
  if (normalizedQuery.isEmpty) {
    return memories;
  }
  return memories
      .where((memory) => _localMemorySearchText(memory).contains(
            normalizedQuery,
          ))
      .toList(growable: false);
}

String _localMemorySearchText(LocalMemoryEntry memory) {
  return [
    memory.content,
    memory.kind,
    memory.scope,
    memory.status,
    memory.sourceType,
    memory.sensitivity,
  ].join(' ').toLowerCase();
}

String _memoryReferenceCountText(int count) {
  return 'Would reference $count local ${count == 1 ? 'memory' : 'memories'}';
}

Future<void> _showEditMemoryDialog({
  required BuildContext context,
  required LocalMemoryEntry memory,
  required Future<void> Function(LocalMemoryEntry, String) onEditMemory,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _ProjectMemoryEditDialog(
      memory: memory,
      onEditMemory: onEditMemory,
    ),
  );
}

Future<void> _showDeleteMemoryDialog({
  required BuildContext context,
  required LocalMemoryEntry memory,
  required Future<void> Function(LocalMemoryEntry) onDeleteMemory,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const Text('Delete local memory?'),
        content: Text(
          memory.content,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            key: const Key('project-memory-delete-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () async {
              Navigator.of(context).pop();
              await onDeleteMemory(memory);
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
          ),
        ],
      );
    },
  );
}

class _ProjectMemoryEditDialog extends StatefulWidget {
  const _ProjectMemoryEditDialog({
    required this.memory,
    required this.onEditMemory,
  });

  final LocalMemoryEntry memory;
  final Future<void> Function(LocalMemoryEntry, String) onEditMemory;

  @override
  State<_ProjectMemoryEditDialog> createState() =>
      _ProjectMemoryEditDialogState();
}

class _ProjectMemoryEditDialogState extends State<_ProjectMemoryEditDialog> {
  late final TextEditingController _controller;
  var _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.memory.content);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final content = _controller.text.trim();
    if (content.isEmpty) {
      setState(() {
        _errorText = 'Memory content is required.';
      });
      return;
    }
    setState(() {
      _isSaving = true;
      _errorText = null;
    });
    try {
      await widget.onEditMemory(widget.memory, content);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
        _errorText = 'Unable to update local memory.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit local memory'),
      content: SizedBox(
        width: 460,
        child: TextField(
          key: const Key('project-memory-edit-content'),
          controller: _controller,
          enabled: !_isSaving,
          autofocus: true,
          maxLines: 5,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: 'Memory content',
            errorText: _errorText,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          key: const Key('project-memory-edit-save'),
          onPressed: _isSaving ? null : () => unawaited(_save()),
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(_isSaving ? 'Saving' : 'Save'),
        ),
      ],
    );
  }
}

class _CommandCenter extends StatelessWidget {
  const _CommandCenter({
    required this.client,
    required this.localApprovalDecisionStore,
    required this.localProviderExecutionAuditPackageStore,
    required this.snapshot,
    required this.localMemories,
    required this.localConfigSnapshot,
    required this.localSettingsPreferences,
    required this.selectedModelProfile,
    required this.selectedProject,
    required this.selectedWorkflow,
    required this.lastTaskIntent,
    required this.reasoningResolution,
    required this.onWorkflowSelected,
    required this.onReasoningEffortChanged,
    required this.onSubmit,
  });

  final NativeDesktopClient client;
  final LocalApprovalDecisionStore localApprovalDecisionStore;
  final LocalProviderExecutionAuditPackageStore
      localProviderExecutionAuditPackageStore;
  final HomeSnapshot snapshot;
  final List<LocalMemoryEntry> localMemories;
  final LocalConfigDiscoverySnapshot? localConfigSnapshot;
  final LocalSettingsPreferences localSettingsPreferences;
  final AiModelProfile? selectedModelProfile;
  final ProjectSummary? selectedProject;
  final RoleWorkflowProfile? selectedWorkflow;
  final HomeTaskIntent? lastTaskIntent;
  final LocalReasoningEffortResolution reasoningResolution;
  final ValueChanged<RoleWorkflowProfile> onWorkflowSelected;
  final ValueChanged<String> onReasoningEffortChanged;
  final ValueChanged<HomeTaskIntent> onSubmit;

  @override
  Widget build(BuildContext context) {
    final selectedWorkbench = _selectedWorkflowWorkbench(snapshot);
    final selectedConversation = selectedProject == null
        ? null
        : _conversationForProject(snapshot, selectedProject!);
    final projectMemories = selectedProject == null
        ? const <LocalMemoryEntry>[]
        : localMemories
            .where((memory) => memory.projectId == selectedProject!.id)
            .toList(growable: false);
    final memoryPreview = buildLocalMemoryInjectionPreview(
      projectId: selectedProject?.id ?? 'local',
      conversationId: selectedConversation?.id ?? 'conversation_preview',
      memories: projectMemories,
    );
    final contextPreview = buildLocalPromptContextAssemblyPreview(
      intent: lastTaskIntent,
      selectedProject: selectedProject,
      selectedConversation: selectedConversation,
      memoryPreview: memoryPreview,
      reasoningResolution: reasoningResolution,
    );
    final requestDraftPreview = buildLocalPromptRequestDraftPreview(
      intent: lastTaskIntent,
      selectedProject: selectedProject,
      selectedConversation: selectedConversation,
      contextPreview: contextPreview,
      reasoningResolution: reasoningResolution,
    );
    final providerDryRunPreview = buildLocalProviderAdapterDryRunPreview(
      requestDraft: requestDraftPreview,
      selectedModel: selectedModelProfile,
      localConfig: localConfigSnapshot,
      reasoningResolution: reasoningResolution,
    );
    final providerRequestGate = buildLocalProviderRequestApprovalGate(
      requestDraft: requestDraftPreview,
      providerDryRun: providerDryRunPreview,
      selectedModel: selectedModelProfile,
    );
    final providerRequestExportPackage =
        buildLocalProviderRequestExportPackagePreview(
      requestDraft: requestDraftPreview,
      providerDryRun: providerDryRunPreview,
      approvalGate: providerRequestGate,
      selectedModel: selectedModelProfile,
    );
    final providerExecutionPolicySimulation =
        buildLocalProviderExecutionPolicySimulation(
      exportPackage: providerRequestExportPackage,
      approvalGate: providerRequestGate,
      selectedModel: selectedModelProfile,
      settings: localSettingsPreferences,
    );
    return Column(
      children: [
        PromptComposer(
          selectedProjectId: selectedProject?.id,
          selectedProjectName: selectedProject?.name,
          selectedProjectPath: selectedProject?.path,
          seedWorkflow: selectedWorkflow,
          reasoningEffort: reasoningResolution.effectiveEffort,
          availableReasoningEfforts: reasoningResolution.supportedEfforts,
          reasoningEffortNote: reasoningResolution.message,
          onReasoningEffortChanged: onReasoningEffortChanged,
          onSubmit: onSubmit,
        ),
        const SizedBox(height: 18),
        _PromptContextPreviewPanel(preview: contextPreview),
        const SizedBox(height: 18),
        _PromptRequestDraftPanel(preview: requestDraftPreview),
        const SizedBox(height: 18),
        _ProviderAdapterDryRunPanel(preview: providerDryRunPreview),
        const SizedBox(height: 18),
        _ProviderRequestApprovalGatePanel(preview: providerRequestGate),
        const SizedBox(height: 18),
        _ProviderRequestExportPackagePanel(
          preview: providerRequestExportPackage,
        ),
        const SizedBox(height: 18),
        _ProviderExecutionPolicySimulatorPanel(
          simulation: providerExecutionPolicySimulation,
        ),
        const SizedBox(height: 18),
        _ProviderExecutionAuditPackagePanel(
          exportPackage: providerRequestExportPackage,
          approvalGate: providerRequestGate,
          policySimulation: providerExecutionPolicySimulation,
          localApprovalDecisionStore: localApprovalDecisionStore,
          localProviderExecutionAuditPackageStore:
              localProviderExecutionAuditPackageStore,
          selectedProject: selectedProject,
          selectedConversation: selectedConversation,
        ),
        if (selectedWorkbench != null) ...[
          const SizedBox(height: 18),
          selectedWorkbench,
        ],
        const SizedBox(height: 18),
        _RoleWorkflowDeck(
          workflows: snapshot.roleWorkflows,
          selectedWorkflowId: selectedWorkflow?.id,
          onWorkflowSelected: onWorkflowSelected,
        ),
        const SizedBox(height: 18),
        _MetricStrip(snapshot: snapshot),
        const SizedBox(height: 18),
        _ActivityPanels(snapshot: snapshot),
      ],
    );
  }

  ConversationSummary _conversationForProject(
      HomeSnapshot snapshot, ProjectSummary project) {
    for (final conversation in snapshot.conversations) {
      if (conversation.projectName == project.name) {
        return conversation;
      }
    }
    return snapshot.conversations.isNotEmpty
        ? snapshot.conversations.first
        : ConversationSummary(
            id: 'conversation_empty',
            title: 'New spec draft',
            projectName: project.name,
            updatedAt: '',
          );
  }

  Widget? _selectedWorkflowWorkbench(HomeSnapshot snapshot) {
    final project = selectedProject;
    final workflow = selectedWorkflow;
    if (project == null || workflow == null) {
      return null;
    }

    final conversation = _conversationForProject(snapshot, project);
    if (workflow.taskMode == 'spec') {
      return _SpecWorkflowWorkbench(
        client: client,
        selectedProject: project,
        conversation: conversation,
      );
    }
    if (workflow.id == 'backend_fullstack_engineer') {
      return _BackendPatchWorkbench(
        client: client,
        localApprovalDecisionStore: localApprovalDecisionStore,
        selectedProject: project,
        conversation: conversation,
      );
    }
    if (workflow.taskMode == 'test') {
      return _QaWorkflowWorkbench(
        client: client,
        localApprovalDecisionStore: localApprovalDecisionStore,
        selectedProject: project,
        conversation: conversation,
      );
    }
    if (workflow.taskMode == 'database') {
      return _DataWorkflowWorkbench(
        client: client,
        selectedProject: project,
        conversation: conversation,
      );
    }
    return null;
  }
}

class _PromptContextPreviewPanel extends StatelessWidget {
  const _PromptContextPreviewPanel({required this.preview});

  final LocalPromptContextAssemblyPreview preview;

  @override
  Widget build(BuildContext context) {
    return _SectionPanel(
      title: 'Prompt Context Preview',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final section in preview.sections) ...[
            _PromptContextSectionRow(section: section),
            if (section != preview.sections.last) const SizedBox(height: 10),
          ],
          const Divider(height: 22),
          Row(
            children: [
              const Icon(
                Icons.lock_outline,
                size: 16,
                color: Color(0xFF5D6B7D),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No prompt is sent in P2 preview mode.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PromptContextSectionRow extends StatelessWidget {
  const _PromptContextSectionRow({required this.section});

  final LocalPromptContextSection section;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          section.included
              ? Icons.check_circle_outline
              : Icons.radio_button_unchecked,
          size: 18,
          color: section.included
              ? const Color(0xFF0F8F7F)
              : const Color(0xFF8A98AA),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    section.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF142033),
                    ),
                  ),
                  _StatusPill(
                    label: section.statusLabel,
                    color: _promptContextStatusColor(section.statusLabel),
                  ),
                  Text(
                    '${section.estimatedCharacterCount} chars',
                    style: const TextStyle(
                      color: Color(0xFF8A98AA),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                section.source,
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                section.evidenceSummary,
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Color _promptContextStatusColor(String statusLabel) {
  return switch (statusLabel) {
    'Staged' ||
    'Included' ||
    'Ready' ||
    'Context preview' =>
      const Color(0xFF0F8F7F),
    'Adjusted locally' || 'Attribution preview' => const Color(0xFF7157D9),
    'Waiting for prompt' || 'Route pending' => const Color(0xFF9A6A00),
    _ => const Color(0xFF5D6B7D),
  };
}

class _PromptRequestDraftPanel extends StatelessWidget {
  const _PromptRequestDraftPanel({required this.preview});

  final LocalPromptRequestDraftPreview preview;

  @override
  Widget build(BuildContext context) {
    return _SectionPanel(
      title: 'Prompt Request Draft',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StatusPill(
                label: preview.statusLabel,
                color: _promptRequestStatusColor(preview.statusLabel),
              ),
              _StatusPill(
                label: preview.requestKind,
                color: const Color(0xFF2457D6),
              ),
              Text(
                'Target model: ${preview.targetModelName ?? 'Route pending'}',
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final field in preview.fields) ...[
            _PromptRequestDraftFieldRow(field: field),
            if (field != preview.fields.last) const Divider(height: 14),
          ],
          const Divider(height: 22),
          Row(
            children: [
              const Icon(
                Icons.shield_outlined,
                size: 16,
                color: Color(0xFF5D6B7D),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  preview.safetyBoundary,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PromptRequestDraftFieldRow extends StatelessWidget {
  const _PromptRequestDraftFieldRow({required this.field});

  final LocalPromptRequestDraftField field;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 136,
          child: Text(
            field.label,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                field.value,
                style: const TextStyle(
                  color: Color(0xFF26364A),
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                field.source,
                style: const TextStyle(
                  color: Color(0xFF8A98AA),
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Color _promptRequestStatusColor(String statusLabel) {
  return switch (statusLabel) {
    'Draft ready' => const Color(0xFF0F8F7F),
    'Waiting for prompt' => const Color(0xFF9A6A00),
    _ => const Color(0xFF5D6B7D),
  };
}

class _ProviderAdapterDryRunPanel extends StatelessWidget {
  const _ProviderAdapterDryRunPanel({required this.preview});

  final LocalProviderAdapterDryRunPreview preview;

  @override
  Widget build(BuildContext context) {
    return _SectionPanel(
      title: 'Provider Adapter Dry Run',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StatusPill(
                label: preview.statusLabel,
                color: _providerDryRunStatusColor(preview.statusLabel),
              ),
              _StatusPill(
                label: preview.adapterFamily,
                color: preview.adapterFamily == 'Unsupported protocol'
                    ? const Color(0xFFB42318)
                    : const Color(0xFF2457D6),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final field in preview.fields) ...[
            _ProviderAdapterDryRunFieldRow(field: field),
            if (field != preview.fields.last) const Divider(height: 14),
          ],
          const Divider(height: 22),
          Row(
            children: [
              const Icon(
                Icons.cloud_off_outlined,
                size: 16,
                color: Color(0xFF5D6B7D),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  preview.safetyBoundary,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProviderAdapterDryRunFieldRow extends StatelessWidget {
  const _ProviderAdapterDryRunFieldRow({required this.field});

  final LocalProviderAdapterDryRunField field;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 142,
          child: Text(
            field.label,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                field.value,
                style: const TextStyle(
                  color: Color(0xFF26364A),
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                field.source,
                style: const TextStyle(
                  color: Color(0xFF8A98AA),
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Color _providerDryRunStatusColor(String statusLabel) {
  return switch (statusLabel) {
    'Dry-run ready' => const Color(0xFF0F8F7F),
    'Unsupported protocol' => const Color(0xFFB42318),
    'Config missing' || 'Provider pointer missing' => const Color(0xFF9A6A00),
    'Waiting for request draft' ||
    'Config discovery pending' ||
    'Model route pending' =>
      const Color(0xFF5D6B7D),
    _ => const Color(0xFF5D6B7D),
  };
}

class _ProviderRequestApprovalGatePanel extends StatelessWidget {
  const _ProviderRequestApprovalGatePanel({required this.preview});

  final LocalProviderRequestApprovalGate preview;

  @override
  Widget build(BuildContext context) {
    return _SectionPanel(
      title: 'Provider Request Approval Gate',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StatusPill(
                label: preview.statusLabel,
                color: _providerRequestGateStatusColor(preview.statusLabel),
              ),
              _StatusPill(
                label: preview.risk.name,
                color: _approvalRiskColor(preview.risk),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final field in preview.fields) ...[
            _ProviderRequestApprovalFieldRow(field: field),
            if (field != preview.fields.last) const Divider(height: 14),
          ],
          const Divider(height: 22),
          Row(
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 16,
                color: Color(0xFF5D6B7D),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  preview.safetyBoundary,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProviderRequestApprovalFieldRow extends StatelessWidget {
  const _ProviderRequestApprovalFieldRow({required this.field});

  final LocalProviderRequestApprovalField field;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 142,
          child: Text(
            field.label,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                field.value,
                style: const TextStyle(
                  color: Color(0xFF26364A),
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                field.source,
                style: const TextStyle(
                  color: Color(0xFF8A98AA),
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Color _providerRequestGateStatusColor(String statusLabel) {
  return switch (statusLabel) {
    'Approval required' => const Color(0xFFBA2F3F),
    'Blocked by local policy' => const Color(0xFFB36B00),
    'Waiting for provider readiness' => const Color(0xFF5D6B7D),
    _ => const Color(0xFF5D6B7D),
  };
}

class _ProviderRequestExportPackagePanel extends StatelessWidget {
  const _ProviderRequestExportPackagePanel({required this.preview});

  final LocalProviderRequestExportPackagePreview preview;

  @override
  Widget build(BuildContext context) {
    return _SectionPanel(
      title: 'Provider Request Export Package',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StatusPill(
                label: preview.statusLabel,
                color: _providerRequestExportPackageStatusColor(
                  preview.statusLabel,
                ),
              ),
              _StatusPill(
                label: preview.requestKind,
                color: const Color(0xFF2457D6),
              ),
              Text(
                'Target model: ${preview.targetModelName}',
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final field in preview.fields) ...[
            _ProviderRequestExportPackageFieldRow(field: field),
            if (field != preview.fields.last) const Divider(height: 14),
          ],
          const Divider(height: 22),
          Row(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 16,
                color: Color(0xFF5D6B7D),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  preview.safetyBoundary,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProviderRequestExportPackageFieldRow extends StatelessWidget {
  const _ProviderRequestExportPackageFieldRow({required this.field});

  final LocalProviderRequestExportPackageField field;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 154,
          child: Text(
            field.label,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                field.value,
                style: const TextStyle(
                  color: Color(0xFF26364A),
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                field.source,
                style: const TextStyle(
                  color: Color(0xFF8A98AA),
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Color _providerRequestExportPackageStatusColor(String statusLabel) {
  return switch (statusLabel) {
    'Export ready' => const Color(0xFF0F8F7F),
    'Blocked by local policy' => const Color(0xFFB36B00),
    'Waiting for approval gate' => const Color(0xFF5D6B7D),
    _ => const Color(0xFF5D6B7D),
  };
}

class _ProviderExecutionPolicySimulatorPanel extends StatelessWidget {
  const _ProviderExecutionPolicySimulatorPanel({required this.simulation});

  final LocalProviderExecutionPolicySimulation simulation;

  @override
  Widget build(BuildContext context) {
    return _SectionPanel(
      title: 'Provider Execution Policy Simulator',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StatusPill(
                label: simulation.statusLabel,
                color: _providerExecutionPolicyStatusColor(
                  simulation.statusLabel,
                ),
              ),
              Text(
                'Target model: ${simulation.targetModelName}',
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final check in simulation.checks) ...[
            _ProviderExecutionPolicyCheckRow(check: check),
            if (check != simulation.checks.last) const Divider(height: 14),
          ],
          const Divider(height: 22),
          Row(
            children: [
              const Icon(
                Icons.policy_outlined,
                size: 16,
                color: Color(0xFF5D6B7D),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  simulation.safetyBoundary,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProviderExecutionPolicyCheckRow extends StatelessWidget {
  const _ProviderExecutionPolicyCheckRow({required this.check});

  final LocalProviderExecutionPolicyCheck check;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 154,
          child: Text(
            check.label,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                check.statusLabel,
                style: const TextStyle(
                  color: Color(0xFF26364A),
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                check.summary,
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                check.source,
                style: const TextStyle(
                  color: Color(0xFF8A98AA),
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Color _providerExecutionPolicyStatusColor(String statusLabel) {
  return switch (statusLabel) {
    'Waiting for model approval' => const Color(0xFFBA2F3F),
    'Blocked by local policy' => const Color(0xFFB36B00),
    'Waiting for export package' => const Color(0xFF5D6B7D),
    _ => const Color(0xFF5D6B7D),
  };
}

class _ProviderExecutionAuditPackagePanel extends StatefulWidget {
  const _ProviderExecutionAuditPackagePanel({
    required this.exportPackage,
    required this.approvalGate,
    required this.policySimulation,
    required this.localApprovalDecisionStore,
    required this.localProviderExecutionAuditPackageStore,
    required this.selectedProject,
    required this.selectedConversation,
  });

  final LocalProviderRequestExportPackagePreview exportPackage;
  final LocalProviderRequestApprovalGate approvalGate;
  final LocalProviderExecutionPolicySimulation policySimulation;
  final LocalApprovalDecisionStore localApprovalDecisionStore;
  final LocalProviderExecutionAuditPackageStore
      localProviderExecutionAuditPackageStore;
  final ProjectSummary? selectedProject;
  final ConversationSummary? selectedConversation;

  @override
  State<_ProviderExecutionAuditPackagePanel> createState() =>
      _ProviderExecutionAuditPackagePanelState();
}

class _ProviderExecutionAuditPackagePanelState
    extends State<_ProviderExecutionAuditPackagePanel> {
  late Future<_ProviderExecutionAuditPackagePanelData> _dataFuture;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  @override
  void didUpdateWidget(_ProviderExecutionAuditPackagePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exportPackage.packageId != widget.exportPackage.packageId ||
        oldWidget.approvalGate.pendingApprovalSource?.id !=
            widget.approvalGate.pendingApprovalSource?.id ||
        oldWidget.localApprovalDecisionStore !=
            widget.localApprovalDecisionStore ||
        oldWidget.localProviderExecutionAuditPackageStore !=
            widget.localProviderExecutionAuditPackageStore) {
      _dataFuture = _loadData();
    }
  }

  Future<_ProviderExecutionAuditPackagePanelData> _loadData() async {
    final decisions =
        await widget.localApprovalDecisionStore.latestByApprovalItemId();
    final savedAudits = await widget.localProviderExecutionAuditPackageStore
        .latestByAuditPackageId();
    return _ProviderExecutionAuditPackagePanelData(
      decisions: decisions,
      savedAudits: savedAudits,
    );
  }

  Future<void> _save(LocalProviderExecutionAuditPackagePreview preview) async {
    if (!preview.ready || _saving) {
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      await widget.localProviderExecutionAuditPackageStore.recordPreview(
        preview: preview,
        projectId: widget.selectedProject?.id ?? 'local',
        conversationId: widget.selectedConversation?.id ?? 'local',
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _dataFuture = _loadData();
      });
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription(
            'saving local provider execution audit package',
          ),
        ),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_ProviderExecutionAuditPackagePanelData>(
      future: _dataFuture,
      initialData: const _ProviderExecutionAuditPackagePanelData(
        decisions: <String, LocalApprovalDecisionRecord>{},
        savedAudits: <String, LocalProviderExecutionAuditPackageRecord>{},
      ),
      builder: (context, snapshot) {
        final data = snapshot.data ??
            const _ProviderExecutionAuditPackagePanelData(
              decisions: <String, LocalApprovalDecisionRecord>{},
              savedAudits: <String, LocalProviderExecutionAuditPackageRecord>{},
            );
        final approvalItemId = widget.approvalGate.pendingApprovalSource?.id;
        final modelRequestDecision =
            approvalItemId == null ? null : data.decisions[approvalItemId];
        final preview = buildLocalProviderExecutionAuditPackagePreview(
          exportPackage: widget.exportPackage,
          approvalGate: widget.approvalGate,
          policySimulation: widget.policySimulation,
          modelRequestDecision: modelRequestDecision,
        );
        final savedRecord = data.savedAudits[preview.auditPackageId];
        final runbook = buildLocalProviderExecutionRunbookPreview(
          auditPackage: preview,
          savedAuditId: savedRecord?.id,
          savedAuditCreatedAt: savedRecord?.createdAt,
        );

        return _SectionPanel(
          title: 'Provider Execution Audit Package',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _StatusPill(
                    label: preview.statusLabel,
                    color: _providerExecutionAuditStatusColor(
                      preview.statusLabel,
                    ),
                  ),
                  if (savedRecord != null)
                    const _StatusPill(
                      label: 'Saved locally',
                      color: Color(0xFF0F8F7F),
                    ),
                  Text(
                    'Target model: ${preview.targetModelName}',
                    style: const TextStyle(
                      color: Color(0xFF5D6B7D),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final field in preview.fields) ...[
                _ProviderExecutionAuditPackageFieldRow(field: field),
                if (field != preview.fields.last) const Divider(height: 14),
              ],
              const Divider(height: 22),
              if (savedRecord == null) ...[
                FilledButton.icon(
                  onPressed: preview.ready && !_saving
                      ? () => unawaited(_save(preview))
                      : null,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                      _saving ? 'Saving audit package' : 'Save audit package'),
                ),
                const Divider(height: 22),
              ] else ...[
                Text(
                  'Saved locally at ${savedRecord.createdAt}',
                  style: const TextStyle(
                    color: Color(0xFF0F8F7F),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Divider(height: 22),
              ],
              _ProviderExecutionRunbookPreviewBlock(runbook: runbook),
              const Divider(height: 22),
              Row(
                children: [
                  const Icon(
                    Icons.fact_check_outlined,
                    size: 16,
                    color: Color(0xFF5D6B7D),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      preview.safetyBoundary,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ProviderExecutionAuditPackagePanelData {
  const _ProviderExecutionAuditPackagePanelData({
    required this.decisions,
    required this.savedAudits,
  });

  final Map<String, LocalApprovalDecisionRecord> decisions;
  final Map<String, LocalProviderExecutionAuditPackageRecord> savedAudits;
}

class _ProviderExecutionRunbookPreviewBlock extends StatelessWidget {
  const _ProviderExecutionRunbookPreviewBlock({required this.runbook});

  final LocalProviderExecutionRunbookPreview runbook;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.route_outlined,
              size: 16,
              color: Color(0xFF5D6B7D),
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Provider Execution Runbook Preview',
                style: TextStyle(
                  color: Color(0xFF142033),
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            _StatusPill(
              label: runbook.statusLabel,
              color: _providerExecutionRunbookStatusColor(runbook.statusLabel),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final step in runbook.steps) ...[
          _ProviderExecutionRunbookStepRow(step: step),
          if (step != runbook.steps.last) const Divider(height: 14),
        ],
        const SizedBox(height: 12),
        Text(
          runbook.safetyBoundary,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _ProviderExecutionRunbookStepRow extends StatelessWidget {
  const _ProviderExecutionRunbookStepRow({required this.step});

  final LocalProviderExecutionRunbookStep step;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 156,
          child: Text(
            step.title,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        _StatusPill(
          label: step.statusLabel,
          color: _providerExecutionRunbookStepColor(step.statusLabel),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '${step.detail} Source: ${step.source}',
            style: const TextStyle(
              color: Color(0xFF5D6B7D),
              fontSize: 12,
              height: 1.3,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

Color _providerExecutionRunbookStatusColor(String statusLabel) {
  return switch (statusLabel) {
    'Runbook ready' => const Color(0xFF0F8F7F),
    'Blocked by local policy' => const Color(0xFFBA2F3F),
    'Rejected locally' => const Color(0xFFBA2F3F),
    'Waiting for saved audit' => const Color(0xFFB36B00),
    _ => const Color(0xFF5D6B7D),
  };
}

Color _providerExecutionRunbookStepColor(String statusLabel) {
  return switch (statusLabel) {
    'Ready' => const Color(0xFF0F8F7F),
    'Blocked' => const Color(0xFFBA2F3F),
    'Rejected' => const Color(0xFFBA2F3F),
    'Disabled in P2' => const Color(0xFF5D6B7D),
    'Preview only' => const Color(0xFFB36B00),
    _ => const Color(0xFF5D6B7D),
  };
}

class _ProviderExecutionAuditPackageFieldRow extends StatelessWidget {
  const _ProviderExecutionAuditPackageFieldRow({required this.field});

  final LocalProviderExecutionAuditPackageField field;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 154,
          child: Text(
            '${field.label}=${field.value}',
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            field.source,
            style: const TextStyle(
              color: Color(0xFF8A98AA),
              fontSize: 11,
              height: 1.25,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

Color _providerExecutionAuditStatusColor(String statusLabel) {
  return switch (statusLabel) {
    'Audit ready' => const Color(0xFF0F8F7F),
    'Rejected locally' => const Color(0xFFBA2F3F),
    'Blocked by local policy' => const Color(0xFFB36B00),
    'Waiting for local model decision' ||
    'Waiting for export package' =>
      const Color(0xFF5D6B7D),
    _ => const Color(0xFF5D6B7D),
  };
}

class _SpecWorkflowWorkbench extends StatefulWidget {
  const _SpecWorkflowWorkbench({
    required this.client,
    required this.selectedProject,
    required this.conversation,
  });

  final NativeDesktopClient client;
  final ProjectSummary selectedProject;
  final ConversationSummary conversation;

  @override
  State<_SpecWorkflowWorkbench> createState() => _SpecWorkflowWorkbenchState();
}

class _SpecWorkflowWorkbenchState extends State<_SpecWorkflowWorkbench> {
  late Future<SpecDocumentSnapshot> _specFuture;

  @override
  void initState() {
    super.initState();
    _specFuture = _loadSpec();
  }

  @override
  void didUpdateWidget(_SpecWorkflowWorkbench oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedProject.id != widget.selectedProject.id ||
        oldWidget.conversation.id != widget.conversation.id ||
        oldWidget.client != widget.client) {
      _specFuture = _loadSpec();
    }
  }

  Future<SpecDocumentSnapshot> _loadSpec() {
    return widget.client.loadSpecDocument(
      widget.selectedProject.id,
      widget.conversation.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SpecDocumentSnapshot>(
      future: _specFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Panel(
            padding: EdgeInsets.all(14),
            child: Text(
              'Loading spec workbench...',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            ),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return const _Panel(
            padding: EdgeInsets.all(14),
            child: Text(
              'Unable to load spec workbench',
              style: TextStyle(color: Color(0xFFBA2F3F), fontSize: 12),
            ),
          );
        }
        return _SpecWorkbenchContent(snapshot: snapshot.data!);
      },
    );
  }
}

class _SpecWorkbenchContent extends StatelessWidget {
  const _SpecWorkbenchContent({required this.snapshot});

  final SpecDocumentSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final hasSections = snapshot.sections.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Spec Workbench'),
        const SizedBox(height: 10),
        _Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          snapshot.title.isEmpty
                              ? 'New spec draft'
                              : snapshot.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF142033),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Conversation: ${snapshot.conversationId}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF5D6B7D),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusPill(
                    label: snapshot.status.name,
                    color: _specStatusColor(snapshot.status),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (!hasSections)
                const Text(
                  'No spec sections drafted yet.',
                  style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
                )
              else
                _SpecSectionList(sections: snapshot.sections),
              const SizedBox(height: 14),
              const SectionTitle('Approval Checkpoints'),
              const SizedBox(height: 10),
              _SpecCheckpointStrip(snapshot: snapshot),
            ],
          ),
        ),
      ],
    );
  }

  Color _specStatusColor(SpecDocumentStatus status) {
    return switch (status) {
      SpecDocumentStatus.draft => const Color(0xFFB36B00),
      SpecDocumentStatus.ready => const Color(0xFF2457D6),
      SpecDocumentStatus.approved => const Color(0xFF0F8F7F),
      SpecDocumentStatus.archived => const Color(0xFF6D7C8F),
    };
  }
}

class _SpecSectionList extends StatelessWidget {
  const _SpecSectionList({required this.sections});

  final List<SpecDocumentSection> sections;

  @override
  Widget build(BuildContext context) {
    final orderedSections = [...sections]
      ..sort((a, b) => a.order.compareTo(b.order));
    return Column(
      children: [
        for (final section in orderedSections) ...[
          _SpecSectionRow(section: section),
          if (section != orderedSections.last) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _SpecSectionRow extends StatelessWidget {
  const _SpecSectionRow({required this.section});

  final SpecDocumentSection section;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FB),
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFE7EDFF),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              '${section.order}',
              style: const TextStyle(
                color: Color(0xFF2457D6),
                fontWeight: FontWeight.w900,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  section.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  section.content,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF5D6B7D),
                    fontSize: 12,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SpecCheckpointStrip extends StatelessWidget {
  const _SpecCheckpointStrip({required this.snapshot});

  final SpecDocumentSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final checkpoints = [
      _CheckpointData(
        label: 'Draft sections',
        status: snapshot.sections.isEmpty ? 'Waiting' : 'Done',
        color: const Color(0xFF0F8F7F),
      ),
      _CheckpointData(
        label: 'PM review',
        status:
            snapshot.status == SpecDocumentStatus.ready ? 'Waiting' : 'Queued',
        color: const Color(0xFFB36B00),
      ),
      _CheckpointData(
        label: 'Engineering handoff',
        status:
            snapshot.status == SpecDocumentStatus.approved ? 'Ready' : 'Queued',
        color: const Color(0xFF2457D6),
      ),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final checkpoint in checkpoints)
          _CheckpointPill(checkpoint: checkpoint),
      ],
    );
  }
}

class _CheckpointData {
  const _CheckpointData({
    required this.label,
    required this.status,
    required this.color,
  });

  final String label;
  final String status;
  final Color color;
}

class _CheckpointPill extends StatelessWidget {
  const _CheckpointPill({required this.checkpoint});

  final _CheckpointData checkpoint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: checkpoint.color.withAlpha(22),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            checkpoint.label,
            style: TextStyle(
              color: checkpoint.color,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            checkpoint.status,
            style: const TextStyle(
              color: Color(0xFF5D6B7D),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _BackendPatchWorkbench extends StatefulWidget {
  const _BackendPatchWorkbench({
    required this.client,
    required this.localApprovalDecisionStore,
    required this.selectedProject,
    required this.conversation,
  });

  final NativeDesktopClient client;
  final LocalApprovalDecisionStore localApprovalDecisionStore;
  final ProjectSummary selectedProject;
  final ConversationSummary conversation;

  @override
  State<_BackendPatchWorkbench> createState() => _BackendPatchWorkbenchState();
}

class _BackendPatchWorkbenchState extends State<_BackendPatchWorkbench> {
  late Future<_BackendPatchSnapshot> _patchFuture;

  @override
  void initState() {
    super.initState();
    _patchFuture = _loadPatch();
  }

  @override
  void didUpdateWidget(_BackendPatchWorkbench oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedProject.id != widget.selectedProject.id ||
        oldWidget.conversation.id != widget.conversation.id ||
        oldWidget.localApprovalDecisionStore !=
            widget.localApprovalDecisionStore ||
        oldWidget.client != widget.client) {
      _patchFuture = _loadPatch();
    }
  }

  Future<_BackendPatchSnapshot> _loadPatch() async {
    final diffFuture = widget.client.loadDiffPreview(
      widget.selectedProject.id,
      widget.conversation.id,
    );
    final traceFuture = widget.client.loadExecutionTrace(
      widget.selectedProject.id,
      widget.conversation.id,
    );
    final ledgerFuture = widget.client
        .watchExecutionLedger(
          widget.selectedProject.id,
          widget.conversation.id,
        )
        .firstWhere((events) => true, orElse: () => const [])
        .timeout(
          const Duration(seconds: 2),
          onTimeout: () => const <ExecutionLedgerEvent>[],
        );
    final decisionsFuture =
        widget.localApprovalDecisionStore.latestByApprovalItemId();
    final diff = await diffFuture;
    final decisions = await decisionsFuture;
    final fileWriteDecision = decisions[localFileWriteApprovalItemId(diff)];
    final fileWriteDryRun = await widget.client.dryRunFileWrite(
      widget.selectedProject.id,
      widget.conversation.id,
      localFileWriteApprovalItemId(diff),
      decisionId: fileWriteDecision?.id,
      approved: _localApprovalDecisionApproved(fileWriteDecision),
      decisionReason: fileWriteDecision?.reason,
    );

    return _BackendPatchSnapshot(
      diff: diff,
      trace: await traceFuture,
      ledgerEvents: await ledgerFuture,
      fileWriteDecision: fileWriteDecision,
      fileWriteDryRun: fileWriteDryRun,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_BackendPatchSnapshot>(
      future: _patchFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Panel(
            padding: EdgeInsets.all(14),
            child: Text(
              'Loading backend workbench...',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            ),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return const _Panel(
            padding: EdgeInsets.all(14),
            child: Text(
              'Unable to load backend workbench',
              style: TextStyle(color: Color(0xFFBA2F3F), fontSize: 12),
            ),
          );
        }
        return _BackendPatchContent(snapshot: snapshot.data!);
      },
    );
  }
}

class _BackendPatchSnapshot {
  const _BackendPatchSnapshot({
    required this.diff,
    required this.trace,
    required this.ledgerEvents,
    required this.fileWriteDecision,
    required this.fileWriteDryRun,
  });

  final DiffPreviewSnapshot diff;
  final ExecutionTraceSnapshot trace;
  final List<ExecutionLedgerEvent> ledgerEvents;
  final LocalApprovalDecisionRecord? fileWriteDecision;
  final ExecutorDryRunResult fileWriteDryRun;
}

class _BackendPatchContent extends StatelessWidget {
  const _BackendPatchContent({required this.snapshot});

  final _BackendPatchSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final diff = snapshot.diff;
    final activityItems = buildWorkSessionActivityItems(
      trace: snapshot.trace,
      diff: diff,
      ledgerEvents: snapshot.ledgerEvents,
    );
    final approvalLabel = _diffApprovalLabel(diff.approvalStatus);
    final approvalColor = _diffApprovalColor(diff.approvalStatus);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Backend Workbench'),
        const SizedBox(height: 10),
        _Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          diff.title.isEmpty ? 'Patch preview' : diff.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF142033),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'AgentRuntime -> DiffPreview -> PendingToolApprovalService',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Color(0xFF5D6B7D),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusPill(label: approvalLabel, color: approvalColor),
                ],
              ),
              const SizedBox(height: 14),
              _BackendPatchMetricWrap(diff: diff, trace: snapshot.trace),
              const SizedBox(height: 14),
              _WorkSessionActivityRail(items: activityItems),
              const SizedBox(height: 14),
              _PatchPlanSection(diff: diff, trace: snapshot.trace),
              const SizedBox(height: 14),
              _FileWriteApprovalSection(
                diff: diff,
                decision: snapshot.fileWriteDecision,
                dryRun: snapshot.fileWriteDryRun,
              ),
              const SizedBox(height: 14),
              _DiffPreviewSection(files: diff.files),
              const SizedBox(height: 14),
              _ExecutionLedgerSection(events: snapshot.ledgerEvents),
            ],
          ),
        ),
      ],
    );
  }

  String _diffApprovalLabel(DiffApprovalStatus status) {
    return switch (status) {
      DiffApprovalStatus.notRequired => 'Not required',
      DiffApprovalStatus.pending => 'Waiting for approval',
      DiffApprovalStatus.approved => 'Approved',
      DiffApprovalStatus.rejected => 'Rejected',
    };
  }

  Color _diffApprovalColor(DiffApprovalStatus status) {
    return switch (status) {
      DiffApprovalStatus.notRequired ||
      DiffApprovalStatus.approved =>
        const Color(0xFF0F8F7F),
      DiffApprovalStatus.pending => const Color(0xFFB36B00),
      DiffApprovalStatus.rejected => const Color(0xFFBA2F3F),
    };
  }
}

class _BackendPatchMetricWrap extends StatelessWidget {
  const _BackendPatchMetricWrap({required this.diff, required this.trace});

  final DiffPreviewSnapshot diff;
  final ExecutionTraceSnapshot trace;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      _WorkflowMeta(label: 'Files', value: '${diff.files.length}'),
      _WorkflowMeta(label: 'Additions', value: '+${diff.totalAdditions}'),
      _WorkflowMeta(label: 'Deletions', value: '-${diff.totalDeletions}'),
      _WorkflowMeta(
        label: 'Approvals',
        value: '${trace.approvalRequiredCount} waiting',
      ),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final metric in metrics) SizedBox(width: 128, child: metric),
      ],
    );
  }
}

class _WorkSessionActivityRail extends StatelessWidget {
  const _WorkSessionActivityRail({required this.items});

  final List<WorkSessionActivityItem> items;

  @override
  Widget build(BuildContext context) {
    return _PatchSubsection(
      title: 'Activity Timeline',
      trailing: const _StatusPill(
        label: 'Local',
        color: Color(0xFF2457D6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Visible reasoning summary only',
            style: TextStyle(
              color: Color(0xFF5D6B7D),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            const Text(
              'No activity events captured yet.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            )
          else
            for (final item in items) ...[
              _WorkSessionActivityRow(item: item),
              if (item != items.last) const SizedBox(height: 9),
            ],
        ],
      ),
    );
  }
}

class _WorkSessionActivityRow extends StatelessWidget {
  const _WorkSessionActivityRow({required this.item});

  final WorkSessionActivityItem item;

  @override
  Widget build(BuildContext context) {
    final color = _activityColor(item);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color.withAlpha(24),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(_activityIcon(item.kind), size: 15, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF142033),
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusPill(label: item.riskLabel, color: color),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                item.summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF142033),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              if (item.detail != 'Visible reasoning summary only') ...[
                const SizedBox(height: 2),
                Text(
                  item.detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF5D6B7D),
                    fontSize: 12,
                    height: 1.25,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                '${item.scope} · ${item.timestamp.isEmpty ? '-' : item.timestamp}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF6D7C8F),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  IconData _activityIcon(WorkSessionActivityKind kind) {
    return switch (kind) {
      WorkSessionActivityKind.planStep => Icons.route_outlined,
      WorkSessionActivityKind.thinkingSummary => Icons.psychology_alt_outlined,
      WorkSessionActivityKind.toolProgress => Icons.build_outlined,
      WorkSessionActivityKind.approvalRequired => Icons.verified_user_outlined,
      WorkSessionActivityKind.ledgerEvent => Icons.receipt_long_outlined,
    };
  }

  Color _activityColor(WorkSessionActivityItem item) {
    return switch (item.riskLabel) {
      'High' => const Color(0xFFBA2F3F),
      'Medium' => const Color(0xFFB36B00),
      'Low' => const Color(0xFF0F8F7F),
      _ => item.kind == WorkSessionActivityKind.approvalRequired
          ? const Color(0xFFB36B00)
          : const Color(0xFF2457D6),
    };
  }
}

class _PatchPlanSection extends StatelessWidget {
  const _PatchPlanSection({required this.diff, required this.trace});

  final DiffPreviewSnapshot diff;
  final ExecutionTraceSnapshot trace;

  @override
  Widget build(BuildContext context) {
    return _PatchSubsection(
      title: 'Patch Plan',
      trailing: _StatusPill(
        label: diff.riskLevel.name,
        color: _riskLevelColor(diff.riskLevel),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            diff.summary,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _PatchKeyValue(
            label: 'Trace phase',
            value: _tracePhaseLabel(trace.currentPhase),
          ),
          const SizedBox(height: 6),
          _PatchKeyValue(label: 'Updated', value: diff.updatedAt),
        ],
      ),
    );
  }
}

class _FileWriteApprovalSection extends StatelessWidget {
  const _FileWriteApprovalSection({
    required this.diff,
    required this.decision,
    required this.dryRun,
  });

  final DiffPreviewSnapshot diff;
  final LocalApprovalDecisionRecord? decision;
  final ExecutorDryRunResult dryRun;

  @override
  Widget build(BuildContext context) {
    final approvalLabel = _diffApprovalLabel(diff.approvalStatus);
    return _PatchSubsection(
      title: 'File Write Approval',
      trailing: _StatusPill(
        label: approvalLabel,
        color: _diffApprovalColor(diff.approvalStatus),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PatchKeyValue(label: 'Approval ID', value: diff.approvalId),
          const SizedBox(height: 6),
          _PatchKeyValue(
            label: 'Required',
            value: diff.approvalRequired ? 'Yes' : 'No',
          ),
          const SizedBox(height: 6),
          _PatchKeyValue(label: 'Decision', value: approvalLabel),
          const SizedBox(height: 10),
          _ApprovalDecisionConsumptionPreview(decision: decision),
          const SizedBox(height: 10),
          _ExecutorDryRunContractPreview(result: dryRun),
        ],
      ),
    );
  }

  String _diffApprovalLabel(DiffApprovalStatus status) {
    return switch (status) {
      DiffApprovalStatus.notRequired => 'Not required',
      DiffApprovalStatus.pending => 'Waiting for approval',
      DiffApprovalStatus.approved => 'Approved',
      DiffApprovalStatus.rejected => 'Rejected',
    };
  }

  Color _diffApprovalColor(DiffApprovalStatus status) {
    return switch (status) {
      DiffApprovalStatus.notRequired ||
      DiffApprovalStatus.approved =>
        const Color(0xFF0F8F7F),
      DiffApprovalStatus.pending => const Color(0xFFB36B00),
      DiffApprovalStatus.rejected => const Color(0xFFBA2F3F),
    };
  }
}

class _ExecutorDryRunContractPreview extends StatelessWidget {
  const _ExecutorDryRunContractPreview({required this.result});

  final ExecutorDryRunResult result;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Dry Run Contract',
          style: TextStyle(
            color: Color(0xFF142033),
            fontSize: 12,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _StatusPill(
              label: _executorDryRunDecisionLabel(result.decision),
              color: _executorDryRunDecisionColor(result.decision),
            ),
            _MiniPill(
              label: result.wouldExecute ? 'Would execute' : 'Would stop',
              color: const Color(0xFF6D7C8F),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          result.summary,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF5D6B7D),
            fontSize: 12,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          result.safetyBoundary,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF6D7C8F),
            fontSize: 11,
            height: 1.25,
          ),
        ),
      ],
    );
  }
}

class _ApprovalDecisionConsumptionPreview extends StatelessWidget {
  const _ApprovalDecisionConsumptionPreview({required this.decision});

  final LocalApprovalDecisionRecord? decision;

  @override
  Widget build(BuildContext context) {
    final decisionRecord = decision;
    final statusLabel = decisionRecord == null
        ? 'No local decision recorded'
        : localApprovalDecisionLabel(decisionRecord.decision);
    final color = decisionRecord == null
        ? const Color(0xFF6D7C8F)
        : _localApprovalDecisionColor(decisionRecord.decision);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Executor Decision',
          style: TextStyle(
            color: Color(0xFF142033),
            fontSize: 12,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _StatusPill(label: statusLabel, color: color),
            const _MiniPill(label: 'Preview only', color: Color(0xFF6D7C8F)),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _approvalDecisionConsumptionMessage(decisionRecord),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF5D6B7D),
            fontSize: 12,
            height: 1.25,
          ),
        ),
      ],
    );
  }
}

String _approvalDecisionConsumptionMessage(
  LocalApprovalDecisionRecord? decision,
) {
  return switch (decision?.decision) {
    LocalApprovalDecision.approved => 'Executor would consume approval',
    LocalApprovalDecision.rejected => 'Executor would stop before execution',
    null => 'No local decision recorded',
  };
}

bool? _localApprovalDecisionApproved(LocalApprovalDecisionRecord? decision) {
  return switch (decision?.decision) {
    LocalApprovalDecision.approved => true,
    LocalApprovalDecision.rejected => false,
    null => null,
  };
}

String _executorDryRunDecisionLabel(ExecutorDryRunDecision decision) {
  return switch (decision) {
    ExecutorDryRunDecision.wouldExecute => 'Would execute',
    ExecutorDryRunDecision.waitingForApproval => 'Waiting',
    ExecutorDryRunDecision.blockedByRejection => 'Rejected locally',
    ExecutorDryRunDecision.blockedByPolicy => 'Blocked by policy',
  };
}

Color _executorDryRunDecisionColor(ExecutorDryRunDecision decision) {
  return switch (decision) {
    ExecutorDryRunDecision.wouldExecute => const Color(0xFF0F8F7F),
    ExecutorDryRunDecision.waitingForApproval => const Color(0xFFB36B00),
    ExecutorDryRunDecision.blockedByRejection ||
    ExecutorDryRunDecision.blockedByPolicy =>
      const Color(0xFFBA2F3F),
  };
}

class _DiffPreviewSection extends StatelessWidget {
  const _DiffPreviewSection({required this.files});

  final List<DiffFile> files;

  @override
  Widget build(BuildContext context) {
    return _PatchSubsection(
      title: 'Diff Preview',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (files.isEmpty)
            const Text(
              'No file changes planned yet.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            )
          else
            for (final file in files) ...[
              _DiffFileCard(file: file),
              if (file != files.last) const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _DiffFileCard extends StatelessWidget {
  const _DiffFileCard({required this.file});

  final DiffFile file;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  file.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _StatusPill(
                label: file.changeKind.name,
                color: _riskLevelColor(file.riskLevel),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '+${file.additions} / -${file.deletions}',
            style: const TextStyle(
              color: Color(0xFF5D6B7D),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          for (final hunk in file.hunks) ...[
            _DiffHunkBlock(hunk: hunk),
            if (hunk != file.hunks.last) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _DiffHunkBlock extends StatelessWidget {
  const _DiffHunkBlock({required this.hunk});

  final DiffHunk hunk;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FB),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hunk.header,
            style: const TextStyle(
              color: Color(0xFF6D7C8F),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          for (final line in hunk.lines) _DiffLineRow(line: line),
        ],
      ),
    );
  }
}

class _DiffLineRow extends StatelessWidget {
  const _DiffLineRow({required this.line});

  final DiffLine line;

  @override
  Widget build(BuildContext context) {
    final color = switch (line.kind) {
      DiffLineKind.addition => const Color(0xFF0F8F7F),
      DiffLineKind.deletion => const Color(0xFFBA2F3F),
      DiffLineKind.context => const Color(0xFF5D6B7D),
    };
    final marker = switch (line.kind) {
      DiffLineKind.addition => '+',
      DiffLineKind.deletion => '-',
      DiffLineKind.context => ' ',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 18,
            child: Text(
              marker,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Expanded(
            child: Text(
              line.content,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExecutionLedgerSection extends StatelessWidget {
  const _ExecutionLedgerSection({required this.events});

  final List<ExecutionLedgerEvent> events;

  @override
  Widget build(BuildContext context) {
    return _PatchSubsection(
      title: 'Execution Ledger',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (events.isEmpty)
            const Text(
              'No execution events captured yet.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            )
          else
            for (final event in events) ...[
              _LedgerEventRow(event: event),
              if (event != events.last) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _LedgerEventRow extends StatelessWidget {
  const _LedgerEventRow({required this.event});

  final ExecutionLedgerEvent event;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(top: 6),
          decoration: const BoxDecoration(
            color: Color(0xFF2457D6),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _ledgerKindLabel(event.kind),
                style: const TextStyle(
                  color: Color(0xFF142033),
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${event.summary} · ${event.createdAt}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PatchSubsection extends StatelessWidget {
  const _PatchSubsection({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FB),
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: SectionTitle(title)),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _PatchKeyValue extends StatelessWidget {
  const _PatchKeyValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFF6D7C8F),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '-' : value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

String _tracePhaseLabel(ExecutionTracePhase phase) {
  return switch (phase) {
    ExecutionTracePhase.notStarted => 'Not started',
    ExecutionTracePhase.planning => 'Planning',
    ExecutionTracePhase.contextGathering => 'Context gathering',
    ExecutionTracePhase.toolExecution => 'Tool execution',
    ExecutionTracePhase.approvalGate => 'Approval gate',
    ExecutionTracePhase.verification => 'Verification',
    ExecutionTracePhase.completed => 'Completed',
    ExecutionTracePhase.failed => 'Failed',
  };
}

String _ledgerKindLabel(ExecutionEventKind kind) {
  return switch (kind) {
    ExecutionEventKind.userPrompt => 'User prompt',
    ExecutionEventKind.contextRead => 'Context read',
    ExecutionEventKind.toolPlan => 'Tool plan',
    ExecutionEventKind.approvalRequested => 'Approval requested',
    ExecutionEventKind.toolExecuted => 'Tool executed',
    ExecutionEventKind.diffGenerated => 'Diff generated',
    ExecutionEventKind.testResult => 'Test result',
    ExecutionEventKind.finalAnswer => 'Final answer',
  };
}

class _DataWorkflowWorkbench extends StatefulWidget {
  const _DataWorkflowWorkbench({
    required this.client,
    required this.selectedProject,
    required this.conversation,
  });

  final NativeDesktopClient client;
  final ProjectSummary selectedProject;
  final ConversationSummary conversation;

  @override
  State<_DataWorkflowWorkbench> createState() => _DataWorkflowWorkbenchState();
}

class _DataWorkflowWorkbenchState extends State<_DataWorkflowWorkbench> {
  late Future<_DataWorkbenchSnapshot> _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  @override
  void didUpdateWidget(_DataWorkflowWorkbench oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedProject.id != widget.selectedProject.id ||
        oldWidget.conversation.id != widget.conversation.id ||
        oldWidget.client != widget.client) {
      _dataFuture = _loadData();
    }
  }

  Future<_DataWorkbenchSnapshot> _loadData() async {
    final schemaFuture = widget.client.loadDatabaseSchema(
      widget.selectedProject.id,
      widget.conversation.id,
    );
    final draftFuture = widget.client.loadText2SqlDraft(
      widget.selectedProject.id,
      widget.conversation.id,
    );

    return _DataWorkbenchSnapshot(
      schema: await schemaFuture,
      draft: await draftFuture,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DataWorkbenchSnapshot>(
      future: _dataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Panel(
            padding: EdgeInsets.all(14),
            child: Text(
              'Loading data workbench...',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            ),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return const _Panel(
            padding: EdgeInsets.all(14),
            child: Text(
              'Unable to load data workbench',
              style: TextStyle(color: Color(0xFFBA2F3F), fontSize: 12),
            ),
          );
        }
        return _DataWorkbenchContent(snapshot: snapshot.data!);
      },
    );
  }
}

class _DataWorkbenchSnapshot {
  const _DataWorkbenchSnapshot({
    required this.schema,
    required this.draft,
  });

  final DatabaseSchemaSnapshot schema;
  final Text2SqlDraftSnapshot draft;
}

class _DataWorkbenchContent extends StatelessWidget {
  const _DataWorkbenchContent({required this.snapshot});

  final _DataWorkbenchSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final schema = snapshot.schema;
    final draft = snapshot.draft;
    final gate = _dataGateFor(draft);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Data Workbench'),
        const SizedBox(height: 10),
        _Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          schema.name.isEmpty ? 'Schema snapshot' : schema.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF142033),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'DatabaseText2Sql -> DatabaseSourceService -> SQL risk policy',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Color(0xFF5D6B7D),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusPill(label: gate.label, color: gate.color),
                ],
              ),
              const SizedBox(height: 14),
              _DataMetricWrap(schema: schema, draft: draft),
              const SizedBox(height: 14),
              _SchemaSnapshotSection(schema: schema),
              const SizedBox(height: 14),
              _SqlRiskGateSection(gate: gate, draft: draft),
              const SizedBox(height: 14),
              _Text2SqlDraftSection(draft: draft),
              const SizedBox(height: 14),
              _ReferencedTablesSection(draft: draft),
            ],
          ),
        ),
      ],
    );
  }

  _DataGateData _dataGateFor(Text2SqlDraftSnapshot draft) {
    final normalizedSql = draft.sql.trim().toLowerCase();
    final writePattern = RegExp(
      r'\b(insert|update|delete|drop|alter|truncate|create|merge|grant|revoke)\b',
    );
    if (draft.status == Text2SqlDraftStatus.blocked ||
        writePattern.hasMatch(normalizedSql)) {
      return const _DataGateData(
        label: 'Blocked',
        message: 'Write SQL blocked by local policy.',
        color: Color(0xFFBA2F3F),
      );
    }
    if (normalizedSql.startsWith('select') ||
        normalizedSql.startsWith('with')) {
      return const _DataGateData(
        label: 'Review required',
        message:
            'Read-only SQL draft is ready for human review before execution.',
        color: Color(0xFFB36B00),
      );
    }
    return const _DataGateData(
      label: 'Review required',
      message: 'Only SELECT or WITH read-only statements are eligible.',
      color: Color(0xFFB36B00),
    );
  }
}

class _DataGateData {
  const _DataGateData({
    required this.label,
    required this.message,
    required this.color,
  });

  final String label;
  final String message;
  final Color color;
}

class _DataMetricWrap extends StatelessWidget {
  const _DataMetricWrap({required this.schema, required this.draft});

  final DatabaseSchemaSnapshot schema;
  final Text2SqlDraftSnapshot draft;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      _WorkflowMeta(label: 'Tables', value: '${schema.tables.length}'),
      _WorkflowMeta(label: 'Relations', value: '${schema.relations.length}'),
      _WorkflowMeta(
        label: 'Referenced',
        value: '${draft.referencedTables.length}',
      ),
      _WorkflowMeta(label: 'Warnings', value: '${draft.warnings.length}'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final metric in metrics) SizedBox(width: 128, child: metric),
      ],
    );
  }
}

class _SchemaSnapshotSection extends StatelessWidget {
  const _SchemaSnapshotSection({required this.schema});

  final DatabaseSchemaSnapshot schema;

  @override
  Widget build(BuildContext context) {
    return _DataSubsection(
      title: 'Schema Snapshot',
      trailing: _StatusPill(
        label: _databaseEngineLabel(schema.engine),
        color: const Color(0xFF2457D6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DataKeyValue(label: 'Datasource', value: schema.datasourceId),
          const SizedBox(height: 6),
          _DataKeyValue(label: 'Updated', value: schema.updatedAt),
          const SizedBox(height: 10),
          if (schema.tables.isEmpty)
            const Text(
              'No schema tables captured yet.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            )
          else
            for (final table in schema.tables) ...[
              _SchemaTableCard(table: table),
              if (table != schema.tables.last) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _SchemaTableCard extends StatelessWidget {
  const _SchemaTableCard({required this.table});

  final DatabaseSchemaTable table;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            table.name,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            table.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final column in table.columns) _ColumnChip(column: column),
            ],
          ),
        ],
      ),
    );
  }
}

class _ColumnChip extends StatelessWidget {
  const _ColumnChip({required this.column});

  final DatabaseSchemaColumn column;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: column.primaryKey
            ? const Color(0xFFE7EDFF)
            : const Color(0xFFF6F8FB),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        '${column.name} · ${column.dataType}',
        style: TextStyle(
          color: column.primaryKey
              ? const Color(0xFF2457D6)
              : const Color(0xFF142033),
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SqlRiskGateSection extends StatelessWidget {
  const _SqlRiskGateSection({required this.gate, required this.draft});

  final _DataGateData gate;
  final Text2SqlDraftSnapshot draft;

  @override
  Widget build(BuildContext context) {
    return _DataSubsection(
      title: 'SQL Risk Gate',
      trailing: _StatusPill(label: gate.label, color: gate.color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Write SQL blocked',
            style: TextStyle(
              color: Color(0xFFBA2F3F),
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            gate.message,
            style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
          ),
          const SizedBox(height: 8),
          _DataKeyValue(label: 'Draft risk', value: draft.riskLevel.name),
        ],
      ),
    );
  }
}

class _Text2SqlDraftSection extends StatelessWidget {
  const _Text2SqlDraftSection({required this.draft});

  final Text2SqlDraftSnapshot draft;

  @override
  Widget build(BuildContext context) {
    return _DataSubsection(
      title: 'Text2SQL Draft',
      trailing: _StatusPill(
        label: _text2SqlStatusLabel(draft.status),
        color: _text2SqlStatusColor(draft.status),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DataKeyValue(label: 'Question', value: draft.question),
          const SizedBox(height: 8),
          Text(
            draft.explanation,
            style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFD8E0EA)),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              draft.sql.isEmpty ? '-' : draft.sql,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF142033),
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
          ),
          if (draft.warnings.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final warning in draft.warnings) ...[
              Text(
                warning,
                style: const TextStyle(
                  color: Color(0xFFB36B00),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (warning != draft.warnings.last) const SizedBox(height: 4),
            ],
          ],
        ],
      ),
    );
  }
}

class _ReferencedTablesSection extends StatelessWidget {
  const _ReferencedTablesSection({required this.draft});

  final Text2SqlDraftSnapshot draft;

  @override
  Widget build(BuildContext context) {
    return _DataSubsection(
      title: 'Referenced Tables',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (draft.referencedTables.isEmpty)
            const Text(
              'No tables referenced yet.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            )
          else
            for (final table in draft.referencedTables)
              _StatusPill(label: table, color: const Color(0xFF2457D6)),
        ],
      ),
    );
  }
}

class _DataSubsection extends StatelessWidget {
  const _DataSubsection({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FB),
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: SectionTitle(title)),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _DataKeyValue extends StatelessWidget {
  const _DataKeyValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFF6D7C8F),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '-' : value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

String _databaseEngineLabel(DatabaseEngine engine) {
  return switch (engine) {
    DatabaseEngine.unknown => 'unknown',
    DatabaseEngine.postgreSql => 'PostgreSQL',
    DatabaseEngine.mySql => 'MySQL',
    DatabaseEngine.sqlite => 'SQLite',
  };
}

String _text2SqlStatusLabel(Text2SqlDraftStatus status) {
  return switch (status) {
    Text2SqlDraftStatus.draft => 'Draft',
    Text2SqlDraftStatus.ready => 'Ready',
    Text2SqlDraftStatus.blocked => 'Blocked',
  };
}

Color _text2SqlStatusColor(Text2SqlDraftStatus status) {
  return switch (status) {
    Text2SqlDraftStatus.ready => const Color(0xFF0F8F7F),
    Text2SqlDraftStatus.draft => const Color(0xFFB36B00),
    Text2SqlDraftStatus.blocked => const Color(0xFFBA2F3F),
  };
}

class _QaWorkflowWorkbench extends StatefulWidget {
  const _QaWorkflowWorkbench({
    required this.client,
    required this.localApprovalDecisionStore,
    required this.selectedProject,
    required this.conversation,
  });

  final NativeDesktopClient client;
  final LocalApprovalDecisionStore localApprovalDecisionStore;
  final ProjectSummary selectedProject;
  final ConversationSummary conversation;

  @override
  State<_QaWorkflowWorkbench> createState() => _QaWorkflowWorkbenchState();
}

class _QaWorkflowWorkbenchState extends State<_QaWorkflowWorkbench> {
  late Future<_QaWorkbenchSnapshot> _qaFuture;

  @override
  void initState() {
    super.initState();
    _qaFuture = _loadQa();
  }

  @override
  void didUpdateWidget(_QaWorkflowWorkbench oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedProject.id != widget.selectedProject.id ||
        oldWidget.conversation.id != widget.conversation.id ||
        oldWidget.localApprovalDecisionStore !=
            widget.localApprovalDecisionStore ||
        oldWidget.client != widget.client) {
      _qaFuture = _loadQa();
    }
  }

  Future<_QaWorkbenchSnapshot> _loadQa() async {
    final result = await widget.client.loadTestCommandResult(
      widget.selectedProject.id,
      widget.conversation.id,
    );
    final command = result.commands.isNotEmpty
        ? result.commands.first.command
        : 'flutter test';
    final workingDirectory = result.commands.isNotEmpty
        ? result.commands.first.workingDirectory
        : widget.selectedProject.path;
    final plan = await widget.client.planTestCommandExecution(
      widget.selectedProject.path,
      workingDirectory,
      command,
    );
    final invocation = await widget.client.prepareTestCommandInvocation(
      widget.selectedProject.path,
      workingDirectory,
      command,
    );
    final decisions =
        await widget.localApprovalDecisionStore.latestByApprovalItemId();
    final testCommandDecision = decisions[localShellTestApprovalItemId(plan)];
    final testCommandDryRun = await widget.client.dryRunTestCommand(
      widget.selectedProject.path,
      workingDirectory,
      command,
      localShellTestApprovalItemId(plan),
      decisionId: testCommandDecision?.id,
      approved: _localApprovalDecisionApproved(testCommandDecision),
      decisionReason: testCommandDecision?.reason,
    );

    return _QaWorkbenchSnapshot(
      result: result,
      plan: plan,
      invocation: invocation,
      testCommandDecision: testCommandDecision,
      testCommandDryRun: testCommandDryRun,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_QaWorkbenchSnapshot>(
      future: _qaFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Panel(
            padding: EdgeInsets.all(14),
            child: Text(
              'Loading QA workbench...',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            ),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return const _Panel(
            padding: EdgeInsets.all(14),
            child: Text(
              'Unable to load QA workbench',
              style: TextStyle(color: Color(0xFFBA2F3F), fontSize: 12),
            ),
          );
        }
        return _QaWorkbenchContent(snapshot: snapshot.data!);
      },
    );
  }
}

class _QaWorkbenchSnapshot {
  const _QaWorkbenchSnapshot({
    required this.result,
    required this.plan,
    required this.invocation,
    required this.testCommandDecision,
    required this.testCommandDryRun,
  });

  final TestCommandResultSnapshot result;
  final TestCommandExecutionPlan plan;
  final TestCommandInvocationPlan invocation;
  final LocalApprovalDecisionRecord? testCommandDecision;
  final ExecutorDryRunResult testCommandDryRun;
}

class _QaWorkbenchContent extends StatelessWidget {
  const _QaWorkbenchContent({required this.snapshot});

  final _QaWorkbenchSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final result = snapshot.result;
    final gate = _gateFor(snapshot);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('QA Workbench'),
        const SizedBox(height: 10),
        _Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          result.title.isEmpty
                              ? 'Focused test validation'
                              : result.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF142033),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'QualityOverview -> QualityGateEvaluator -> TestCommandRunner',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Color(0xFF5D6B7D),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusPill(
                    label: _testStatusLabel(result.status),
                    color: _testStatusColor(result.status),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _QaMetricWrap(result: result, gate: gate),
              const SizedBox(height: 14),
              _QaGateSection(gate: gate, plan: snapshot.plan),
              const SizedBox(height: 14),
              _QaApprovalSection(
                plan: snapshot.plan,
                decision: snapshot.testCommandDecision,
                dryRun: snapshot.testCommandDryRun,
              ),
              const SizedBox(height: 14),
              _QaInvocationSection(invocation: snapshot.invocation),
              const SizedBox(height: 14),
              _QaCapturedResultSection(result: result),
            ],
          ),
        ),
      ],
    );
  }

  _QaGateData _gateFor(_QaWorkbenchSnapshot snapshot) {
    if (snapshot.plan.decision == TestCommandPlanDecision.rejected) {
      return const _QaGateData(
        label: 'fail',
        message: 'Command plan rejected by local policy.',
        color: Color(0xFFBA2F3F),
      );
    }
    return switch (snapshot.result.status) {
      TestCommandStatus.passed => const _QaGateData(
          label: 'pass',
          message: 'Focused tests pass the local quality gate.',
          color: Color(0xFF0F8F7F),
        ),
      TestCommandStatus.failed ||
      TestCommandStatus.blocked ||
      TestCommandStatus.timedOut =>
        const _QaGateData(
          label: 'pause',
          message: 'Quality gate pauses until failures are reviewed.',
          color: Color(0xFFB36B00),
        ),
      TestCommandStatus.running => const _QaGateData(
          label: 'retry',
          message: 'Test command is still collecting evidence.',
          color: Color(0xFF2457D6),
        ),
      TestCommandStatus.notRun => const _QaGateData(
          label: 'warn',
          message: 'No test result captured yet.',
          color: Color(0xFFB36B00),
        ),
    };
  }
}

class _QaGateData {
  const _QaGateData({
    required this.label,
    required this.message,
    required this.color,
  });

  final String label;
  final String message;
  final Color color;
}

class _QaMetricWrap extends StatelessWidget {
  const _QaMetricWrap({required this.result, required this.gate});

  final TestCommandResultSnapshot result;
  final _QaGateData gate;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      _WorkflowMeta(label: 'Gate', value: gate.label),
      _WorkflowMeta(label: 'Passed', value: '${result.totalPassed}'),
      _WorkflowMeta(label: 'Failed', value: '${result.totalFailed}'),
      _WorkflowMeta(label: 'Skipped', value: '${result.totalSkipped}'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final metric in metrics) SizedBox(width: 128, child: metric),
      ],
    );
  }
}

class _QaGateSection extends StatelessWidget {
  const _QaGateSection({required this.gate, required this.plan});

  final _QaGateData gate;
  final TestCommandExecutionPlan plan;

  @override
  Widget build(BuildContext context) {
    return _QaSubsection(
      title: 'Quality Gate',
      trailing: _StatusPill(label: gate.label, color: gate.color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            gate.message,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            plan.reason,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF5D6B7D),
              fontSize: 12,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

class _QaInvocationSection extends StatelessWidget {
  const _QaInvocationSection({required this.invocation});

  final TestCommandInvocationPlan invocation;

  @override
  Widget build(BuildContext context) {
    final arguments =
        invocation.arguments.isEmpty ? '-' : invocation.arguments.join(' ');
    return _QaSubsection(
      title: 'No-shell Invocation',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QaKeyValue(label: 'Command', value: invocation.normalizedCommand),
          const SizedBox(height: 6),
          _QaKeyValue(label: 'Executable', value: invocation.executable),
          const SizedBox(height: 6),
          _QaKeyValue(label: 'Arguments', value: arguments),
          const SizedBox(height: 6),
          _QaKeyValue(
            label: 'Working directory',
            value: invocation.workingDirectory,
          ),
        ],
      ),
    );
  }
}

class _QaApprovalSection extends StatelessWidget {
  const _QaApprovalSection({
    required this.plan,
    required this.decision,
    required this.dryRun,
  });

  final TestCommandExecutionPlan plan;
  final LocalApprovalDecisionRecord? decision;
  final ExecutorDryRunResult dryRun;

  @override
  Widget build(BuildContext context) {
    final decisionLabel = _planDecisionLabel(plan.decision);
    final decisionColor = plan.decision == TestCommandPlanDecision.rejected
        ? const Color(0xFFBA2F3F)
        : const Color(0xFFB36B00);
    return _QaSubsection(
      title: 'Approval Gate',
      trailing: _StatusPill(label: decisionLabel, color: decisionColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _QaKeyValue(label: 'Decision', value: decisionLabel),
          const SizedBox(height: 6),
          _QaKeyValue(label: 'Risk', value: plan.riskLevel.name),
          const SizedBox(height: 6),
          _QaKeyValue(
            label: 'Approval',
            value:
                plan.approvalRequired ? 'Required before run' : 'Not required',
          ),
          const SizedBox(height: 10),
          _ApprovalDecisionConsumptionPreview(decision: decision),
          const SizedBox(height: 10),
          _ExecutorDryRunContractPreview(result: dryRun),
        ],
      ),
    );
  }
}

class _QaCapturedResultSection extends StatelessWidget {
  const _QaCapturedResultSection({required this.result});

  final TestCommandResultSnapshot result;

  @override
  Widget build(BuildContext context) {
    return _QaSubsection(
      title: 'Captured Result',
      trailing: _StatusPill(
        label: _testStatusLabel(result.status),
        color: _testStatusColor(result.status),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            result.summary,
            style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
          ),
          const SizedBox(height: 10),
          if (result.commands.isEmpty)
            const Text(
              'No test commands captured yet.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            )
          else
            for (final command in result.commands) ...[
              _QaCommandRow(command: command),
              if (command != result.commands.last) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _QaSubsection extends StatelessWidget {
  const _QaSubsection({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FB),
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: SectionTitle(title)),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _QaCommandRow extends StatelessWidget {
  const _QaCommandRow({required this.command});

  final TestCommandSummary command;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  command.command,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _StatusPill(
                label: _testStatusLabel(command.status),
                color: _testStatusColor(command.status),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${command.stdoutSummary} · ${command.durationMs}ms',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF5D6B7D),
              fontSize: 12,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

class _QaKeyValue extends StatelessWidget {
  const _QaKeyValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 108,
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFF6D7C8F),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '-' : value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

String _testStatusLabel(TestCommandStatus status) {
  return switch (status) {
    TestCommandStatus.notRun => 'Not run',
    TestCommandStatus.running => 'Running',
    TestCommandStatus.passed => 'Passed',
    TestCommandStatus.failed => 'Failed',
    TestCommandStatus.blocked => 'Blocked',
    TestCommandStatus.timedOut => 'Timed out',
  };
}

Color _testStatusColor(TestCommandStatus status) {
  return switch (status) {
    TestCommandStatus.passed => const Color(0xFF0F8F7F),
    TestCommandStatus.running => const Color(0xFF2457D6),
    TestCommandStatus.failed ||
    TestCommandStatus.blocked ||
    TestCommandStatus.timedOut =>
      const Color(0xFFBA2F3F),
    TestCommandStatus.notRun => const Color(0xFFB36B00),
  };
}

String _planDecisionLabel(TestCommandPlanDecision decision) {
  return switch (decision) {
    TestCommandPlanDecision.requiresApproval => 'Requires approval',
    TestCommandPlanDecision.rejected => 'Rejected',
  };
}

class _RoleWorkflowDeck extends StatelessWidget {
  const _RoleWorkflowDeck({
    required this.workflows,
    required this.selectedWorkflowId,
    required this.onWorkflowSelected,
  });

  final List<RoleWorkflowProfile> workflows;
  final String? selectedWorkflowId;
  final ValueChanged<RoleWorkflowProfile> onWorkflowSelected;

  @override
  Widget build(BuildContext context) {
    if (workflows.isEmpty) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle('Role Workflows'),
          SizedBox(height: 10),
          _Panel(
            padding: EdgeInsets.all(14),
            child: Text(
              'No role workflows configured',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 680 ? 2 : 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('Role Workflows'),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: workflows.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                mainAxisExtent: 286,
              ),
              itemBuilder: (context, index) {
                final workflow = workflows[index];
                return _RoleWorkflowCard(
                  workflow: workflow,
                  selected: workflow.id == selectedWorkflowId,
                  onTap: () => onWorkflowSelected(workflow),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _RoleWorkflowCard extends StatelessWidget {
  const _RoleWorkflowCard({
    required this.workflow,
    required this.selected,
    required this.onTap,
  });

  final RoleWorkflowProfile workflow;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final riskColor = _riskLevelColor(workflow.risk);
    final borderColor =
        selected ? colorScheme.primary : const Color(0xFFD8E0EA);
    return Semantics(
      button: true,
      label:
          '${workflow.roleName}: ${workflow.headline}, risk ${workflow.risk.name}',
      child: Material(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: Key('role-workflow-${workflow.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: borderColor, width: selected ? 1.6 : 1),
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withAlpha(20),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Icon(
                        _workflowIcon(workflow.taskMode),
                        size: 18,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            workflow.roleName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF142033),
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            workflow.headline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF5D6B7D),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _StatusPill(label: workflow.risk.name, color: riskColor),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  workflow.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontSize: 13,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  workflow.contextSummary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF5D6B7D),
                    fontSize: 12,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 8),
                _WorkflowStepStrip(steps: workflow.steps),
                const Spacer(),
                Text(
                  workflow.sourceCapability,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF6D7C8F),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _WorkflowMeta(
                        label: 'Artifact',
                        value: workflow.primaryArtifact,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _WorkflowMeta(
                        label: 'Gate',
                        value: workflow.approvalSummary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _workflowIcon(String taskMode) {
    return switch (taskMode) {
      'spec' => Icons.description_outlined,
      'database' => Icons.storage_outlined,
      'test' => Icons.science_outlined,
      _ => Icons.code_outlined,
    };
  }
}

Color _riskLevelColor(RiskLevel risk) {
  return switch (risk) {
    RiskLevel.low => const Color(0xFF0F8F7F),
    RiskLevel.medium => const Color(0xFFB36B00),
    RiskLevel.high => const Color(0xFFBA2F3F),
  };
}

class _WorkflowStepStrip extends StatelessWidget {
  const _WorkflowStepStrip({required this.steps});

  final List<RoleWorkflowStep> steps;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final step in steps) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFF6F8FB),
                border: Border.all(color: const Color(0xFFD8E0EA)),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    step.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF142033),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    step.status,
                    style: const TextStyle(
                      color: Color(0xFF6D7C8F),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

class _WorkflowMeta extends StatelessWidget {
  const _WorkflowMeta({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF3F8),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF6D7C8F),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricStrip extends StatelessWidget {
  const _MetricStrip({required this.snapshot});

  final HomeSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final pendingTotal = snapshot.pendingActions.length;
    final projectPendingTotal = snapshot.projects.fold<int>(
      0,
      (total, project) => total + project.pendingCount,
    );
    final highRisk = snapshot.pendingActions
        .where((action) => action.risk == RiskLevel.high)
        .length;
    final metrics = [
      _MetricData(
        icon: Icons.rule_folder_outlined,
        value: '$projectPendingTotal',
        label: 'project actions',
      ),
      _MetricData(
        icon: Icons.chat_bubble_outline,
        value: '${snapshot.conversations.length}',
        label: 'recent conversations',
      ),
      _MetricData(
        icon: Icons.pending_actions_outlined,
        value: '$pendingTotal',
        label: 'pending approvals',
      ),
      _MetricData(
        icon: Icons.policy_outlined,
        value: '$highRisk',
        label: 'high risk blocks',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760 ? 4 : 2;
        return GridView.count(
          crossAxisCount: columns,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: columns == 4 ? 2.2 : 2.6,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final metric in metrics) _MetricTile(metric: metric),
          ],
        );
      },
    );
  }
}

class _MetricData {
  const _MetricData({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.metric});

  final _MetricData metric;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(13),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withAlpha(20),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(
              metric.icon,
              size: 18,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  metric.value,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF142033),
                  ),
                ),
                Text(
                  metric.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF5D6B7D),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityPanels extends StatelessWidget {
  const _ActivityPanels({required this.snapshot});

  final HomeSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useTwoColumns = constraints.maxWidth >= 720;
        final panels = [
          _SectionPanel(
            title: 'Recent Conversations',
            child: ConversationList(conversations: snapshot.conversations),
          ),
          _SectionPanel(
            title: 'Pending Actions',
            child: ActionList(actions: snapshot.pendingActions),
          ),
        ];

        if (!useTwoColumns) {
          return Column(
            children: [
              panels[0],
              const SizedBox(height: 18),
              panels[1],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: panels[0]),
            const SizedBox(width: 18),
            Expanded(child: panels[1]),
          ],
        );
      },
    );
  }
}

class _RightRail extends StatefulWidget {
  const _RightRail({
    super.key,
    required this.snapshot,
    required this.client,
    required this.localMemories,
    required this.localConfigSnapshot,
    required this.selectedModelProfile,
    required this.lastTaskIntent,
    required this.reasoningResolution,
    required this.localConfigDiscovery,
    required this.localToolTrustStore,
    required this.localApprovalDecisionStore,
    required this.onDecisionRecorded,
    required this.selectedProject,
    required this.selectedConversation,
  });

  final HomeSnapshot snapshot;
  final NativeDesktopClient client;
  final List<LocalMemoryEntry> localMemories;
  final LocalConfigDiscoverySnapshot? localConfigSnapshot;
  final AiModelProfile? selectedModelProfile;
  final HomeTaskIntent? lastTaskIntent;
  final LocalReasoningEffortResolution reasoningResolution;
  final LocalConfigDiscovery localConfigDiscovery;
  final LocalToolTrustStore localToolTrustStore;
  final LocalApprovalDecisionStore localApprovalDecisionStore;
  final VoidCallback onDecisionRecorded;
  final ProjectSummary? selectedProject;
  final ConversationSummary? selectedConversation;

  @override
  State<_RightRail> createState() => _RightRailState();
}

class _RightRailState extends State<_RightRail> {
  late Future<_PendingApprovalRailData> _approvalRailFuture;

  @override
  void initState() {
    super.initState();
    _approvalRailFuture = _loadApprovalRailData();
  }

  @override
  void didUpdateWidget(_RightRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot != widget.snapshot ||
        oldWidget.client != widget.client ||
        oldWidget.localMemories != widget.localMemories ||
        oldWidget.localConfigSnapshot != widget.localConfigSnapshot ||
        oldWidget.selectedModelProfile?.id != widget.selectedModelProfile?.id ||
        oldWidget.lastTaskIntent != widget.lastTaskIntent ||
        oldWidget.reasoningResolution.effectiveEffort !=
            widget.reasoningResolution.effectiveEffort ||
        oldWidget.localConfigDiscovery != widget.localConfigDiscovery ||
        oldWidget.localToolTrustStore != widget.localToolTrustStore ||
        oldWidget.localApprovalDecisionStore !=
            widget.localApprovalDecisionStore ||
        oldWidget.selectedProject?.id != widget.selectedProject?.id ||
        oldWidget.selectedConversation?.id != widget.selectedConversation?.id) {
      setState(() {
        _approvalRailFuture = _loadApprovalRailData();
      });
    }
  }

  Future<_PendingApprovalRailData> _loadApprovalRailData() async {
    final items = await _loadApprovalItems();
    final decisions =
        await widget.localApprovalDecisionStore.latestByApprovalItemId();
    return _PendingApprovalRailData(items: items, decisions: decisions);
  }

  Future<List<LocalPendingApprovalItem>> _loadApprovalItems() async {
    final localToolSources = await _loadLocalToolApprovalSources();
    final localPolicySources = [
      ...localToolSources,
      if (_localProviderRequestApprovalSource() case final source?) source,
    ];
    final project = widget.selectedProject;
    final conversation = widget.selectedConversation;
    if (project == null || conversation == null) {
      return buildLocalPendingApprovalItems(
        homeSnapshot: widget.snapshot,
        localPolicySources: localPolicySources,
      );
    }

    final diff = await _safeLoad(
      () => widget.client.loadDiffPreview(project.id, conversation.id),
    );
    final sqlDraft = await _safeLoad(
      () => widget.client.loadText2SqlDraft(project.id, conversation.id),
    );
    final testPlan = await _loadTestPlan(project, conversation);

    return buildLocalPendingApprovalItems(
      homeSnapshot: widget.snapshot,
      diff: diff,
      testPlan: testPlan,
      sqlDraft: sqlDraft,
      localPolicySources: localPolicySources,
    );
  }

  LocalPendingApprovalSource? _localProviderRequestApprovalSource() {
    final project = widget.selectedProject;
    final conversation = widget.selectedConversation;
    if (project == null || conversation == null) {
      return null;
    }
    final projectMemories = widget.localMemories
        .where((memory) => memory.projectId == project.id)
        .toList(growable: false);
    final memoryPreview = buildLocalMemoryInjectionPreview(
      projectId: project.id,
      conversationId: conversation.id,
      memories: projectMemories,
    );
    final contextPreview = buildLocalPromptContextAssemblyPreview(
      intent: widget.lastTaskIntent,
      selectedProject: project,
      selectedConversation: conversation,
      memoryPreview: memoryPreview,
      reasoningResolution: widget.reasoningResolution,
    );
    final requestDraftPreview = buildLocalPromptRequestDraftPreview(
      intent: widget.lastTaskIntent,
      selectedProject: project,
      selectedConversation: conversation,
      contextPreview: contextPreview,
      reasoningResolution: widget.reasoningResolution,
    );
    final providerDryRunPreview = buildLocalProviderAdapterDryRunPreview(
      requestDraft: requestDraftPreview,
      selectedModel: widget.selectedModelProfile,
      localConfig: widget.localConfigSnapshot,
      reasoningResolution: widget.reasoningResolution,
    );
    final gate = buildLocalProviderRequestApprovalGate(
      requestDraft: requestDraftPreview,
      providerDryRun: providerDryRunPreview,
      selectedModel: widget.selectedModelProfile,
    );
    final source = gate.pendingApprovalSource;
    if (source != null) {
      return source;
    }
    final intent = widget.lastTaskIntent;
    if (intent == null || intent.prompt.trim().isEmpty) {
      return null;
    }
    return LocalPendingApprovalSource(
      id: 'model_request_${project.id}_${conversation.id}',
      kind: LocalPendingApprovalKind.modelRequest,
      title: 'Model request approval preview',
      summary:
          'Provider request gate is staged but waiting for local readiness checks.',
      risk: gate.risk,
      source: 'ProviderRequestGate',
      blockedResource:
          widget.selectedModelProfile?.name ?? 'Local model route pending',
      evidenceSummary: gate.statusLabel,
      statusLabel: gate.statusLabel,
    );
  }

  Future<List<LocalPendingApprovalSource>>
      _loadLocalToolApprovalSources() async {
    final discovery = await _safeLoad(widget.localConfigDiscovery.discover);
    if (discovery == null) {
      return const <LocalPendingApprovalSource>[];
    }
    final trustPreferences = await _safeLoad(widget.localToolTrustStore.load) ??
        LocalToolTrustPreferences.empty();
    return buildLocalToolApprovalSources(
      discovery: discovery,
      trustPreferences: trustPreferences,
    );
  }

  Future<TestCommandExecutionPlan?> _loadTestPlan(
    ProjectSummary project,
    ConversationSummary conversation,
  ) async {
    final result = await _safeLoad(
      () => widget.client.loadTestCommandResult(project.id, conversation.id),
    );
    final command = result != null && result.commands.isNotEmpty
        ? result.commands.first.command
        : 'flutter test';
    final workingDirectory = result != null && result.commands.isNotEmpty
        ? result.commands.first.workingDirectory
        : project.path;
    return _safeLoad(
      () => widget.client.planTestCommandExecution(
        project.path,
        workingDirectory,
        command,
      ),
    );
  }

  Future<T?> _safeLoad<T>(Future<T> Function() load) async {
    try {
      return await load();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('loading local pending approval source'),
        ),
      );
      return null;
    }
  }

  Future<void> _recordLocalDecision(
    LocalPendingApprovalItem item,
    LocalApprovalDecision decision,
  ) async {
    if (!_canRecordLocalDecision(item.kind)) {
      return;
    }
    try {
      await widget.localApprovalDecisionStore.recordDecision(
        item: item,
        decision: decision,
        projectId: widget.selectedProject?.id ?? 'local',
        conversationId: widget.selectedConversation?.id ?? 'local',
        reason: 'Recorded from Home Pending Approvals rail.',
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _approvalRailFuture = _loadApprovalRailData();
      });
      widget.onDecisionRecorded();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'schemaplexai home',
          context: ErrorDescription('recording local approval decision'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FutureBuilder<_PendingApprovalRailData>(
              future: _approvalRailFuture,
              initialData: _PendingApprovalRailData(
                items: buildLocalPendingApprovalItems(
                  homeSnapshot: widget.snapshot,
                ),
                decisions: const <String, LocalApprovalDecisionRecord>{},
              ),
              builder: (context, snapshot) {
                final data = snapshot.data ??
                    const _PendingApprovalRailData(
                      items: <LocalPendingApprovalItem>[],
                      decisions: <String, LocalApprovalDecisionRecord>{},
                    );
                return _RightRailSection(
                  title: 'Pending Approvals',
                  child: _PendingApprovalsRail(
                    items: data.items,
                    decisions: data.decisions,
                    onDecision: _recordLocalDecision,
                  ),
                );
              },
            ),
            const Divider(height: 1),
            _RightRailSection(
              title: 'Execution Trace',
              child: Column(
                children: [
                  _TraceStep(
                    label: 'Plan',
                    detail:
                        '${widget.snapshot.projects.length} projects in scope',
                    status: 'Done',
                    color: const Color(0xFF0F8F7F),
                  ),
                  _TraceStep(
                    label: 'Approval Gate',
                    detail:
                        '${widget.snapshot.pendingActions.length} actions waiting',
                    status: 'Waiting',
                    color: const Color(0xFFB36B00),
                  ),
                  _TraceStep(
                    label: 'Verify',
                    detail: 'Flutter test command ready',
                    status: 'Queued',
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            const _RightRailSection(
              title: 'Policy',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Filesystem writes, shell commands, SQL execution, MCP/Skill trust, model config imports, and memory promotion stay local and require explicit review.',
                    style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
                  ),
                  SizedBox(height: 10),
                  _ApprovalCoverageWrap(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingApprovalRailData {
  const _PendingApprovalRailData({
    required this.items,
    required this.decisions,
  });

  final List<LocalPendingApprovalItem> items;
  final Map<String, LocalApprovalDecisionRecord> decisions;
}

class _PendingApprovalsRail extends StatelessWidget {
  const _PendingApprovalsRail({
    required this.items,
    required this.decisions,
    required this.onDecision,
  });

  final List<LocalPendingApprovalItem> items;
  final Map<String, LocalApprovalDecisionRecord> decisions;
  final Future<void> Function(LocalPendingApprovalItem, LocalApprovalDecision)
      onDecision;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _StatusPill(
              label: '${items.length} local',
              color: const Color(0xFF2457D6),
            ),
            const _StatusPill(
              label: 'Local preview only',
              color: Color(0xFF6D7C8F),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const Text(
            'No local approval evidence is waiting.',
            style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
          )
        else
          for (final item in items) ...[
            _PendingApprovalRow(
              item: item,
              decision: decisions[item.id],
              onDecision: onDecision,
            ),
            if (item != items.last) const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _PendingApprovalRow extends StatelessWidget {
  const _PendingApprovalRow({
    required this.item,
    required this.decision,
    required this.onDecision,
  });

  final LocalPendingApprovalItem item;
  final LocalApprovalDecisionRecord? decision;
  final Future<void> Function(LocalPendingApprovalItem, LocalApprovalDecision)
      onDecision;

  @override
  Widget build(BuildContext context) {
    final decisionRecord = decision;
    final riskColor = _approvalRiskColor(item.risk);
    final statusColor = decisionRecord == null
        ? riskColor
        : _localApprovalDecisionColor(decisionRecord.decision);
    final statusLabel = decisionRecord == null
        ? item.statusLabel
        : localApprovalDecisionLabel(decisionRecord.decision);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FB),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: const Color(0xFFD8E0EA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  localPendingApprovalKindLabel(item.kind),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              _StatusPill(label: statusLabel, color: statusColor),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            item.blockedResource,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 11),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _MiniPill(label: item.risk.name, color: riskColor),
              _MiniPill(label: item.source, color: const Color(0xFF2457D6)),
              if (decisionRecord != null)
                const _MiniPill(
                  label: 'Local decision only',
                  color: Color(0xFF6D7C8F),
                )
              else if (item.previewOnly)
                const _MiniPill(
                  label: 'Local preview only',
                  color: Color(0xFF6D7C8F),
                ),
            ],
          ),
          if (item.evidenceSummary.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              item.evidenceSummary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 11),
            ),
          ],
          if (decisionRecord == null) ...[
            const SizedBox(height: 8),
            if (_canRecordLocalDecision(item.kind))
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _ApprovalDecisionButton(
                    label: 'Approve once',
                    color: const Color(0xFF0F8F7F),
                    onPressed: () => unawaited(
                      onDecision(item, LocalApprovalDecision.approved),
                    ),
                  ),
                  _ApprovalDecisionButton(
                    label: 'Reject once',
                    color: const Color(0xFFBA2F3F),
                    onPressed: () => unawaited(
                      onDecision(item, LocalApprovalDecision.rejected),
                    ),
                  ),
                ],
              )
            else
              const _MiniPill(
                label: 'Decision unavailable',
                color: Color(0xFF6D7C8F),
              ),
          ],
        ],
      ),
    );
  }
}

class _ApprovalDecisionButton extends StatelessWidget {
  const _ApprovalDecisionButton({
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        textStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
        ),
      ),
      child: Text(label),
    );
  }
}

class _ApprovalCoverageWrap extends StatelessWidget {
  const _ApprovalCoverageWrap();

  @override
  Widget build(BuildContext context) {
    const items = [
      'File writes',
      'Shell commands',
      'SQL',
      'MCP/Skill',
      'Model config',
      'Memory',
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final item in items)
          _MiniPill(label: item, color: const Color(0xFF2457D6)),
      ],
    );
  }
}

class _MiniPill extends StatelessWidget {
  const _MiniPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(18),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

Color _approvalRiskColor(RiskLevel risk) {
  return switch (risk) {
    RiskLevel.low => const Color(0xFF0F8F7F),
    RiskLevel.medium => const Color(0xFFB36B00),
    RiskLevel.high => const Color(0xFFBA2F3F),
  };
}

Color _localApprovalDecisionColor(LocalApprovalDecision decision) {
  return switch (decision) {
    LocalApprovalDecision.approved => const Color(0xFF0F8F7F),
    LocalApprovalDecision.rejected => const Color(0xFFBA2F3F),
  };
}

bool _canRecordLocalDecision(LocalPendingApprovalKind kind) {
  return switch (kind) {
    LocalPendingApprovalKind.fileWrite ||
    LocalPendingApprovalKind.shellTest ||
    LocalPendingApprovalKind.modelRequest =>
      true,
    LocalPendingApprovalKind.sqlWrite ||
    LocalPendingApprovalKind.mcpSkill ||
    LocalPendingApprovalKind.modelConfig ||
    LocalPendingApprovalKind.memory ||
    LocalPendingApprovalKind.legacy =>
      false,
  };
}

class _RightRailSection extends StatelessWidget {
  const _RightRailSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(title),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _TraceStep extends StatelessWidget {
  const _TraceStep({
    required this.label,
    required this.detail,
    required this.status,
    required this.color,
  });

  final String label;
  final String detail;
  final String status;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StatusPill(label: status, color: color),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF142033),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(
                    color: Color(0xFF5D6B7D),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SectionPanel extends StatelessWidget {
  const _SectionPanel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(title),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final panel = Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
    return ClipRRect(borderRadius: BorderRadius.circular(8), child: panel);
  }
}
