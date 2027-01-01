/**
 * RunProcess Plugin API
 *
 * Contract version: 2
 * Plugin language: JavaScript / TypeScript (compiled to JavaScript)
 * Status: reserved architecture. This package defines contracts only; RunProcess
 * does not currently load, install, or execute plugin code.
 *
 * TypeScript plugins compile to JavaScript and export a PluginDefinition.
 * Manifest permissions are requested in plugin.yml; the host grants only what
 * the manifest declares. All host services are asynchronous unless marked
 * otherwise, and all dates are ISO-8601 strings and all durations are
 * milliseconds unless the property or method says otherwise.
 */

export type MaybePromise<T> = T | Promise<T>;

export type JsonPrimitive = string | number | boolean | null;
export type JsonValue = JsonPrimitive | JsonValue[] | { [key: string]: JsonValue };
export type JsonObject = { [key: string]: JsonValue };

export type PluginContractVersion = 2;

/** Permission identifiers are stable within a contract version. */
export type PluginPermission =
  | "app.read"
  | "app.control"
  | "sessions.read"
  | "sessions.write"
  | "commands.read"
  | "commands.transform"
  | "commands.execute"
  | "suggestions.provide"
  | "output.read"
  | "output.transform"
  | "errors.read"
  | "errors.explain"
  | "history.read"
  | "history.write"
  | "aliases.read"
  | "aliases.write"
  | "workflows.read"
  | "workflows.write"
  | "paths.read"
  | "paths.write"
  | "themes.read"
  | "themes.write"
  | "settings.read"
  | "settings.write"
  | "storage.read"
  | "storage.write"
  | "secrets.read"
  | "secrets.write"
  | "events.read"
  | "events.emit"
  | "notifications.show"
  | "clipboard.read"
  | "clipboard.write"
  | "remote.read"
  | "remote.execute"
  | "terminal.read"
  | "terminal.control"
  | "environment.read"
  | "diagnostics.read"
  | "diagnostics.write"
  | "network.access"
  | "ui.open"
  | "ui.dialog";

/** Reserved host extension points. Identifiers are stable within a contract version. */
export type PluginExtensionPoint =
  | "command.preprocess"
  | "command.validate"
  | "command.suggest"
  | "command.resolve-route"
  | "output.filter"
  | "output.render"
  | "error.explain"
  | "error.recover"
  | "alias.provide"
  | "workflow.provide"
  | "history.provide"
  | "path.provide"
  | "theme.provide"
  | "settings.provide"
  | "action.provide"
  | "action.execute"
  | "diagnostics.provide"
  | "event.observe";

/** Reserved manifest filename is plugin.yml in the plugin's own directory. */
export interface PluginManifest {
  contractVersion: PluginContractVersion;
  identifier: string;
  name: string;
  version: string;
  entryPoint?: string;
  description?: string;
  author?: string;
  homepage?: string;
  license?: string;
  permissions: PluginPermission[];
  extensionPoints: PluginExtensionPoint[];
}

export interface PluginIdentity {
  readonly id: string;
  readonly name: string;
  readonly version: string;
  readonly contractVersion: PluginContractVersion;
  readonly permissions: readonly PluginPermission[];
  readonly extensionPoints: readonly PluginExtensionPoint[];
  readonly pluginDirectory: string;
  readonly dataDirectory: string;
}

export interface PluginCancellationToken {
  readonly isCancelled: boolean;
  onCancel(listener: () => void): () => void;
  throwIfCancelled(): void;
}

export interface HookContext {
  readonly plugin: PluginIdentity;
  readonly host: PluginHost;
  readonly cancellation: PluginCancellationToken;
  readonly requestId: string;
  readonly session?: SessionSummary;
  readonly remoteHost?: RemoteHostInfo;
}

export interface PluginContext extends HookContext {}

export interface PluginDefinition {
  activate?(context: PluginContext): MaybePromise<void>;
  deactivate?(context: PluginContext): MaybePromise<void>;
  extensions?: Partial<PluginExtensionHandlers>;
}

/** Entry point helper for TypeScript plugins. */
export function definePlugin(definition: PluginDefinition): PluginDefinition;

/* -------------------------------------------------------------------------- */
/* Host services                                                              */
/* -------------------------------------------------------------------------- */

export interface PluginHost {
  readonly app: AppAPI;
  readonly permissions: PermissionsAPI;
  readonly sessions: SessionsAPI;
  readonly commands: CommandsAPI;
  readonly history: HistoryAPI;
  readonly aliases: AliasesAPI;
  readonly workflows: WorkflowsAPI;
  readonly paths: PathsAPI;
  readonly themes: ThemesAPI;
  readonly settings: SettingsAPI;
  readonly storage: StorageAPI;
  readonly secrets: SecretsAPI;
  readonly events: EventsAPI;
  readonly notifications: NotificationsAPI;
  readonly clipboard: ClipboardAPI;
  readonly ui: UIAPI;
  readonly remote: RemoteAPI;
  readonly diagnostics: DiagnosticsAPI;
  readonly environment: EnvironmentAPI;
  readonly localization: LocalizationAPI;
  readonly timers: TimersAPI;
  readonly network: NetworkAPI;
  readonly terminal: TerminalAPI;
}

export interface AppInfo {
  name: string;
  version: string;
  build: string;
  bundleIdentifier: string;
  channel: AppChannel;
  isDebug: boolean;
  isBeta: boolean;
  contractVersion: PluginContractVersion;
}

export type AppChannel = "stable" | "beta" | "debug";
export type MainUIMode = "classic" | "lite";

export interface AppPaths {
  dataDirectory: string;
  themesDirectory: string;
  preferencesDirectory: string;
  pluginsDirectory: string;
  pluginDataDirectory: string;
  debugLogFile: string;
  traceLogFile: string;
  temporaryDirectory: string;
}

export interface AppState {
  currentThemeId: string;
  ptyEnabled: boolean;
  sessionModeEnabled: boolean;
  mainUIMode: MainUIMode;
  workingDirectory: string;
  remoteControlEnabled: boolean;
  mainWindowCount: number;
  activeSessionId?: string;
}

export interface AppAPI {
  getInfo(): Promise<AppInfo>;
  getPaths(): Promise<AppPaths>;
  getState(): Promise<AppState>;
}

export interface PermissionsAPI {
  list(): Promise<PluginPermission[]>;
  has(permission: PluginPermission): Promise<boolean>;
  assert(permission: PluginPermission): void;
}

export interface SessionSummary {
  id: string;
  title?: string;
  isActive: boolean;
  isRunning: boolean;
  workingDirectory?: string;
  remoteHostId?: string;
  commandCount: number;
}

export interface SessionCreateOptions {
  title?: string;
  workingDirectory?: string;
  remoteHostId?: string;
}

export interface SessionsAPI {
  list(): Promise<SessionSummary[]>;
  getActive(): Promise<SessionSummary | null>;
  get(id: string): Promise<SessionSummary | null>;
  create(options?: SessionCreateOptions): Promise<SessionSummary>;
  activate(id: string): Promise<boolean>;
  close(id: string): Promise<boolean>;
  rename(id: string, title: string): Promise<boolean>;
}

export type ExecutionRoute = "process" | "pty" | "sudo" | "persistent-shell" | "remote";
export type ExecutionRouteHint = ExecutionRoute | "auto";

export interface CommandExecutionRequest {
  command: string;
  route?: ExecutionRouteHint;
  useSudo?: boolean;
  forcePTY?: boolean;
  remoteHostId?: string;
  workingDirectory?: string;
  environment?: Record<string, string>;
  timeoutSeconds?: number;
}

export interface CommandExecutionResult {
  executionId: string;
  command: string;
  output: string;
  exitCode: number;
  route: ExecutionRoute;
  durationMs: number;
  cancelled: boolean;
  truncated: boolean;
}

export interface CommandExecutionSnapshot {
  executionId: string;
  command: string;
  route: ExecutionRoute;
  startedAt: string;
  isCancelled: boolean;
  sessionId?: string;
  remoteHostId?: string;
}

export interface CommandSessionContext {
  sessionId: string;
  input: string;
  workingDirectory?: string;
  remoteHostId?: string;
  isRunning: boolean;
}

export interface CommandsAPI {
  execute(request: CommandExecutionRequest): Promise<CommandExecutionResult>;
  cancel(executionId: string): Promise<boolean>;
  getActiveExecutions(): Promise<CommandExecutionSnapshot[]>;
  getSessionContext(sessionId?: string): Promise<CommandSessionContext | null>;
  readInput(sessionId?: string): Promise<string>;
  writeInput(text: string, sessionId?: string): Promise<void>;
  previewPreprocessing(command: string, remote?: boolean): Promise<CommandPreprocessResult>;
}

export interface PageOptions {
  limit?: number;
  offset?: number;
}

export interface HistoryEntry {
  command: string;
  count: number;
  lastUsed: string;
  workingDirectory?: string;
}

export interface HistoryAPI {
  list(options?: PageOptions): Promise<HistoryEntry[]>;
  search(query: string, options?: PageOptions): Promise<HistoryEntry[]>;
  record(command: string): Promise<HistoryEntry>;
  remove(command: string): Promise<boolean>;
  clear(): Promise<void>;
  count(): Promise<number>;
}

export interface PluginAlias {
  name: string;
  expansion: string;
  keepAliasOnExecute?: boolean;
  source?: string;
}

export interface AliasExpansionResult {
  command: string;
  matched: boolean;
  alias?: PluginAlias;
}

export interface AliasesAPI {
  list(): Promise<PluginAlias[]>;
  get(name: string): Promise<PluginAlias | null>;
  set(alias: PluginAlias): Promise<void>;
  remove(name: string): Promise<boolean>;
  match(prefix: string): Promise<PluginAlias[]>;
  expand(command: string): Promise<AliasExpansionResult>;
  clear(): Promise<void>;
}

export interface PluginWorkflow {
  name: string;
  commands: string;
  description?: string;
  source?: string;
}

export interface WorkflowExpansionResult {
  command: string;
  matched: boolean;
  workflow?: PluginWorkflow;
}

export interface WorkflowsAPI {
  list(): Promise<PluginWorkflow[]>;
  get(name: string): Promise<PluginWorkflow | null>;
  set(workflow: PluginWorkflow): Promise<void>;
  remove(name: string): Promise<boolean>;
  match(prefix: string): Promise<PluginWorkflow[]>;
  expand(command: string): Promise<WorkflowExpansionResult>;
  clear(): Promise<void>;
}

export interface ResolvedPath {
  name: string;
  path: string;
  source: "system" | "custom";
}

export interface PathsAPI {
  list(): Promise<string[]>;
  resolve(name: string): Promise<ResolvedPath | null>;
  add(path: string): Promise<boolean>;
  remove(path: string): Promise<boolean>;
  replaceAll(paths: string[]): Promise<void>;
  clear(): Promise<void>;
}

export type ThemeAppearance = "system" | "light" | "dark";
export type ThemeSource = "builtin" | "user" | "plugin";

export interface ThemeSummary {
  id: string;
  name: string;
  appearance: ThemeAppearance;
  source: ThemeSource;
}

export interface ThemeFontDescriptor {
  family?: string;
  size?: number;
  color?: string;
}

export interface ThemeSnapshot extends ThemeSummary {
  colors: Record<string, string>;
  inputFont?: ThemeFontDescriptor;
  outputFont?: ThemeFontDescriptor;
  terminalFont?: ThemeFontDescriptor;
}

export interface ThemeContribution {
  id: string;
  name: string;
  appearance: ThemeAppearance;
  colors: Record<string, string>;
  inputFont?: ThemeFontDescriptor;
  outputFont?: ThemeFontDescriptor;
  terminalFont?: ThemeFontDescriptor;
  metadata?: JsonObject;
}

export interface ThemesAPI {
  getCurrent(): Promise<ThemeSnapshot>;
  list(): Promise<ThemeSummary[]>;
  get(id: string): Promise<ThemeSnapshot | null>;
  apply(id: string): Promise<void>;
  reload(): Promise<boolean>;
}

export type SettingKind = "toggle" | "text" | "number" | "select" | "secret" | "action";

export interface PluginSettingOption {
  value: string;
  title: string;
}

export interface PluginSettingDescriptor {
  id: string;
  title: string;
  description?: string;
  kind: SettingKind;
  defaultValue?: JsonValue;
  options?: PluginSettingOption[];
  minimum?: number;
  maximum?: number;
  step?: number;
  placeholder?: string;
  isAdvanced?: boolean;
}

export interface PluginSettingsContribution {
  title?: string;
  description?: string;
  items: PluginSettingDescriptor[];
}

export interface SettingsAPI {
  get(key: string): Promise<JsonValue | undefined>;
  getBoolean(key: string): Promise<boolean | undefined>;
  getNumber(key: string): Promise<number | undefined>;
  getString(key: string): Promise<string | undefined>;
  getAll(): Promise<Record<string, JsonValue>>;
  set(key: string, value: JsonValue): Promise<void>;
  delete(key: string): Promise<boolean>;
  clear(): Promise<void>;
}

export interface StorageEntry {
  relativePath: string;
  name: string;
  isDirectory: boolean;
  size: number;
  modifiedAt: string;
}

export interface StorageWriteOptions {
  append?: boolean;
  createDirectories?: boolean;
}

export interface StorageRemoveOptions {
  recursive?: boolean;
}

export interface StorageAPI {
  getDirectory(): Promise<string>;
  exists(relativePath: string): Promise<boolean>;
  stat(relativePath: string): Promise<StorageEntry | null>;
  list(relativePath?: string): Promise<StorageEntry[]>;
  readText(relativePath: string): Promise<string | null>;
  writeText(relativePath: string, text: string, options?: StorageWriteOptions): Promise<void>;
  readBytes(relativePath: string): Promise<Uint8Array | null>;
  writeBytes(relativePath: string, data: Uint8Array, options?: StorageWriteOptions): Promise<void>;
  createDirectory(relativePath: string): Promise<void>;
  remove(relativePath: string, options?: StorageRemoveOptions): Promise<boolean>;
}

export interface SecretsAPI {
  listKeys(): Promise<string[]>;
  has(key: string): Promise<boolean>;
  get(key: string): Promise<string | null>;
  set(key: string, value: string): Promise<void>;
  delete(key: string): Promise<boolean>;
}

export interface PluginEventMap {
  "app.launched": { timestamp: string; channel: AppChannel };
  "app.will-terminate": { timestamp: string };
  "command.will-execute": {
    sessionId?: string;
    command: string;
    route: ExecutionRoute;
    remoteHostId?: string;
  };
  "command.did-execute": {
    sessionId?: string;
    command: string;
    exitCode: number;
    durationMs: number;
    cancelled: boolean;
    truncated: boolean;
  };
  "command.did-fail": {
    sessionId?: string;
    command: string;
    exitCode?: number;
    message: string;
  };
  "output.received": {
    sessionId?: string;
    length: number;
    stream: PluginOutputStream;
    isTerminal: boolean;
  };
  "theme.did-change": { themeId: string };
  "settings.did-change": { key: string; scope: "app" | "plugin" };
  "aliases.did-change": { count: number };
  "workflows.did-change": { count: number };
  "paths.did-change": { count: number };
  "history.did-change": { count: number };
  "remote.hosts.did-change": { hostIds: string[] };
  "remote.state.did-change": { running: boolean; activeHostId?: string };
  "session.did-create": { sessionId: string };
  "session.did-close": { sessionId: string };
}

export type PluginEventType = keyof PluginEventMap;

export interface PluginEvent<T extends PluginEventType = PluginEventType> {
  id: string;
  type: T;
  timestamp: string;
  pluginId?: string;
  payload: PluginEventMap[T];
}

export interface EventsAPI {
  on<T extends PluginEventType>(type: T, handler: (event: PluginEvent<T>) => void): () => void;
  on(type: "*", handler: (event: PluginEvent) => void): () => void;
  once<T extends PluginEventType>(type: T, handler: (event: PluginEvent<T>) => void): () => void;
  once(type: "*", handler: (event: PluginEvent) => void): () => void;
  off<T extends PluginEventType>(type: T, handler: (event: PluginEvent<T>) => void): void;
  off(type: "*", handler: (event: PluginEvent) => void): void;
  emit<T extends PluginEventType>(type: T, payload: PluginEventMap[T]): Promise<void>;
  listTypes(): Promise<PluginEventType[]>;
}

export type NotificationLevel = "info" | "success" | "warning" | "error";

export interface NotificationAction {
  id: string;
  title: string;
}

export interface NotificationRequest {
  id?: string;
  title: string;
  subtitle?: string;
  body: string;
  level?: NotificationLevel;
  sound?: boolean;
  actions?: NotificationAction[];
  userInfo?: JsonObject;
}

export interface ActiveNotification {
  id: string;
  title: string;
  body: string;
  level: NotificationLevel;
  createdAt: string;
}

export interface NotificationsAPI {
  show(request: NotificationRequest): Promise<string>;
  dismiss(id: string): Promise<void>;
  list(): Promise<ActiveNotification[]>;
}

export interface ClipboardAPI {
  readText(): Promise<string>;
  writeText(text: string): Promise<void>;
  clear(): Promise<void>;
}

export interface ToastOptions {
  level?: NotificationLevel;
  durationMs?: number;
}

export interface FileDialogOptions {
  title?: string;
  message?: string;
  prompt?: string;
  allowedExtensions?: string[];
  defaultDirectory?: string;
}

export interface UIAPI {
  openURL(url: string): Promise<void>;
  revealPath(path: string): Promise<void>;
  showToast(message: string, options?: ToastOptions): Promise<void>;
  chooseFile(options?: FileDialogOptions): Promise<string | null>;
  chooseFiles(options?: FileDialogOptions): Promise<string[]>;
  chooseDirectory(options?: FileDialogOptions): Promise<string | null>;
}

export interface RemoteHostInfo {
  id: string;
  name: string;
  host: string;
  port: number;
  pairingPort: number;
  serverId?: string;
  lastSeenAt?: string;
  isConnected: boolean;
}

export interface RemoteExecutionRequest {
  hostId: string;
  command: string;
  workingDirectory?: string;
  timeoutSeconds?: number;
  usePTY?: boolean;
}

export interface RemoteExecutionResult extends CommandExecutionResult {
  hostId: string;
}

export interface RemoteServiceStatus {
  isRunning: boolean;
  webSocketPort: number;
  pairingPort: number;
  activeHostId?: string;
  connectedHostIds: string[];
}

export interface RemoteAPI {
  listHosts(): Promise<RemoteHostInfo[]>;
  getActiveHost(): Promise<RemoteHostInfo | null>;
  setActiveHost(hostId: string | null): Promise<void>;
  execute(request: RemoteExecutionRequest): Promise<RemoteExecutionResult>;
  cancel(executionId: string): Promise<boolean>;
  getStatus(): Promise<RemoteServiceStatus>;
  connect(hostId: string): Promise<boolean>;
  disconnect(hostId?: string): Promise<void>;
}

export type LogLevel = "debug" | "info" | "warn" | "error";
export type DiagnosticSeverity = "info" | "warning" | "error";

export interface PluginDiagnosticItem {
  id: string;
  section: string;
  title: string;
  value: string;
  detail?: string;
  severity?: DiagnosticSeverity;
}

export interface DiagnosticSnapshot {
  generatedAt: string;
  report: string;
  items: PluginDiagnosticItem[];
}

export interface DiagnosticsAPI {
  log(level: LogLevel, message: string, metadata?: JsonObject): void;
  metric(name: string, value: number, tags?: Record<string, string>): void;
  trace(stage: string, message: string, metadata?: JsonObject): void;
  snapshot(): Promise<DiagnosticSnapshot>;
}

export interface EnvironmentSnapshot {
  osVersion: string;
  architecture: string;
  locale: string;
  timeZone: string;
  shell: string;
  homeDirectory: string;
  currentDirectory: string;
}

export interface EnvironmentAPI {
  getVariable(name: string): Promise<string | null>;
  listVariables(): Promise<Record<string, string>>;
  getWorkingDirectory(): Promise<string>;
  getHomeDirectory(): Promise<string>;
  getLocale(): Promise<string>;
  getOperatingSystem(): Promise<string>;
  getSnapshot(): Promise<EnvironmentSnapshot>;
}

export type LocalizationParams = Record<string, string | number>;

export interface LocalizationAPI {
  currentLocale(): Promise<string>;
  supportedLocales(): Promise<string[]>;
  registerMessages(locale: string, messages: Record<string, string>): void;
  translate(key: string, params?: LocalizationParams, fallback?: string): string;
}

export type TimerHandle = string;

export interface TimersAPI {
  setTimeout(callback: () => MaybePromise<void>, delayMs: number): TimerHandle;
  setInterval(callback: () => MaybePromise<void>, intervalMs: number): TimerHandle;
  clearTimeout(handle: TimerHandle): void;
  clearInterval(handle: TimerHandle): void;
  sleep(delayMs: number, cancellation?: PluginCancellationToken): Promise<void>;
  now(): number;
}

export type HttpMethod = "GET" | "POST" | "PUT" | "PATCH" | "DELETE" | "HEAD";

export interface HttpRequest {
  url: string;
  method?: HttpMethod;
  headers?: Record<string, string>;
  body?: string | Uint8Array;
  timeoutMs?: number;
  followRedirects?: boolean;
}

export interface HttpResponse {
  url: string;
  status: number;
  headers: Record<string, string>;
  body: Uint8Array;
}

export interface NetworkAPI {
  request(request: HttpRequest): Promise<HttpResponse>;
  requestText(request: HttpRequest): Promise<{ response: HttpResponse; text: string }>;
}

export interface TerminalState {
  isActive: boolean;
  sessionId?: string;
  cols: number;
  rows: number;
  isAlternateScreen: boolean;
}

export interface TerminalAPI {
  getState(): Promise<TerminalState>;
  getScreenText(): Promise<string>;
  sendInput(text: string): Promise<void>;
  sendLine(text: string): Promise<void>;
  resize(cols: number, rows: number): Promise<void>;
  clear(): Promise<void>;
}

/* -------------------------------------------------------------------------- */
/* Extension point models and handlers                                        */
/* -------------------------------------------------------------------------- */

export type HandlerResult<T> = MaybePromise<T | null | undefined | void>;

export interface CommandPreprocessRequest {
  command: string;
  mode: "local" | "remote";
  session?: SessionSummary;
}

export interface CommandPreprocessResult {
  command: string;
  metadata?: JsonObject;
}

export type CommandPreprocessHandler = (
  request: CommandPreprocessRequest,
  context: HookContext,
) => HandlerResult<CommandPreprocessResult>;

export interface CommandValidationRequest {
  command: string;
  mode: "local" | "remote";
  route?: ExecutionRouteHint;
  session?: SessionSummary;
}

export interface CommandValidationResult {
  allowed: boolean;
  reason?: string;
  code?: string;
}

export type CommandValidationHandler = (
  request: CommandValidationRequest,
  context: HookContext,
) => HandlerResult<CommandValidationResult>;

export interface SuggestionRequest {
  input: string;
  cursorOffset?: number;
  limit?: number;
  sessionId?: string;
}

export type PluginSuggestionKind = "command" | "alias" | "workflow" | "history" | "path" | "plugin";

export interface PluginSuggestion {
  title: string;
  insertionText: string;
  subtitle?: string;
  detail?: string;
  kind: PluginSuggestionKind;
  priority?: number;
  source?: string;
}

export type CommandSuggestionHandler = (
  request: SuggestionRequest,
  context: HookContext,
) => HandlerResult<PluginSuggestion[]>;

export interface RouteResolutionRequest {
  command: string;
  mode: "local" | "remote";
  preferredRoute?: ExecutionRouteHint;
  session?: SessionSummary;
}

export interface RouteResolutionResult {
  route: ExecutionRouteHint;
  reason?: string;
}

export type CommandRouteHandler = (
  request: RouteResolutionRequest,
  context: HookContext,
) => HandlerResult<RouteResolutionResult>;

export type PluginOutputStream = "stdout" | "stderr" | "pty" | "system";
export type PluginOutputStatus = "normal" | "success" | "failure" | "cancelled" | "warning";

export interface PluginOutputChunk {
  sessionId?: string;
  command?: string;
  stream: PluginOutputStream;
  text: string;
  sequence: number;
  isFinal: boolean;
  timestamp?: string;
}

export interface PluginOutputContext {
  command?: string;
  status: PluginOutputStatus;
  isTerminal: boolean;
  sessionId?: string;
  remoteHostId?: string;
}

export interface OutputFilterRequest {
  chunk: PluginOutputChunk;
  context: PluginOutputContext;
}

export interface OutputFilterResult {
  action: "keep" | "drop" | "replace";
  replacement?: string;
  metadata?: JsonObject;
}

export type OutputFilterHandler = (
  request: OutputFilterRequest,
  context: HookContext,
) => HandlerResult<OutputFilterResult>;

export interface OutputAnnotation {
  range: { start: number; length: number };
  kind: "link" | "file" | "warning" | "info" | "custom";
  value: string;
  tooltip?: string;
}

export interface OutputRenderRequest {
  text: string;
  status: PluginOutputStatus;
  command?: string;
  isTerminal: boolean;
  annotations?: OutputAnnotation[];
}

export interface OutputRenderResult {
  text?: string;
  annotations?: OutputAnnotation[];
  suppress?: boolean;
  metadata?: JsonObject;
}

export type OutputRenderHandler = (
  request: OutputRenderRequest,
  context: HookContext,
) => HandlerResult<OutputRenderResult>;

export interface PluginErrorContext {
  command: string;
  rawMessage: string;
  exitCode?: number;
  signal?: number;
  sessionId?: string;
  remoteHostId?: string;
  route: ExecutionRoute;
}

export interface RecoveryAction {
  id: string;
  title: string;
  description?: string;
  kind: "retry" | "edit-command" | "open-url" | "run-command" | "custom";
  command?: string;
  url?: string;
  metadata?: JsonObject;
}

export interface ErrorExplanationResult {
  summary: string;
  detail?: string;
  recoveryActions?: RecoveryAction[];
  documentationURL?: string;
  metadata?: JsonObject;
}

export type ErrorExplanationHandler = (
  request: PluginErrorContext,
  context: HookContext,
) => HandlerResult<ErrorExplanationResult>;

export interface ErrorRecoveryResult {
  actions: RecoveryAction[];
  metadata?: JsonObject;
}

export type ErrorRecoveryHandler = (
  request: PluginErrorContext,
  context: HookContext,
) => HandlerResult<ErrorRecoveryResult>;

export interface AliasProviderRequest {
  prefix: string;
  command: string;
}

export type AliasProviderHandler = (
  request: AliasProviderRequest,
  context: HookContext,
) => HandlerResult<PluginAlias[]>;

export interface WorkflowProviderRequest {
  prefix: string;
  command: string;
}

export type WorkflowProviderHandler = (
  request: WorkflowProviderRequest,
  context: HookContext,
) => HandlerResult<PluginWorkflow[]>;

export interface HistoryProviderRequest {
  query: string;
  limit?: number;
  sessionId?: string;
}

export type HistoryProviderHandler = (
  request: HistoryProviderRequest,
  context: HookContext,
) => HandlerResult<HistoryEntry[]>;

export interface PathProviderRequest {
  command?: string;
  sessionId?: string;
}

export type PathProviderHandler = (
  request: PathProviderRequest,
  context: HookContext,
) => HandlerResult<string[]>;

export type ThemeProviderHandler = (
  context: HookContext,
) => HandlerResult<ThemeContribution[]>;

export type SettingsContributionHandler = (
  context: HookContext,
) => HandlerResult<PluginSettingsContribution>;

export interface ActionProviderRequest {
  session?: SessionSummary;
  inputText?: string;
}

export interface ActionDescriptor {
  id: string;
  title: string;
  description?: string;
  systemImage?: string;
  keywords?: string[];
  category?: string;
  requiresInput?: boolean;
}

export type ActionProviderHandler = (
  request: ActionProviderRequest,
  context: HookContext,
) => HandlerResult<ActionDescriptor[]>;

export interface ActionContext {
  inputText: string;
  outputText: string;
  sessionId?: string;
  remoteHostId?: string;
  workingDirectory?: string;
}

export interface ActionInvocation {
  actionId: string;
  context: ActionContext;
}

export interface ActionResult {
  output?: string;
  notification?: NotificationRequest;
  openURL?: string;
  metadata?: JsonObject;
}

export type ActionHandler = (
  request: ActionInvocation,
  context: HookContext,
) => HandlerResult<ActionResult>;

export type DiagnosticsProviderHandler = (
  context: HookContext,
) => HandlerResult<PluginDiagnosticItem[]>;

export type EventObserverHandler = (
  event: PluginEvent,
  context: HookContext,
) => MaybePromise<void>;

export interface PluginExtensionHandlers {
  "command.preprocess": CommandPreprocessHandler;
  "command.validate": CommandValidationHandler;
  "command.suggest": CommandSuggestionHandler;
  "command.resolve-route": CommandRouteHandler;
  "output.filter": OutputFilterHandler;
  "output.render": OutputRenderHandler;
  "error.explain": ErrorExplanationHandler;
  "error.recover": ErrorRecoveryHandler;
  "alias.provide": AliasProviderHandler;
  "workflow.provide": WorkflowProviderHandler;
  "history.provide": HistoryProviderHandler;
  "path.provide": PathProviderHandler;
  "theme.provide": ThemeProviderHandler;
  "settings.provide": SettingsContributionHandler;
  "action.provide": ActionProviderHandler;
  "action.execute": ActionHandler;
  "diagnostics.provide": DiagnosticsProviderHandler;
  "event.observe": EventObserverHandler;
}

export type PluginExtensionHandler<K extends PluginExtensionPoint> = PluginExtensionHandlers[K];

/* -------------------------------------------------------------------------- */
/* JSON-RPC 2.0 bridge contract                                               */
/* -------------------------------------------------------------------------- */

export interface RPCRequest {
  jsonrpc: "2.0";
  id: string;
  method: string;
  params: JsonValue;
}

export interface RPCNotification {
  jsonrpc: "2.0";
  method: string;
  params?: JsonValue;
}

export interface RPCError {
  code: number;
  message: string;
  data?: JsonValue;
}

export interface RPCSuccessResponse {
  jsonrpc: "2.0";
  id: string;
  result: JsonValue;
}

export interface RPCErrorResponse {
  jsonrpc: "2.0";
  id: string | null;
  error: RPCError;
}

export type RPCResponse = RPCSuccessResponse | RPCErrorResponse;

export type RPCErrorCode =
  | -32700
  | -32600
  | -32601
  | -32602
  | -32603
  | -32000
  | -32001
  | -32002
  | -32003
  | -32004
  | -32010
  | -32011
  | -32012;
