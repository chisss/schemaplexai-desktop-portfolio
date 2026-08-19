import 'dart:async';

import 'package:flutter/material.dart';
import 'package:schemaplexai_desktop/features/home/home_snapshot.dart';
import 'package:schemaplexai_desktop/features/settings/local_config_discovery.dart';
import 'package:schemaplexai_desktop/features/settings/local_model_route_planner.dart';
import 'package:schemaplexai_desktop/features/settings/local_settings_store.dart';
import 'package:schemaplexai_desktop/features/settings/local_tool_trust_store.dart';
import 'package:schemaplexai_desktop/native/native_desktop_client.dart';
import 'package:schemaplexai_desktop/shared/widgets/section_title.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.client,
    this.settingsStore = const LocalSettingsStore(),
    this.localConfigDiscovery = const LocalConfigDiscovery(),
    this.localToolTrustStore = const LocalToolTrustStore(),
    required this.selectedProject,
  });

  final NativeDesktopClient client;
  final LocalSettingsStore settingsStore;
  final LocalConfigDiscovery localConfigDiscovery;
  final LocalToolTrustStore localToolTrustStore;
  final ProjectSummary? selectedProject;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final Future<ModelRuntimeSnapshot> _modelRuntimeFuture;
  late final Future<LocalConfigDiscoverySnapshot> _localConfigFuture;
  var _modelProvider = 'model-gpt-41';
  var _reasoningEffort = 'medium';
  var _riskThreshold = 'Medium and above';
  var _inlineExecution = true;
  var _bridgeFallback = true;
  var _requireFileApproval = true;
  var _requireShellApproval = true;
  var _requireSqlApproval = true;
  var _enableIndexing = true;
  var _enableTelemetry = false;
  var _disabledModelIds = <String>{};
  var _toolTrustPreferences = LocalToolTrustPreferences.empty();

  @override
  void initState() {
    super.initState();
    _modelRuntimeFuture = widget.client.loadModelRuntimeSnapshot();
    _localConfigFuture = widget.localConfigDiscovery.discover();
    unawaited(_loadSettings());
    unawaited(_loadToolTrust());
  }

  Future<void> _loadSettings() async {
    final preferences = await widget.settingsStore.load();
    if (!mounted) {
      return;
    }
    setState(() => _applyPreferences(preferences));
  }

  Future<void> _loadToolTrust() async {
    final preferences = await widget.localToolTrustStore.load();
    if (!mounted) {
      return;
    }
    setState(() {
      _toolTrustPreferences = preferences;
    });
  }

  void _applyPreferences(LocalSettingsPreferences preferences) {
    _modelProvider = preferences.modelProvider;
    _reasoningEffort = preferences.reasoningEffort;
    _riskThreshold = preferences.riskThreshold;
    _inlineExecution = preferences.inlineExecution;
    _bridgeFallback = preferences.bridgeFallback;
    _requireFileApproval = preferences.requireFileApproval;
    _requireShellApproval = preferences.requireShellApproval;
    _requireSqlApproval = preferences.requireSqlApproval;
    _enableIndexing = preferences.enableIndexing;
    _enableTelemetry = preferences.enableTelemetry;
    _disabledModelIds = {...preferences.disabledModelIds};
  }

  LocalSettingsPreferences _currentPreferences() {
    return LocalSettingsPreferences(
      modelProvider: _modelProvider,
      reasoningEffort: _reasoningEffort,
      riskThreshold: _riskThreshold,
      inlineExecution: _inlineExecution,
      bridgeFallback: _bridgeFallback,
      requireFileApproval: _requireFileApproval,
      requireShellApproval: _requireShellApproval,
      requireSqlApproval: _requireSqlApproval,
      enableIndexing: _enableIndexing,
      enableTelemetry: _enableTelemetry,
      disabledModelIds: Set.unmodifiable(_disabledModelIds),
    );
  }

  void _updateAndPersist(VoidCallback update) {
    setState(update);
    try {
      unawaited(
        widget.settingsStore
            .save(_currentPreferences())
            .catchError(_handleSettingsSaveFailure),
      );
    } catch (error, stackTrace) {
      _handleSettingsSaveFailure(error, stackTrace);
    }
  }

  void _handleSettingsSaveFailure(Object error, StackTrace stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'schemaplexai_desktop',
        context: ErrorDescription('saving local settings preferences'),
      ),
    );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Unable to save local settings')),
    );
  }

  Future<void> _handleMcpTrustChanged(String id, bool trusted) async {
    try {
      final preferences =
          await widget.localToolTrustStore.setMcpServerTrusted(id, trusted);
      if (!mounted) {
        return;
      }
      setState(() {
        _toolTrustPreferences = preferences;
      });
    } catch (error, stackTrace) {
      _handleToolTrustSaveFailure(error, stackTrace);
    }
  }

  Future<void> _handleSkillTrustChanged(String id, bool trusted) async {
    try {
      final preferences =
          await widget.localToolTrustStore.setSkillTrusted(id, trusted);
      if (!mounted) {
        return;
      }
      setState(() {
        _toolTrustPreferences = preferences;
      });
    } catch (error, stackTrace) {
      _handleToolTrustSaveFailure(error, stackTrace);
    }
  }

  void _handleToolTrustSaveFailure(Object error, StackTrace stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'schemaplexai_desktop',
        context: ErrorDescription('saving local tool trust preferences'),
      ),
    );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Unable to save local tool trust')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ModelRuntimeSnapshot>(
      future: _modelRuntimeFuture,
      builder: (context, snapshot) {
        final modelRuntime = snapshot.data;
        return Column(
          key: const Key('settings-page'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SettingsOverview(
              modelProvider: _modelProvider,
              reasoningEffort: _reasoningEffort,
              modelRuntime: modelRuntime,
              riskThreshold: _riskThreshold,
              inlineExecution: _inlineExecution,
              runtimeMode: widget.client.runtimeMode,
            ),
            const SizedBox(height: 14),
            _RuntimePanel(
              modelProvider: _modelProvider,
              reasoningEffort: _reasoningEffort,
              modelRuntime: modelRuntime,
              inlineExecution: _inlineExecution,
              bridgeFallback: _bridgeFallback,
              onModelProviderChanged: (value) {
                if (value == null) {
                  return;
                }
                _updateAndPersist(() => _modelProvider = value);
              },
              onReasoningEffortChanged: (value) {
                if (value == null) {
                  return;
                }
                _updateAndPersist(() => _reasoningEffort = value);
              },
              onInlineExecutionChanged: (value) {
                _updateAndPersist(() => _inlineExecution = value);
              },
              onBridgeFallbackChanged: (value) {
                _updateAndPersist(() => _bridgeFallback = value);
              },
            ),
            const SizedBox(height: 14),
            if (modelRuntime == null)
              const _ModelRuntimeLoadingPanel()
            else
              _ModelRuntimePanel(
                snapshot: modelRuntime,
                disabledModelIds: _disabledModelIds,
                onModelEnabledChanged: _handleModelEnabledChanged,
              ),
            const SizedBox(height: 14),
            _LocalConfigurationPreview(
              client: widget.client,
              discoveryFuture: _localConfigFuture,
              toolTrustPreferences: _toolTrustPreferences,
              onMcpTrustChanged: _handleMcpTrustChanged,
              onSkillTrustChanged: _handleSkillTrustChanged,
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final twoColumns = constraints.maxWidth >= 760;
                final panels = [
                  _SafetyPanel(
                    riskThreshold: _riskThreshold,
                    requireFileApproval: _requireFileApproval,
                    requireShellApproval: _requireShellApproval,
                    requireSqlApproval: _requireSqlApproval,
                    onRiskThresholdChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      _updateAndPersist(() => _riskThreshold = value);
                    },
                    onFileApprovalChanged: (value) {
                      _updateAndPersist(() => _requireFileApproval = value);
                    },
                    onShellApprovalChanged: (value) {
                      _updateAndPersist(() => _requireShellApproval = value);
                    },
                    onSqlApprovalChanged: (value) {
                      _updateAndPersist(() => _requireSqlApproval = value);
                    },
                  ),
                  _WorkspacePanel(
                    selectedProject: widget.selectedProject,
                    enableIndexing: _enableIndexing,
                    enableTelemetry: _enableTelemetry,
                    onIndexingChanged: (value) {
                      _updateAndPersist(() => _enableIndexing = value);
                    },
                    onTelemetryChanged: (value) {
                      _updateAndPersist(() => _enableTelemetry = value);
                    },
                  ),
                ];

                if (!twoColumns) {
                  return Column(
                    children: [
                      panels[0],
                      const SizedBox(height: 14),
                      panels[1],
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: panels[0]),
                    const SizedBox(width: 14),
                    Expanded(child: panels[1]),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  void _handleModelEnabledChanged(String modelId, bool enabled) {
    _updateAndPersist(() {
      final nextDisabledModelIds = {..._disabledModelIds};
      if (enabled) {
        nextDisabledModelIds.remove(modelId);
      } else {
        nextDisabledModelIds.add(modelId);
      }
      _disabledModelIds = nextDisabledModelIds;
    });
  }
}

class SettingsStatusRail extends StatelessWidget {
  const SettingsStatusRail({
    super.key,
    required this.selectedProject,
    required this.runtimeMode,
  });

  final ProjectSummary? selectedProject;
  final NativeRuntimeMode runtimeMode;

  @override
  Widget build(BuildContext context) {
    final bridgeStatus = _bridgeStatusFor(runtimeMode);
    return _SettingsPanel(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SettingsRailSection(
              title: 'Runtime Health',
              child: Column(
                children: [
                  const _StatusRow(
                    icon: Icons.desktop_mac_outlined,
                    label: 'macOS target',
                    value: 'Ready',
                    color: Color(0xFF0F8F7F),
                  ),
                  _StatusRow(
                    icon: Icons.memory_outlined,
                    label: 'Rust bridge',
                    value: bridgeStatus.label,
                    color: bridgeStatus.color,
                  ),
                  const _StatusRow(
                    icon: Icons.verified_user_outlined,
                    label: 'Approvals',
                    value: 'Required',
                    color: Color(0xFF2457D6),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            _SettingsRailSection(
              title: 'Workspace',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    selectedProject?.name ?? 'No project selected',
                    style: const TextStyle(
                      color: Color(0xFF142033),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    selectedProject?.path ?? 'Select a project from Home',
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
      ),
    );
  }
}

class _BridgeStatusData {
  const _BridgeStatusData({required this.label, required this.color});

  final String label;
  final Color color;
}

_BridgeStatusData _bridgeStatusFor(NativeRuntimeMode mode) {
  return switch (mode) {
    NativeRuntimeMode.nativeBridge => const _BridgeStatusData(
        label: 'Native',
        color: Color(0xFF0F8F7F),
      ),
    NativeRuntimeMode.sampleFallback => const _BridgeStatusData(
        label: 'Fallback',
        color: Color(0xFFB36B00),
      ),
    NativeRuntimeMode.pending => const _BridgeStatusData(
        label: 'Pending',
        color: Color(0xFF5D6B7D),
      ),
  };
}

class _SettingsOverview extends StatelessWidget {
  const _SettingsOverview({
    required this.modelProvider,
    required this.reasoningEffort,
    required this.modelRuntime,
    required this.riskThreshold,
    required this.inlineExecution,
    required this.runtimeMode,
  });

  final String modelProvider;
  final String reasoningEffort;
  final ModelRuntimeSnapshot? modelRuntime;
  final String riskThreshold;
  final bool inlineExecution;
  final NativeRuntimeMode runtimeMode;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final selectedModel = modelRuntime?.modelById(modelProvider);
    final bridgeStatus = _bridgeStatusFor(runtimeMode);
    final signals = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _OverviewSignal(
          label: 'Model',
          value: selectedModel?.name ?? modelProvider,
          color: colorScheme.primary,
        ),
        _OverviewSignal(
          label: 'Route',
          value: modelRuntime?.activeRouteName ?? 'Loading',
          color: const Color(0xFF556B8E),
        ),
        _OverviewSignal(
          label: 'Reasoning',
          value: _reasoningEffortLabel(reasoningEffort),
          color: const Color(0xFF8A5A00),
        ),
        _OverviewSignal(
          label: 'Execution',
          value: inlineExecution ? 'Inline' : 'Queued',
          color: const Color(0xFF0F8F7F),
        ),
        _OverviewSignal(
          label: 'Bridge',
          value: bridgeStatus.label,
          color: bridgeStatus.color,
        ),
        _OverviewSignal(
          label: 'Approval',
          value: riskThreshold,
          color: const Color(0xFFBA2F3F),
        ),
      ],
    );

    return _SettingsPanel(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final copy = const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Local Runtime Profile',
                style: TextStyle(
                  color: Color(0xFF2457D6),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Desktop execution controls',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF142033),
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Model routing, bridge fallback, approval thresholds, and workspace data stay local-first.',
                style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
              ),
            ],
          );

          if (constraints.maxWidth < 700) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                copy,
                const SizedBox(height: 14),
                signals,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: copy),
              const SizedBox(width: 20),
              SizedBox(width: 330, child: signals),
            ],
          );
        },
      ),
    );
  }
}

class _OverviewSignal extends StatelessWidget {
  const _OverviewSignal({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _RuntimePanel extends StatelessWidget {
  const _RuntimePanel({
    required this.modelProvider,
    required this.reasoningEffort,
    required this.modelRuntime,
    required this.inlineExecution,
    required this.bridgeFallback,
    required this.onModelProviderChanged,
    required this.onReasoningEffortChanged,
    required this.onInlineExecutionChanged,
    required this.onBridgeFallbackChanged,
  });

  final String modelProvider;
  final String reasoningEffort;
  final ModelRuntimeSnapshot? modelRuntime;
  final bool inlineExecution;
  final bool bridgeFallback;
  final ValueChanged<String?> onModelProviderChanged;
  final ValueChanged<String?> onReasoningEffortChanged;
  final ValueChanged<bool> onInlineExecutionChanged;
  final ValueChanged<bool> onBridgeFallbackChanged;

  @override
  Widget build(BuildContext context) {
    final modelItems = modelRuntime == null
        ? const [
            DropdownMenuItem(
              value: 'model-gpt-41',
              child: Text('GPT-4.1 Turbo'),
            ),
          ]
        : [
            for (final model in modelRuntime!.models)
              DropdownMenuItem(
                value: model.id,
                child: Text(model.name),
              ),
          ];
    return _SettingsPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Model & Runtime'),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: modelProvider,
            decoration: const InputDecoration(labelText: 'Default model route'),
            items: modelItems,
            onChanged: onModelProviderChanged,
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const Key('settings-reasoning-effort'),
            initialValue: reasoningEffort,
            decoration:
                const InputDecoration(labelText: 'Default reasoning effort'),
            items: const [
              DropdownMenuItem(value: 'low', child: Text('Quick')),
              DropdownMenuItem(value: 'medium', child: Text('Balanced')),
              DropdownMenuItem(value: 'high', child: Text('Deep')),
            ],
            onChanged: onReasoningEffortChanged,
          ),
          const SizedBox(height: 8),
          _SettingsSwitch(
            key: const Key('settings-inline-execution'),
            title: 'Inline Execution',
            subtitle:
                'Run the first local execution path inside the desktop runtime.',
            value: inlineExecution,
            onChanged: onInlineExecutionChanged,
          ),
          _SettingsSwitch(
            key: const Key('settings-bridge-fallback'),
            title: 'Sample fallback',
            subtitle:
                'Use sample data when the native bridge framework is not bundled.',
            value: bridgeFallback,
            onChanged: onBridgeFallbackChanged,
          ),
        ],
      ),
    );
  }
}

class _ModelRuntimeLoadingPanel extends StatelessWidget {
  const _ModelRuntimeLoadingPanel();

  @override
  Widget build(BuildContext context) {
    return const _SettingsPanel(
      padding: EdgeInsets.all(14),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 10),
          Text(
            'Loading local model runtime...',
            style: TextStyle(
              color: Color(0xFF5D6B7D),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LocalConfigurationPreview extends StatelessWidget {
  const _LocalConfigurationPreview({
    required this.client,
    required this.discoveryFuture,
    required this.toolTrustPreferences,
    required this.onMcpTrustChanged,
    required this.onSkillTrustChanged,
  });

  final NativeDesktopClient client;
  final Future<LocalConfigDiscoverySnapshot> discoveryFuture;
  final LocalToolTrustPreferences toolTrustPreferences;
  final void Function(String id, bool trusted) onMcpTrustChanged;
  final void Function(String id, bool trusted) onSkillTrustChanged;

  Widget _mcpTrustRow(LocalDiscoveredMcpServer server) {
    final trustId = localMcpServerTrustId(server);
    final trusted = toolTrustPreferences.trustedMcpServerIds.contains(trustId);
    return _LocalToolTrustRow(
      key: Key('settings-trust-mcp-${_localToolKeySegment(server.name)}'),
      name: server.name,
      detail: 'MCP ${server.transport} ${server.riskLabel}',
      trusted: trusted,
      launchDryRunFuture: client.dryRunMcpLaunch(
        serverName: server.name,
        transport: server.transport,
        commandLabel: server.commandLabel,
        urlHost: server.urlHost,
        toolCount: server.toolCount,
        riskLabel: server.riskLabel,
        sourcePath: server.sourcePath,
        trustedLocally: trusted,
      ),
      onChanged: (trusted) => onMcpTrustChanged(trustId, trusted),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LocalConfigDiscoverySnapshot>(
      future: discoveryFuture,
      builder: (context, snapshot) {
        final discovery = snapshot.data;
        final installed = discovery?.installed ?? false;
        final providers =
            discovery?.currentProviders ?? const <String, String>{};
        final skills = discovery?.skills ?? const <LocalDiscoveredSkill>[];
        final mcpServers =
            discovery?.mcpServers ?? const <LocalDiscoveredMcpServer>[];
        final firstSkills =
            skills.take(3).map((skill) => skill.name).join(', ');
        final skillLabel =
            firstSkills.isEmpty ? 'No local skills found' : firstSkills;
        final firstMcpServers = mcpServers.take(3).toList(growable: false);

        return _SettingsPanel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                      child: SectionTitle('Local Configuration Preview')),
                  _SettingsPill(
                    label: installed
                        ? 'cc-switch detected'
                        : 'cc-switch not found',
                    color: installed
                        ? const Color(0xFF0F8F7F)
                        : const Color(0xFF5D6B7D),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _LocalConfigSignal(
                    label: 'Claude provider ${providers['claude'] ?? '-'}',
                  ),
                  _LocalConfigSignal(
                    label: 'Codex provider ${providers['codex'] ?? '-'}',
                  ),
                  _LocalConfigSignal(
                    label: 'Gemini provider ${providers['gemini'] ?? '-'}',
                  ),
                  _LocalConfigSignal(
                    label:
                        'Local proxy ${(discovery?.localProxyEnabled ?? false) ? 'on' : 'off'}',
                  ),
                  _LocalConfigSignal(
                    label:
                        'Failover ${(discovery?.failoverEnabled ?? false) ? 'on' : 'off'}',
                  ),
                  _LocalConfigSignal(label: 'Skills ${skills.length}'),
                  _LocalConfigSignal(label: 'MCP Servers ${mcpServers.length}'),
                  for (final server in firstMcpServers)
                    _LocalConfigSignal(
                      label:
                          '${server.name} ${server.transport} ${server.riskLabel}',
                    ),
                  _LocalConfigSignal(
                    label: (discovery?.databaseCatalogPresent ?? false)
                        ? 'MCP/model catalog detected'
                        : 'MCP/model catalog not found',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                skillLabel,
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              const SectionTitle('Local Tool Trust'),
              const SizedBox(height: 8),
              if (mcpServers.isEmpty && skills.isEmpty)
                const Text(
                  'No local tools awaiting trust.',
                  style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
                )
              else ...[
                for (final server in mcpServers) _mcpTrustRow(server),
                for (final skill in skills)
                  _LocalToolTrustRow(
                    key: Key(
                        'settings-trust-skill-${_localToolKeySegment(skill.name)}'),
                    name: skill.name,
                    detail: 'Skill ${skill.description}',
                    trusted: toolTrustPreferences.trustedSkillIds
                        .contains(localSkillTrustId(skill)),
                    onChanged: (trusted) => onSkillTrustChanged(
                      localSkillTrustId(skill),
                      trusted,
                    ),
                  ),
              ],
              const SizedBox(height: 6),
              const Text(
                'MCP servers are not launched in preview mode.',
                style: TextStyle(
                  color: Color(0xFFB36B00),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Secrets are not imported in preview mode.',
                style: TextStyle(
                  color: Color(0xFFB36B00),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LocalToolTrustRow extends StatelessWidget {
  const _LocalToolTrustRow({
    super.key,
    required this.name,
    required this.detail,
    required this.trusted,
    required this.onChanged,
    this.launchDryRunFuture,
  });

  final String name;
  final String detail;
  final bool trusted;
  final ValueChanged<bool> onChanged;
  final Future<ExecutorDryRunResult>? launchDryRunFuture;

  @override
  Widget build(BuildContext context) {
    final state = trusted ? 'Trusted locally' : 'Preview only';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$name $state',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF5D6B7D),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (launchDryRunFuture != null) ...[
                  const SizedBox(height: 2),
                  FutureBuilder<ExecutorDryRunResult>(
                    future: launchDryRunFuture,
                    builder: (context, snapshot) {
                      final result = snapshot.data;
                      final status = result == null
                          ? 'Checking launch policy'
                          : _mcpLaunchDryRunLabel(result);
                      final boundary = result?.safetyBoundary ??
                          'No MCP process is launched in P2 dry-run mode.';
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Launch dry-run: $status',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF2F5F8F),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            boundary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF7A5C1E),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch(value: trusted, onChanged: onChanged),
        ],
      ),
    );
  }
}

String _mcpLaunchDryRunLabel(ExecutorDryRunResult result) {
  return switch (result.decision) {
    ExecutorDryRunDecision.wouldExecute => 'Would launch later',
    ExecutorDryRunDecision.waitingForApproval => 'Waiting for trust',
    ExecutorDryRunDecision.blockedByPolicy => 'Blocked by policy',
    ExecutorDryRunDecision.blockedByRejection => 'Rejected locally',
  };
}

String _localToolKeySegment(String value) {
  final normalized = value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
      .replaceAll(RegExp(r'-+'), '-');
  return normalized.isEmpty ? 'tool' : normalized;
}

class _LocalConfigSignal extends StatelessWidget {
  const _LocalConfigSignal({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FB),
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF142033),
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ModelRuntimePanel extends StatelessWidget {
  const _ModelRuntimePanel({
    required this.snapshot,
    required this.disabledModelIds,
    required this.onModelEnabledChanged,
  });

  final ModelRuntimeSnapshot snapshot;
  final Set<String> disabledModelIds;
  final void Function(String modelId, bool enabled) onModelEnabledChanged;

  @override
  Widget build(BuildContext context) {
    final route = snapshot.activeRoute;
    final primaryModel = snapshot.modelById(route?.primaryModelId ?? '');
    final fallbackModels = route == null
        ? const <AiModelProfile>[]
        : [
            for (final modelId in route.fallbackModelIds)
              if (snapshot.modelById(modelId) != null)
                snapshot.modelById(modelId)!,
          ];

    return _SettingsPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Model Route'),
          const SizedBox(height: 12),
          _RouteSummary(
            route: route,
            primaryModel: primaryModel,
            fallbackModels: fallbackModels,
          ),
          if (snapshot.routes.isNotEmpty) ...[
            const SizedBox(height: 12),
            _RouteCatalogSection(snapshot: snapshot),
          ],
          const SizedBox(height: 12),
          _RouteDecisionPreviewSection(
            snapshot: snapshot,
            disabledModelIds: disabledModelIds,
          ),
          const SizedBox(height: 12),
          _BudgetAdmissionSection(snapshot: snapshot),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns = constraints.maxWidth >= 820;
              final rows = [
                for (final model in snapshot.models)
                  _ModelProfileRow(
                    model: model,
                    enabled: !disabledModelIds.contains(model.id),
                    onEnabledChanged: (enabled) {
                      onModelEnabledChanged(model.id, enabled);
                    },
                  ),
              ];
              if (!twoColumns) {
                return Column(
                  children: [
                    for (final row in rows) ...[
                      row,
                      if (row != rows.last) const SizedBox(height: 8),
                    ],
                  ],
                );
              }
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final row in rows)
                    SizedBox(
                      width: (constraints.maxWidth - 10) / 2,
                      child: row,
                    ),
                ],
              );
            },
          ),
          if (snapshot.groups.isNotEmpty) ...[
            const SizedBox(height: 14),
            _ModelGroupsSection(snapshot: snapshot),
          ],
        ],
      ),
    );
  }
}

class _RouteSummary extends StatelessWidget {
  const _RouteSummary({
    required this.route,
    required this.primaryModel,
    required this.fallbackModels,
  });

  final AiModelRoutePlan? route;
  final AiModelProfile? primaryModel;
  final List<AiModelProfile> fallbackModels;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF3F8),
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  route?.name ?? 'No active route',
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              _SettingsPill(
                label: route?.status ?? 'missing',
                color: route == null
                    ? const Color(0xFF5D6B7D)
                    : const Color(0xFF0F8F7F),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            route?.triggerSummary ??
                'Add a local route chain before enabling strict execution.',
            style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (primaryModel != null)
                _RouteModelChip(
                  label: 'Primary',
                  model: primaryModel!,
                  color: Theme.of(context).colorScheme.primary,
                ),
              for (final model in fallbackModels)
                _RouteModelChip(
                  label: 'Fallback',
                  model: model,
                  color: const Color(0xFFB36B00),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RouteCatalogSection extends StatelessWidget {
  const _RouteCatalogSection({required this.snapshot});

  final ModelRuntimeSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Route Catalog'),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 820;
            final cards = [
              for (final route in snapshot.routes)
                _RouteCatalogCard(route: route, snapshot: snapshot),
            ];
            if (!twoColumns) {
              return Column(
                children: [
                  for (final card in cards) ...[
                    card,
                    if (card != cards.last) const SizedBox(height: 8),
                  ],
                ],
              );
            }
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final card in cards)
                  SizedBox(
                    width: (constraints.maxWidth - 10) / 2,
                    child: card,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _RouteCatalogCard extends StatelessWidget {
  const _RouteCatalogCard({required this.route, required this.snapshot});

  final AiModelRoutePlan route;
  final ModelRuntimeSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final primaryModel = snapshot.modelById(route.primaryModelId);
    final fallbackModels = [
      for (final modelId in route.fallbackModelIds)
        if (snapshot.modelById(modelId) != null) snapshot.modelById(modelId)!,
    ];
    final isActive = route.id == snapshot.activeRouteId;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFFF6F8FB) : Colors.white,
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  route.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              _SettingsPill(
                label: isActive ? 'active route' : route.status,
                color: isActive
                    ? Theme.of(context).colorScheme.primary
                    : const Color(0xFF0F8F7F),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Match: ${route.matchDimension}',
            style: const TextStyle(
              color: Color(0xFF5D6B7D),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            route.triggerSummary,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF5D6B7D),
              fontSize: 12,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (primaryModel != null)
                _RouteModelChip(
                  label: 'Primary',
                  model: primaryModel,
                  color: Theme.of(context).colorScheme.primary,
                ),
              for (final model in fallbackModels)
                _RouteModelChip(
                  label: 'Fallback',
                  model: model,
                  color: const Color(0xFFB36B00),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RouteDecisionPreviewSection extends StatelessWidget {
  const _RouteDecisionPreviewSection({
    required this.snapshot,
    required this.disabledModelIds,
  });

  final ModelRuntimeSnapshot snapshot;
  final Set<String> disabledModelIds;

  @override
  Widget build(BuildContext context) {
    final disabledModels = [
      for (final modelId in disabledModelIds)
        if (snapshot.modelById(modelId) != null) snapshot.modelById(modelId)!,
    ];
    final activeDisabledModelIds =
        disabledModels.map((model) => model.id).toSet();
    final availableCount = snapshot.models.length - disabledModels.length;
    final disabledLabel = disabledModels.isEmpty
        ? 'Disabled locally: None'
        : 'Disabled locally: ${disabledModels.map((model) => model.name).join(', ')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Route Decision Preview'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF6F8FB),
            border: Border.all(color: const Color(0xFFD8E0EA)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Available models $availableCount/${snapshot.models.length}',
                      style: const TextStyle(
                        color: Color(0xFF142033),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  _SettingsPill(
                    label: disabledModels.isEmpty ? 'all enabled' : 'local',
                    color: disabledModels.isEmpty
                        ? const Color(0xFF0F8F7F)
                        : const Color(0xFFB36B00),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                disabledLabel,
                style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
              ),
              const SizedBox(height: 4),
              const Text(
                'Local planner uses snapshot metrics; unhealthy threshold is error >= 20% or P95 >= 30s.',
                style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 11),
              ),
              const SizedBox(height: 10),
              Column(
                children: [
                  for (final route in snapshot.routes) ...[
                    _RouteDecisionRow(
                      route: route,
                      snapshot: snapshot,
                      disabledModelIds: activeDisabledModelIds,
                    ),
                    if (route != snapshot.routes.last)
                      const SizedBox(height: 6),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RouteDecisionRow extends StatelessWidget {
  const _RouteDecisionRow({
    required this.route,
    required this.snapshot,
    required this.disabledModelIds,
  });

  final AiModelRoutePlan route;
  final ModelRuntimeSnapshot snapshot;
  final Set<String> disabledModelIds;

  @override
  Widget build(BuildContext context) {
    final plan = LocalModelRoutePlanner.plan(
      route: route,
      snapshot: snapshot,
      disabledModelIds: disabledModelIds,
    );
    final status = plan.statusLabel;
    final color = _routePlanColor(plan.status);
    final skippedDisabledLabel = plan.skippedDisabledModelNames.isEmpty
        ? null
        : 'Skipped disabled: ${plan.skippedDisabledModelNames.join(', ')}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${route.name} $status',
                    style: const TextStyle(
                      color: Color(0xFF142033),
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    plan.summary,
                    style:
                        const TextStyle(color: Color(0xFF5D6B7D), fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    plan.selectedLabel,
                    style: const TextStyle(
                      color: Color(0xFF142033),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    plan.chainLabel,
                    style:
                        const TextStyle(color: Color(0xFF5D6B7D), fontSize: 11),
                  ),
                  if (skippedDisabledLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      skippedDisabledLabel,
                      style: const TextStyle(
                        color: Color(0xFFB36B00),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            _SettingsPill(label: status, color: color),
          ],
        ),
      ),
    );
  }
}

class _RouteModelChip extends StatelessWidget {
  const _RouteModelChip({
    required this.label,
    required this.model,
    required this.color,
  });

  final String label;
  final AiModelProfile model;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        '$label · ${model.name}',
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ModelProfileRow extends StatelessWidget {
  const _ModelProfileRow({
    required this.model,
    required this.enabled,
    required this.onEnabledChanged,
  });

  final AiModelProfile model;
  final bool enabled;
  final ValueChanged<bool> onEnabledChanged;

  @override
  Widget build(BuildContext context) {
    final healthColor = _healthColor(model.healthStatus);
    final effectiveHealthColor =
        enabled ? healthColor : const Color(0xFF7C8794);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: enabled ? Colors.white : const Color(0xFFF6F8FB),
        border: Border.all(
          color: enabled ? const Color(0xFFD8E0EA) : const Color(0xFFC8D2DF),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.memory_outlined,
                  color: effectiveHealthColor, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  model.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              _SettingsPill(
                label: enabled ? _healthLabel(model.healthStatus) : 'disabled',
                color: effectiveHealthColor,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${model.provider} · ${model.protocol} · ${_formatUseCase(model.useCase)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _MiniMetric(
                  label: 'P95', value: '${model.runtimeP95LatencyMs}ms'),
              _MiniMetric(label: 'Cost', value: _formatModelCost(model)),
              _MiniMetric(
                label: 'Error',
                value: _formatErrorRate(model.runtimeErrorRateBasisPoints),
              ),
              _MiniMetric(
                  label: 'Ctx',
                  value: _formatTokens(model.contextWindowTokens)),
              _MiniMetric(
                  label: 'Reasoning', value: model.supportedReasoningEfforts),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            key: Key('settings-model-enabled-${model.id}'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: enabled ? const Color(0xFFF2FBF9) : Colors.white,
              border: Border.all(
                color:
                    enabled ? const Color(0xFFBFE5DF) : const Color(0xFFD8E0EA),
              ),
              borderRadius: BorderRadius.circular(7),
            ),
            child: MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      enabled ? 'Enabled locally' : 'Disabled locally',
                      style: TextStyle(
                        color: enabled
                            ? const Color(0xFF0F8F7F)
                            : const Color(0xFF5D6B7D),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Switch(
                    value: enabled,
                    onChanged: onEnabledChanged,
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

class _BudgetAdmissionSection extends StatelessWidget {
  const _BudgetAdmissionSection({required this.snapshot});

  final ModelRuntimeSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final budget = snapshot.budget;
    final route = snapshot.routeById(budget.routeId);
    final group = snapshot.groupById(budget.fallbackGroupId);
    final statusColor = budget.allowed
        ? budget.actionRequired
            ? const Color(0xFFB36B00)
            : const Color(0xFF0F8F7F)
        : const Color(0xFFBA2F3F);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Budget Admission Preview'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFAEF),
            border: Border.all(color: const Color(0xFFE8D7A7)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      budget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF142033),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  _SettingsPill(
                    label: _budgetAdmissionLabel(budget),
                    color: statusColor,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                budget.message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF5D6B7D),
                  fontSize: 12,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _MiniMetric(
                      label: 'Budget',
                      value: _formatCents(budget.budgetAmountCents)),
                  _MiniMetric(
                      label: 'Used',
                      value: _formatCents(budget.usedAmountCents)),
                  _MiniMetric(
                      label: 'Remaining',
                      value: _formatCents(budget.remainingAmountCents)),
                  _MiniMetric(
                      label: 'Usage',
                      value: _formatBasisPoints(budget.usageRateBasisPoints)),
                  _MiniMetric(
                      label: 'Projected request',
                      value: _formatCents(budget.projectedRequestCents)),
                  _MiniMetric(
                      label: 'Strategy:',
                      value: _budgetStrategyValue(budget.strategy)),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (route != null)
                    _SettingsPill(
                      label: 'Route: ${route.name}',
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  if (group != null)
                    _SettingsPill(
                      label: 'Group: ${group.name}',
                      color: const Color(0xFF0F8F7F),
                    ),
                  _SettingsPill(
                    label:
                        '${_formatBasisPoints(budget.alertThresholdBasisPoints)} alert',
                    color: const Color(0xFFB36B00),
                  ),
                  _SettingsPill(
                    label:
                        '${_formatBasisPoints(budget.hardLimitBasisPoints)} limit',
                    color: const Color(0xFFBA2F3F),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ModelGroupsSection extends StatelessWidget {
  const _ModelGroupsSection({required this.snapshot});

  final ModelRuntimeSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Model Groups'),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 820;
            final cards = [
              for (final group in snapshot.groups)
                _ModelGroupCard(group: group, snapshot: snapshot),
            ];
            if (!twoColumns) {
              return Column(
                children: [
                  for (final card in cards) ...[
                    card,
                    if (card != cards.last) const SizedBox(height: 8),
                  ],
                ],
              );
            }
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final card in cards)
                  SizedBox(
                    width: (constraints.maxWidth - 10) / 2,
                    child: card,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ModelGroupCard extends StatelessWidget {
  const _ModelGroupCard({required this.group, required this.snapshot});

  final AiModelGroupProfile group;
  final ModelRuntimeSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final models = [
      for (final modelId in group.modelIds)
        if (snapshot.modelById(modelId) != null) snapshot.modelById(modelId)!,
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F8FB),
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  group.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              _SettingsPill(
                label: _routingStrategyLabel(group.routingStrategy),
                color: const Color(0xFF2457D6),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            group.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF5D6B7D),
              fontSize: 12,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _MiniMetric(
                  label: 'Use case', value: _formatUseCase(group.useCase)),
              _MiniMetric(label: 'Status', value: group.status),
              _MiniMetric(label: 'Models', value: '${group.modelIds.length}'),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Primary fallback order',
            style: TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          if (models.isEmpty)
            const Text(
              'No local model members configured.',
              style: TextStyle(color: Color(0xFF5D6B7D), fontSize: 12),
            )
          else
            Column(
              children: [
                for (var index = 0; index < models.length; index++) ...[
                  _ModelGroupMemberRow(index: index, model: models[index]),
                  if (index != models.length - 1) const SizedBox(height: 6),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _ModelGroupMemberRow extends StatelessWidget {
  const _ModelGroupMemberRow({required this.index, required this.model});

  final int index;
  final AiModelProfile model;

  @override
  Widget build(BuildContext context) {
    final healthColor = _healthColor(model.healthStatus);
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: healthColor.withAlpha(24),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '${index + 1}',
            style: TextStyle(
              color: healthColor,
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            model.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF142033),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${model.runtimeP95LatencyMs}ms',
          style: const TextStyle(
            color: Color(0xFF5D6B7D),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Text(
      '$label $value',
      style: const TextStyle(
        color: Color(0xFF5D6B7D),
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _SafetyPanel extends StatelessWidget {
  const _SafetyPanel({
    required this.riskThreshold,
    required this.requireFileApproval,
    required this.requireShellApproval,
    required this.requireSqlApproval,
    required this.onRiskThresholdChanged,
    required this.onFileApprovalChanged,
    required this.onShellApprovalChanged,
    required this.onSqlApprovalChanged,
  });

  final String riskThreshold;
  final bool requireFileApproval;
  final bool requireShellApproval;
  final bool requireSqlApproval;
  final ValueChanged<String?> onRiskThresholdChanged;
  final ValueChanged<bool> onFileApprovalChanged;
  final ValueChanged<bool> onShellApprovalChanged;
  final ValueChanged<bool> onSqlApprovalChanged;

  @override
  Widget build(BuildContext context) {
    return _SettingsPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Safety Gates'),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: riskThreshold,
            decoration: const InputDecoration(labelText: 'Approval threshold'),
            items: const [
              DropdownMenuItem(
                value: 'Low and above',
                child: Text('Low and above'),
              ),
              DropdownMenuItem(
                value: 'Medium and above',
                child: Text('Medium and above'),
              ),
              DropdownMenuItem(
                value: 'High only',
                child: Text('High only'),
              ),
            ],
            onChanged: onRiskThresholdChanged,
          ),
          const SizedBox(height: 8),
          _SettingsSwitch(
            key: const Key('settings-approval-file-writes'),
            title: 'File writes',
            subtitle: 'Require review before applying local patches.',
            value: requireFileApproval,
            onChanged: onFileApprovalChanged,
          ),
          _SettingsSwitch(
            title: 'Shell commands',
            subtitle: 'Require review before invoking local processes.',
            value: requireShellApproval,
            onChanged: onShellApprovalChanged,
          ),
          _SettingsSwitch(
            title: 'SQL execution',
            subtitle: 'Require review before database writes or risky queries.',
            value: requireSqlApproval,
            onChanged: onSqlApprovalChanged,
          ),
        ],
      ),
    );
  }
}

class _WorkspacePanel extends StatelessWidget {
  const _WorkspacePanel({
    required this.selectedProject,
    required this.enableIndexing,
    required this.enableTelemetry,
    required this.onIndexingChanged,
    required this.onTelemetryChanged,
  });

  final ProjectSummary? selectedProject;
  final bool enableIndexing;
  final bool enableTelemetry;
  final ValueChanged<bool> onIndexingChanged;
  final ValueChanged<bool> onTelemetryChanged;

  @override
  Widget build(BuildContext context) {
    return _SettingsPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Workspace & Data'),
          const SizedBox(height: 12),
          _PathRow(
            icon: Icons.folder_open_outlined,
            label: 'Active project',
            value: selectedProject?.path ?? 'No project selected',
          ),
          const SizedBox(height: 10),
          const _PathRow(
            icon: Icons.storage_outlined,
            label: 'Local store',
            value: '~/.schemaplexai/desktop',
          ),
          const SizedBox(height: 8),
          _SettingsSwitch(
            key: const Key('settings-indexing'),
            title: 'Workspace indexing',
            subtitle: 'Keep local project context ready for task planning.',
            value: enableIndexing,
            onChanged: onIndexingChanged,
          ),
          _SettingsSwitch(
            title: 'Usage telemetry',
            subtitle: 'Keep local by default unless explicitly enabled.',
            value: enableTelemetry,
            onChanged: onTelemetryChanged,
          ),
        ],
      ),
    );
  }
}

class _PathRow extends StatelessWidget {
  const _PathRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF3F8),
        border: Border.all(color: const Color(0xFFD8E0EA)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF5D6B7D),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF142033),
                    fontWeight: FontWeight.w700,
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

class _SettingsSwitch extends StatelessWidget {
  const _SettingsSwitch({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFF142033),
                      fontWeight: FontWeight.w800,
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
            const SizedBox(width: 12),
            Switch(
              value: value,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsRailSection extends StatelessWidget {
  const _SettingsRailSection({required this.title, required this.child});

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

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withAlpha(24),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, color: color, size: 17),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: Color(0xFF142033),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.child, this.padding});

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

class _SettingsPill extends StatelessWidget {
  const _SettingsPill({required this.label, required this.color});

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

extension _ModelRuntimeSnapshotLookup on ModelRuntimeSnapshot {
  AiModelRoutePlan? get activeRoute {
    for (final route in routes) {
      if (route.id == activeRouteId) {
        return route;
      }
    }
    return routes.isEmpty ? null : routes.first;
  }

  String get activeRouteName => activeRoute?.name ?? 'No route';

  AiModelRoutePlan? routeById(String id) {
    for (final route in routes) {
      if (route.id == id) {
        return route;
      }
    }
    return null;
  }

  AiModelGroupProfile? groupById(String id) {
    for (final group in groups) {
      if (group.id == id) {
        return group;
      }
    }
    return null;
  }

  AiModelProfile? modelById(String id) {
    for (final model in models) {
      if (model.id == id) {
        return model;
      }
    }
    return null;
  }
}

Color _healthColor(AiModelHealthStatus status) {
  return switch (status) {
    AiModelHealthStatus.healthy => const Color(0xFF0F8F7F),
    AiModelHealthStatus.degraded => const Color(0xFFB36B00),
    AiModelHealthStatus.unavailable => const Color(0xFFBA2F3F),
    AiModelHealthStatus.unknown => const Color(0xFF5D6B7D),
  };
}

String _healthLabel(AiModelHealthStatus status) {
  return switch (status) {
    AiModelHealthStatus.healthy => 'healthy',
    AiModelHealthStatus.degraded => 'degraded',
    AiModelHealthStatus.unavailable => 'down',
    AiModelHealthStatus.unknown => 'unknown',
  };
}

String _routingStrategyLabel(AiModelRoutingStrategy strategy) {
  return switch (strategy) {
    AiModelRoutingStrategy.manual => 'Manual',
    AiModelRoutingStrategy.byPrice => 'By Price',
    AiModelRoutingStrategy.byPerformance => 'By Performance',
  };
}

String _budgetAdmissionLabel(ModelBudgetProfile budget) {
  if (!budget.allowed) {
    return 'Blocked';
  }
  return budget.actionRequired ? 'Allowed with attention' : 'Allowed';
}

String _budgetStrategyValue(BudgetAdmissionStrategy strategy) {
  return switch (strategy) {
    BudgetAdmissionStrategy.allow => 'allow',
    BudgetAdmissionStrategy.alert => 'alert',
    BudgetAdmissionStrategy.downgrade => 'downgrade',
    BudgetAdmissionStrategy.block => 'block',
  };
}

Color _routePlanColor(LocalRoutePlanStatus status) {
  return switch (status) {
    LocalRoutePlanStatus.ready => const Color(0xFF0F8F7F),
    LocalRoutePlanStatus.rerouted => const Color(0xFFB36B00),
    LocalRoutePlanStatus.blocked => const Color(0xFFBA2F3F),
  };
}

String _formatErrorRate(int basisPoints) {
  return '${(basisPoints / 100).toStringAsFixed(1)}%';
}

String _formatBasisPoints(int basisPoints) {
  return '${(basisPoints / 100).toStringAsFixed(1)}%';
}

String _formatCents(int cents) {
  return '\$${(cents / 100).toStringAsFixed(2)}';
}

String _formatModelCost(AiModelProfile model) {
  return '${_formatPriceMicros(model.inputPricePerThousandTokensMicros)}/'
      '${_formatPriceMicros(model.outputPricePerThousandTokensMicros)}';
}

String _formatPriceMicros(int micros) {
  if (micros == 0) {
    return '-';
  }
  return '\$${(micros / 1000000).toStringAsFixed(3)}';
}

String _reasoningEffortLabel(String effort) {
  return switch (effort) {
    'low' => 'Quick',
    'high' => 'Deep',
    _ => 'Balanced',
  };
}

String _formatTokens(int tokens) {
  if (tokens >= 1000) {
    return '${(tokens / 1000).round()}k';
  }
  return '$tokens';
}

String _formatUseCase(String value) {
  return value
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
}
