package io.github.yukiykchen.dsh.feature.home

import io.github.yukiykchen.dsh.data.createDshLocalStore
import io.github.yukiykchen.dsh.data.closeSafely
import io.github.yukiykchen.dsh.platform.supportsRelayBridge
import com.tencent.kuikly.core.annotations.Page
import com.tencent.kuikly.core.base.*
import com.tencent.kuikly.core.module.NetworkModule
import com.tencent.kuikly.core.module.RouterModule
import com.tencent.kuikly.core.module.SharedPreferencesModule
import com.tencent.kuikly.core.nvi.serialization.json.JSONObject
import com.tencent.kuikly.core.nvi.serialization.json.JSONArray
import com.tencent.kuikly.core.reactive.collection.ObservableList
import com.tencent.kuikly.core.reactive.ReactiveObserver
import com.tencent.kuikly.core.reactive.handler.*
import com.tencent.kuikly.core.timer.setTimeout
import com.tencent.kuikly.core.views.*
import kotlin.time.TimeMark
import kotlin.time.TimeSource
import kotlin.random.Random
import io.github.yukiykchen.dsh.ui.syncVisibleSessions
import io.github.yukiykchen.dsh.ui.PURETALK_APP_NAME
import io.github.yukiykchen.dsh.ui.DshTheme
import io.github.yukiykchen.dsh.feature.about.openDshAboutPage
import io.github.yukiykchen.dsh.ui.effectiveKeyboardHeight
import io.github.yukiykchen.dsh.framework.DshStreamLog
import io.github.yukiykchen.dsh.framework.bridgeModule
import io.github.yukiykchen.dsh.framework.dshPerfLog
import io.github.yukiykchen.dsh.platform.DshWebSocketModule
import io.github.yukiykchen.dsh.platform.BasePager
import io.github.yukiykchen.dsh.model.DshHostConnection
import io.github.yukiykchen.dsh.model.DshConnectionMode
import io.github.yukiykchen.dsh.model.DshSessionScope
import io.github.yukiykchen.dsh.model.DshSession
import io.github.yukiykchen.dsh.model.DshMessageRole
import io.github.yukiykchen.dsh.model.DshMessage
import io.github.yukiykchen.dsh.feature.connection.DshConnectionController
import io.github.yukiykchen.dsh.data.DshHostClient
import io.github.yukiykchen.dsh.data.DshLocalStore

@Page("home")
class DshHomePage : BasePager(), DshHomeContext {
    private var localStore: DshLocalStore? = null
    private val nativeHdsShell get() = pageData.params.optBoolean("nativeHdsShell")
    private var nativeWorkSteps by observable("compact")
    private val inlineChoices = DshInlineChoiceSelections(
        scope = this,
        connectionId = { activeConnectionId },
        codeAction = LocalCodeAction({ nativeHdsShell }) { request, done ->
            bridgeModule.callNativeMethod("localCode", request) { result ->
                if (!pageClosed) done(result ?: JSONObject())
            }
        },
        load = { acquireModule<SharedPreferencesModule>(SharedPreferencesModule.MODULE_NAME).getItem(it) },
        save = { key, value ->
            acquireModule<SharedPreferencesModule>(SharedPreferencesModule.MODULE_NAME).setItem(key, value)
        },
        photoActions = StudyPhotoActions(
            available = { nativeHdsShell },
            pick = { onPicked ->
                if (nativeHdsShell) bridgeModule.callNativeMethod("pickStudyPhoto", null) { result ->
                    val id = result?.optString("id").orEmpty()
                    if (id.isNotBlank()) {
                        if (!pageClosed) onPicked(id)
                        else bridgeModule.callNativeMethod("removeStudyPhoto", JSONObject().put("id", id), null)
                    }
                }
            },
            open = { id -> if (nativeHdsShell) bridgeModule.callNativeMethod(
                "openStudyPhoto", JSONObject().put("id", id), null,
            ) },
            remove = { id -> if (nativeHdsShell) bridgeModule.callNativeMethod(
                "removeStudyPhoto", JSONObject().put("id", id), null,
            ) },
            review = { sessionId, prompt, photoId ->
                if (nativeHdsShell) bridgeModule.callNativeMethod("prefillStudyPhoto",
                    JSONObject().put("sessionId", sessionId).put("prompt", prompt).put("id", photoId), null)
            },
        ),
        saveReplyNote = { sessionId, body ->
            if (nativeHdsShell) bridgeModule.callNativeMethod("saveReplyNote",
                JSONObject().put("sessionId", sessionId).put("body", body), null)
        },
        replyMenu = { canRemember, select ->
            bridgeModule.callNativeMethod("replyMenu", JSONObject().put("remember", canRemember)) { result ->
                if (!pageClosed) select(result?.optString("action").orEmpty())
            }
        },
        rememberReply = { sessionId, messageId, body ->
            if (nativeHdsShell) bridgeModule.callNativeMethod("rememberReply",
                JSONObject().put("sessionId", sessionId).put("messageId", messageId).put("body", body), null)
        },
    )
    private val demoKey get() = inlineChoices.key("builtin-demo", "visible")
    private val connection: DshConnectionController = DshConnectionController(
        scope = this,
        localStore = { localStore },
        supportsRelay = { pageData.supportsRelayBridge },
        createClient = ::createHostClient,
        listener = object : DshConnectionController.Listener {
            override fun onClientConnected() {
                loadRepository(preferredSessionId = activeSessionId)
                if (connection.isLocal) engineSettings.load()
            }
            override fun onClientReconnected() = loadRepository(preferredSessionId = activeSessionId)
            override fun onTransportStateChanged() = turnStatus.sync()
            override fun beforeSettingsShown() {
                dismissKeyboard()
            }
            override fun onSettingsVisibilityChanged(visible: Boolean) = dimSystemBars(visible)
            override fun onSettingsSaved(passphrase: String) {
                stopCurrentEngine()
                actions.openConnectionSetup(passphrase)
            }
            override fun onSetupRequired() = openConnectionSetup()
        },
    )
    override val hostClient: DshHostClient?
        get() = connection.client
    private val engineSettings = DshEngineSettings(this) { hostClient }
    /** Top bar status. Owned by [connection]; turn progress ("正在生成") is written here too. */
    private var connectionLabel: String
        get() = connection.statusLabel
        set(value) {
            connection.statusLabel = value
        }
    private var settingsPageVisible by observable(false)
    private val activeConnectionId: String
        get() = connection.sessionScope.storageKey

    private var sessions by observableList<DshSession>()
    private val visibleSessions by observableList<DshSession>()
    private var messages by observableList<DshMessage>()
    private var conversationPanelIds by observableList<String>()
    override var activeSessionId by observable("session-1")
        private set
    private var preferBlankHomeOnNextLoad = true
    private var draft by observable("")
    private var keyboardHeight by observable(0f)
    private var basePageHeight by observable(0f)
    private var keyboardAnimation by observable(Animation.easeInOut(DSH_HOME_ANIMATION_DURATION_S))
    private var sessionDrawerVisible by observable(false)
    private var sessionDrawerAnimated by observable(false)
    private var sessionDrawerMaskAnimated by observable(false)
    private var sessionDrawerMaskAnimation by observable(Animation.linear(0f))
    private var inputView: TextAreaView? = null
    private var repositoryRequestGeneration = 0
    private var pageClosed = false
    private var sessionCreationPending = false
    private val pendingSessionSelections = mutableSetOf<String>()
    private var inputFocused = false
    private var perfTraceSequence = 0
    private var localMessageSequence = 0L
    private val localMessagePrefix = Random.Default.nextLong().toULong().toString(16)
    private val sessionCoordinator = DshHomeSessionCoordinator(
        panelLimit = CONVERSATION_PANEL_CACHE_LIMIT,
        cacheWarmLimit = SESSION_CACHE_WARM_LIMIT,
    )
    private val queue = DshQueueController(this)
    private val jobs = DshJobsController(this)
    private val goal = DshGoalController(this)
    private val models = DshModelPickerController(this)
    private val providerSettings = DshProviderSettings(this, { hostClient }) { models.load(activeSessionId) }
    private val interactions = DshInteractionController(
        ctx = this,
        onApprovalRejected = { connectionLabel = it },
        onQuestionAnswered = { loadWebTimeline(it, scrollToEndAfterLoad = true) },
    )
    private val workspaces = DshWorkspaceController(
        ctx = this,
        onBrowserOpening = { closeSessionDrawer() },
        onWorkspaceAdopted = { loadRepository(preferredSessionId = activeSessionId) },
    )
    private val credentials = DshCredentialController(
        ctx = this,
        onVisibilityChanged = { dimSystemBars(it) },
        onSaved = {
            dismissKeyboard()
            connectionLabel = "会话服务已更新"
            loadRepository()
        },
    )
    private val turnStatus: DshTurnStatusTicker = DshTurnStatusTicker(this) { turn.streaming || turn.stopButtonVisible || sessionRunning }
    private val sessionStore = DshSessionMessageStore(
        scope = this,
        localStore = { localStore },
        connectionId = { activeConnectionId },
        isBlank = { isBlankSession(it) },
        listener = object : DshSessionMessageStore.Listener {
            override fun onDiskLoaded(sessionId: String, preload: Boolean, scrollToEndAfterLoad: Boolean) {
                if (!preload || conversationPanelIds.size < CONVERSATION_PANEL_CACHE_LIMIT) {
                    ensureConversationPanel(sessionId)
                }
                realizeSessionAfterData(sessionId, scrollToEndAfterLoad)
                completePendingSessionSelection(sessionId)
            }

            override fun onReady(sessionId: String) = completePendingSessionSelection(sessionId)
        },
    )
    private val scroller: DshConversationScroller = DshConversationScroller(this, { messages }, { turn.liveId })
    private val turn: DshStreamingTurnController = DshStreamingTurnController(
        ctx = this,
        messages = { messages },
        scroller = scroller,
        listener = object : DshStreamingTurnController.Listener {
            override fun isConnectionActive() = connection.isActive()
            override fun onStatusLabel(label: String) {
                connectionLabel = label
            }
            override fun onActivityChanged() = turnStatus.sync()
            override fun onCardsReady(sessionId: String, messageId: String) {
                inlineChoices.beginCardEntrance(sessionId, messageId)
            }
            override fun persist(sessionId: String) = sessionStore.persist(sessionId, messages)
            override fun detachStreams(sessionId: String) { hostClient?.detachLiveStreams(sessionId) }
        },
    )
    private val disclosures = DshDisclosureStore(this) { scroller.refresh(activeSessionId) }
    private val attachments = DshAttachmentCache(this, onLoaded = { sessionId ->
        val next = sessionStore.state(sessionId).toList()
        if (activeSessionId == sessionId) replaceMessagesIfChanged(next)
        else sessionStore.put(sessionId, ObservableList<DshMessage>().also { it.addAll(next) })
    })
    private val liveEvents = DshLiveEventPresenter(
        messages = { messages },
        splitBeforeTool = { turn.splitBeforeTool() },
        refresh = { scroller.refresh(activeSessionId) },
        scrollToEnd = { scroller.scrollToEnd() },
        loadAttachment = { attachments.load(activeSessionId, it) },
    )
    private val history = DshHomeHistoryController(
        ctx = this,
        onTimeline = { sessionId, projected, scrollToEnd, forceReplace ->
            sessionStore.markReady(sessionId)
            replaceMessagesIfChanged(projected, forceReplace)
            if (projected.isNotEmpty()) sessionStore.persist(sessionId, messages)
            projected.mapNotNull { it.attachmentId }.forEach { attachments.load(sessionId, it) }
            completePendingSessionSelection(sessionId)
            realizeSessionAfterData(sessionId, scrollToEnd)
        },
        onFailure = { sessionId, forceReplace ->
            if (forceReplace && !sessionRunning && (turn.streaming || turn.stopButtonVisible)) {
                turn.finishFromHistory(sessionId)
            }
        },
    )
    private var sessionRunning by observable(false)

    private val drawerAnimator = DshSessionDrawerAnimator(
        scope = this,
        drawerVisible = { sessionDrawerVisible },
        setDrawerVisible = { sessionDrawerVisible = it },
        setDrawerAnimated = { sessionDrawerAnimated = it },
        setMaskAnimated = { sessionDrawerMaskAnimated = it },
        setMaskAnimation = { sessionDrawerMaskAnimation = it },
        warmCache = { warmRecentSessionCache(scrollToEndAfterLoad = false) },
    )
    private val actions: DshHomePageActions by lazy { DshHomePageActions(
        pageData = { pageData },
        bridge = { bridgeModule },
        openPage = { name, data ->
            acquireModule<RouterModule>(RouterModule.MODULE_NAME).openPage(name, data)
        },
        dismissKeyboard = { dismissKeyboard() },
        setSettingsPageVisible = { settingsPageVisible = it },
        credentials = credentials,
        connection = connection,
        goal = goal,
        turn = turn,
    ) }
    /** Close the topmost overlay before navigating away from the page. */
    internal val overlayBackCallback = object : BackPressCallback() {
        override fun handleOnBackPressed() {
            when {
                workspaces.handleBack() -> Unit
                connection.settingsVisible -> connection.closeSettings()
                settingsPageVisible -> {
                    if (engineSettings.goBack()) providerSettings.close() else closeSettingsPage()
                }
                credentials.visible -> closeCredentialSettings()
                models.visible -> models.close()
                sessionDrawerVisible -> closeSessionDrawer()
                else -> acquireModule<RouterModule>(RouterModule.MODULE_NAME).closePage()
            }
        }
    }

    override fun created() {
        super.created()
        basePageHeight = pagerData.pageViewHeight
        DshTheme.dark = pageData.params.optBoolean("nativeDark")
        val startedAt = TimeSource.Monotonic.markNow()
        dshPerfLog("startup.created.begin", startedAt)
        val databaseDir = pageData.params.optString("databaseDir")
        if (databaseDir.isNotEmpty()) {
            localStore = runCatching {
                createDshLocalStore("$databaseDir/dsh.db")
            }.getOrNull()
        }
        val localPort = pageData.params.optInt("localDshPort")
        val localToken = pageData.params.optString("localDshToken")
        val localHost = if (localPort in 1..65535 && localToken.isNotBlank()) {
            DshHostConnection("http://127.0.0.1:$localPort", localToken)
        } else null
        pageData.params.put("localDshToken", "")
        connection.configure(
            mode = when (pageData.params.optString("connectionMode")) {
                "local" -> DshConnectionMode.LOCAL
                "ssh", "remote" -> DshConnectionMode.SSH
                else -> DshConnectionMode.RELAY
            },
            profileId = pageData.params.optString("profileId").ifEmpty { DshSessionScope.DEFAULT_REMOTE_PROFILE_ID },
            localHost = localHost,
        )
        connection.sshForm.passphrase = pageData.params.optString("keyPassphrase")
        pageData.params.put("keyPassphrase", "")
        restoreCachedSessions()
        if (sessions.isEmpty()) {
            messages = ObservableList()
            createSession()
        }
        dshPerfLog("startup.restoreCachedSessions.done", startedAt)
        ensureConversationPanel(activeSessionId)
        sessionStore.preload(sessions.map { it.id })
        dshPerfLog("startup.preloadAllSessionMessages.scheduled", startedAt)
        setTimeout(pagerId, SESSION_CACHE_WARM_START_DELAY_MS) {
            warmRecentSessionCache(scrollToEndAfterLoad = false)
        }
        setTimeout(pagerId, 0) { if (!pageClosed) connection.start() }
        getBackPressHandler().addCallback(overlayBackCallback)
        dshPerfLog("startup.created.end", startedAt)
    }

    override fun pageWillDestroy() {
        pageClosed = true
        if (nativeHdsShell) {
            ReactiveObserver.unbindValueChange(this)
            bridgeModule.unwatchPureTalkShell()
        }
        history.dispose()
        models.dispose()
        credentials.dispose()
        interactions.dispose()
        queue.dispose()
        goal.dispose()
        jobs.dispose()
        workspaces.dispose()
        drawerAnimator.dispose()
        actions.stopCurrentEngine(disposing = true)
        attachments.close()
        sessionStore.close()
        localStore.closeSafely()
        super.pageWillDestroy()
    }

    override fun body(): ViewBuilder {
        val ctx = this
        val wide = !nativeHdsShell && pagerData.pageViewWidth >= 720f
        return {
            dshPerfLog("body.builder.begin")
            View {
                attr {
                    flex(1f)
                    flexDirectionColumn()
                    backgroundColor(DshTheme.canvas)
                    if (!ctx.nativeHdsShell) paddingTop(pagerData.statusBarHeight)
                }

                if (!ctx.nativeHdsShell) DshTopBar(
                    title = { ctx.sessions.firstOrNull { it.id == ctx.activeSessionId && !it.blank }?.title ?: PURETALK_APP_NAME },
                    connection = { ctx.connectionLabel },
                    onOpenHistory = {
                        ctx.dismissKeyboard()
                        ctx.openSessionDrawer()
                    },
                    onNewSession = ctx::createSession,
                    onOpenSettings = ctx::openSettingsPage,
                )

                DshHomeContent(
                    backgroundColor = DshTheme.canvasValue,
                    animationDurationSeconds = DSH_HOME_ANIMATION_DURATION_S,
                    wide = wide,
                    pageWidth = ctx.pagerData.pageViewWidth,
                    pagerId = ctx.pagerId,
                    panelCount = { ctx.conversationPanelIds.size },
                    sessions = { ctx.sessions },
                    visibleSessions = { ctx.visibleSessions },
                    activeSessionId = { ctx.activeSessionId },
                    sessionDrawerVisible = { ctx.sessionDrawerVisible },
                    sessionDrawerAnimated = { ctx.sessionDrawerAnimated },
                    sessionDrawerMaskAnimated = { ctx.sessionDrawerMaskAnimated },
                    sessionDrawerMaskAnimation = { ctx.sessionDrawerMaskAnimation },
                    workspaceGroups = { ctx.workspaces.groups },
                    modelLabel = { ctx.models.selectedLabel },
                    sessionRunning = { ctx.sessionRunning },
                    queueCount = { ctx.queue.items.size },
                    jobCount = { ctx.jobs.items.size },
                    homeConversation = { width -> ctx.homeConversation(this, width) },
                    closeSessionDrawer = { ctx.closeSessionDrawer() },
                    selectSession = { id -> ctx.selectSession(id) },
                    openSettingsPage = { ctx.openSettingsPage() },
                    createSession = { ctx.createSession() },
                )

                DshHomeOverlays(
                    settingsPageVisible = { ctx.settingsPageVisible },
                    closeSettingsPage = { ctx.closeSettingsPage() },
                    openAbout = {
                        ctx.closeSettingsPage()
                        ctx.openDshAboutPage()
                    },
                    closeCredentialSettings = { ctx.closeCredentialSettings() },
                    openCredentialSettings = { ctx.openCredentialSettings() },
                    connection = ctx.connection,
                    models = ctx.models,
                    credentials = ctx.credentials,
                    engineSettings = ctx.engineSettings,
                    providerSettings = ctx.providerSettings,
                    workspaces = ctx.workspaces,
            stopCurrentEngine = { ctx.stopCurrentEngine() },
                )
            }
        }
    }

    /** The conversation column is identical in the wide and narrow layouts; only its width differs. */
    private fun homeConversation(container: ViewContainer<*, *>, availableWidth: Float) {
        container.DshHomeConversation(
            DshHomeConversationBinding(
                conversationIds = { conversationPanelIds },
                activeConversationId = { activeSessionId },
                messagesForSession = { sessionStore.state(it) },
                streaming = { turn.streaming },
                streamingMessageId = { turn.liveId },
                streamingContent = { turn.liveContent },
                scrollerRef = { id, ref -> scroller.bindScroller(id, ref) },
                messageRef = { sessionId, messageId, ref -> scroller.bindRow(sessionId, messageId, ref) },
                draft = { draft },
                nativeChrome = nativeHdsShell,
                listTopInset = pageData.params.optDouble("nativeTitleBarHeight", 0.0).toFloat(),
                workSteps = { if (nativeHdsShell) nativeWorkSteps else "full" },
                setDraft = { draft = it },
                skills = { history.skills },
                                keyboardHeight = { keyboardHeight },
                keyboardAnimation = { keyboardAnimation },
                stopButtonVisible = { turn.stopButtonVisible },
                inputRef = { inputView = it.view },
                onInputFocusChange = { inputFocused = it },
                onKeyboardHeightChange = { updateKeyboard(it) },
                onSend = { sendDraft() },
                onStop = { stopStream() },
                onDismissKeyboard = { dismissKeyboard() },
                onUserListScroll = { scroller.onUserScroll(it) },
                modelLabel = { models.selectedLabel },
                onOpenModels = { openModelPicker() },
                isDisclosureExpanded = { disclosures.isExpanded(it) },
                onToggleDisclosure = { disclosures.toggle(it) },
                isBodyDisclosureExpanded = { disclosures.isBodyExpanded(it) },
                onToggleBodyDisclosure = { disclosures.toggleBody(it) },
                isJsonNodeExpanded = { messageId, nodeId -> disclosures.isJsonNodeExpanded(messageId, nodeId) },
                onToggleJsonNode = { messageId, nodeId -> disclosures.toggleJsonNode(messageId, nodeId) },
                onCopyToolContent = {
                    bridgeModule.copyToPasteboard(it)
                    bridgeModule.toast("已复制")
                },
                attachmentDataUrl = { sessionId, id -> attachments.dataUrl(sessionId, id) },
                onOpenLink = { link ->
                    bridgeModule.callNativeMethod("openConversationLink", JSONObject().put("link", link), null)
                },
                onExportReply = if (nativeHdsShell) { content ->
                    bridgeModule.callNativeMethod("exportReply", JSONObject().put("content", content), null)
                } else null,
                onStudyPrompt = { content ->
                    if (nativeHdsShell) {
                        bridgeModule.callNativeMethod("prefillStudyPrompt",
                            JSONObject().put("prompt", content), null)
                    } else {
                        draft = listOf(draft, content).filter { it.isNotBlank() }.joinToString("\n\n")
                    }
                },
                inlineChoices = inlineChoices,
                bodyFontSize = engineSettings::bodyFontSize,
                codeFontSize = engineSettings::codeFontSize,
                queue = queue,
                jobs = jobs,
                goal = goal,
                interactions = interactions,
                sessionRunning = { sessionRunning },
                isBlankConversation = { sessions.isEmpty() || isBlankSession() },
                conversationListEpoch = { sessionStore.epochFor(it) },
                connectionLabel = { connectionLabel },
                turnElapsedMs = { turnStatus.elapsedMs.toLong() },
            ),
            availableWidth,
        )
    }

    override fun viewDidLoad() {
        super.viewDidLoad()
        if (nativeHdsShell) {
            nativeWorkSteps = pageData.params.optString("nativeWorkSteps").ifEmpty { "compact" }
            ReactiveObserver.bindValueChange(this) {
                val running = turn.streaming || sessionRunning
                val blank = (sessions.isEmpty() || isBlankSession()) && messages.isEmpty() && !running
                val demo = blank && inlineChoices.selected(demoKey) == "1"
                val skills = JSONArray().apply {
                    history.skills.forEach { skill ->
                        put(JSONObject().put("name", skill.name).put("description", skill.description))
                    }
                }
                // Transport status is observable, while the Host readiness check reads its current snapshot.
                val status = connectionLabel
                val chrome = JSONObject()
                    .put("sessionId", activeSessionId)
                    .put("model", models.selectedLabel)
                    .put("ready", sessions.isNotEmpty() && status.isNotEmpty() && hostClient?.isProductReady() == true)
                    .put("stopping", turn.stopButtonVisible)
                    .put("generating", running)
                    .put("welcome", blank && !demo)
                    .put("demo", demo)
                    .put("skills", skills)
                ReactiveObserver.addLazyTaskUtilEndCollectDependency {
                    if (!pageClosed) bridgeModule.callNativeMethod("updateConversationChrome", chrome, null)
                }
            }
            bridgeModule.watchPureTalkShell { event ->
            if (!pageClosed) when (event?.optString("action")) {
                "pythonLog" -> {
                    val output = runCatching { JSONObject(event?.optString("id").orEmpty()) }.getOrNull()
                    if (output != null) inlineChoices.codeAction?.receive(output)
                }
                "newSession" -> createSession()
                "newSessionWithPreset" -> event?.optString("id").orEmpty()
                    .takeIf { it.isNotEmpty() }?.let { createSessionWithPreset(it) }
                "selectSession" -> event?.optString("id").orEmpty().takeIf { it.isNotEmpty() }?.let(::selectSession)
                "reloadSessions" -> hostClient?.let { client ->
                    val preferred = event?.optString("id").orEmpty().ifEmpty { activeSessionId }
                    client.refreshWorkspaceBaseline {
                        if (!pageClosed && hostClient === client) loadRepository(preferred)
                    }
                }
                "modelSelected" -> models.load(activeSessionId)
                "updateWorkSteps" -> {
                    nativeWorkSteps = event?.optString("id").orEmpty()
                }
                "sendNativeDraft" -> {
                    val request = runCatching { JSONObject(event?.optString("id").orEmpty()) }.getOrNull()
                    if (request != null && request.optString("sessionId") == activeSessionId && !turn.streaming) {
                        draft = request.optString("text")
                        sendDraft(request.optJSONObject("attachment"), request.optString("projectContext").take(3500),
                            request.optString("requestId"), request.optBoolean("resume"), request.optString("originalId"),
                            request.optString("previewRevision"))
                    }
                }
                "stopNativeTurn" -> stopStream()
                "focusNativeComposer" -> {
                    inputFocused = true
                    if (!turn.streaming) scroller.scrollToEnd()
                }
                "blurNativeComposer" -> inputFocused = false
                "openNativeDemo" -> if (inlineChoices.selected(demoKey) != "1") inlineChoices.toggle(demoKey)
                "reloadSettings" -> {
                    engineSettings.load()
                    models.load(activeSessionId)
                }
                "colorMode" -> DshTheme.dark = event?.optString("id") == "dark"
                else -> Unit
            }
            }
        }
        addTaskWhenPagerUpdateLayoutFinish {
            refreshMountedSessionRenderTrees()
        }
    }

    private fun openSessionDrawer() = drawerAnimator.open()

    private fun closeSessionDrawer() = drawerAnimator.close()

    private fun refreshVisibleSessions() = syncVisibleSessions(sessions, visibleSessions)

    private fun loadRepository(preferredSessionId: String? = null) {
        val hostRepository = hostClient ?: return
        val generation = hostRepository.currentConnectionState().generation
        val request = ++repositoryRequestGeneration
        hostRepository.loadSessions({ snapshot ->
            if (!acceptsRequest(hostRepository, generation) || request != repositoryRequestGeneration) return@loadSessions
            val loaded = hostRepository.activeSessions(snapshot)
            val loadedIds = loaded.map { it.id }.toSet()
            sessions.map { it.id }
                .filterNot { loadedIds.contains(it) }
                .forEach {
                    sessionStore.forget(it)
                    conversationPanelIds.remove(it)
                    scroller.forget(it)
                    attachments.forget(it)
                }
            sessions.clear()
            sessions.addAll(loaded)
            refreshVisibleSessions()
            localStore?.replaceSessionsAsync(activeConnectionId, loaded)
            sessionStore.preload(sessions.map { it.id })
            connectionLabel = if (loaded.isEmpty()) "已连接 · 无会话" else "已连接 · 正在同步会话"
            if (loaded.isNotEmpty()) {
                val preferBlankHome = preferBlankHomeOnNextLoad
                preferBlankHomeOnNextLoad = false
                val nextId = if (preferBlankHome) {
                    loaded.firstOrNull { it.blank }?.id
                } else {
                    loaded.firstOrNull { it.id == preferredSessionId }?.id
                        ?: loaded.firstOrNull { !it.blank }?.id
                        ?: loaded.first().id
                }
                workspaces.refreshGroups()
                if (nextId == null) {
                    messages = ObservableList()
                    createSession()
                    return@loadSessions
                }
                activeSessionId = nextId
                publishNativeSession(nextId)
                sessionRunning = loaded.firstOrNull { it.id == activeSessionId }?.running == true
                queue.refresh()
                jobs.refresh()
                interactions.refresh()
                models.load(activeSessionId)
                loadHistory(activeSessionId, scrollToEndAfterLoad = false)
                if (turn.streaming || turn.stopButtonVisible || sessionRunning) {
                    resyncStreamingWithHost(activeSessionId, "session-list")
                }
            } else {
                preferBlankHomeOnNextLoad = false
                messages = ObservableList()
                createSession()
            }
        }, { error ->
            if (!acceptsRequest(hostRepository, generation) || request != repositoryRequestGeneration) return@loadSessions
            connectionLabel = "内核连接失败"
            restoreCachedSessions()
            if (sessions.isEmpty()) {
                messages.clear()
                messages.add(DshMessage("load-error", DshMessageRole.ERROR, error))
            } else {
                connectionLabel = "连接失败 · 已显示缓存"
            }
        })
    }

    /** Build the client for a freshly opened transport and route its events into the page. */
    private fun createHostClient(endpoint: DshHostConnection): DshHostClient {
        val clientGeneration = connection.clientGeneration
        val callbacks = createHomeHostCallbacks(
            activeSessionId = { activeSessionId },
            handleRuntimeState = { state -> connection.handleRuntimeState(state) },
            refreshQueue = { queue.refresh() },
            refreshInteractions = { interactions.refresh() },
            refreshJobs = { jobs.refresh() },
            sessionRunning = { sessionRunning },
            setSessionRunning = { sessionRunning = it },
            resyncStreaming = { sessionId, reason -> resyncStreamingWithHost(sessionId, reason) },
            syncTurnStatus = { turnStatus.sync() },
            setConnectionLabel = { connectionLabel = it },
            applyGoalProjection = { goal.applyProjection(it) },
            showRunningTool = liveEvents::showRunningTool,
            settleRunningTool = liveEvents::settleRunningTool,
            showContextInjection = liveEvents::showContextInjection,
            showAssistantBlocks = { event ->
                val data = io.github.yukiykchen.dsh.data.dshAssistantModel(event)
                if (data != null) turn.recordAssistantModel(data)
                liveEvents.showAssistantBlocks(event)
            },
            loadSkills = { loadSkills(it) },
            loadModels = { models.load(it) },
            loadWebTimeline = { loadWebTimeline(it, scrollToEndAfterLoad = true) },
            acceptsClient = { !pageClosed && connection.isActive() && connection.clientGeneration == clientGeneration },
        )
        return DshHostClient(
            network = acquireModule<NetworkModule>(NetworkModule.MODULE_NAME),
            webSocket = acquireModule<DshWebSocketModule>(DshWebSocketModule.MODULE_NAME),
            connection = endpoint,
            pagerId = pagerId,
            onState = callbacks.onState,
            onQueueSnapshot = callbacks.onQueueSnapshot,
            onJobsSnapshot = callbacks.onJobsSnapshot,
            onSessionStatus = callbacks.onSessionStatus,
            onProjection = { sessionId, key, value, seq ->
                callbacks.onProjection(sessionId, key, value, seq)
                if (sessionId == activeSessionId && key in nativeSessionProjectionKeys) {
                    publishNativeSession(sessionId)
                }
            },
            onSessionEvent = callbacks.onSessionEvent,
            onRemoteEvent = callbacks.onRemoteEvent,
            onPendingInteraction = callbacks.onPendingInteraction,
        ).also { it.start() }
    }

    private fun openCredentialSettings() = actions.openCredentialSettings()

    private fun openSettingsPage() {
        actions.openSettingsPage()
        if (connection.isLocal) engineSettings.load()
    }

    private fun closeSettingsPage() {
        engineSettings.resetNavigation()
        providerSettings.close()
        actions.closeSettingsPage()
    }

    private fun stopCurrentEngine() = actions.stopCurrentEngine()

    private fun openConnectionSetup() = actions.openConnectionSetup()

    private fun closeCredentialSettings() = actions.closeCredentialSettings()

    private fun dimSystemBars(dimmed: Boolean) = actions.dimSystemBars(dimmed)

    private fun createSession() = createSessionWithPreset()

    private fun createSessionWithPreset(agentPreset: String? = null) {
        if (pageClosed || sessionCreationPending) return
        val traceId = ++perfTraceSequence
        val startedAt = TimeSource.Monotonic.markNow()
        dshPerfLog("newSession.$traceId.click", startedAt)
        val hostRepository = hostClient ?: run {
            closeSessionDrawer()
            bridgeModule.toast("会话服务尚未连接")
            return
        }
        val generation = hostRepository.currentConnectionState().generation
        val originSessionId = activeSessionId
        dismissKeyboard()
        closeSessionDrawer()
        val currentWorkspaceId = hostRepository.workspaceIdForSession(activeSessionId)
        val blankSession = if (agentPreset == null) hostRepository.blankSessionInWorkspace(currentWorkspaceId) else null
        if (blankSession != null) {
            if (blankSession.id != activeSessionId) {
                selectSession(blankSession.id)
            } else {
                applyActiveSessionChrome()
            }
            loadSkills(blankSession.id)
            setTimeout(pagerId, 0) { models.load(blankSession.id) }
            return
        }
        dshPerfLog("newSession.$traceId.ui.cleared", startedAt)
        dshPerfLog("newSession.$traceId.host.create.request", startedAt)
        sessionCreationPending = true
        hostRepository.createSession(currentWorkspaceId, { sessionId ->
            sessionCreationPending = false
            if (!acceptsRequest(hostRepository, generation)) return@createSession
            dshPerfLog("newSession.$traceId.host.create.response:$sessionId", startedAt)
            val created = DshSession(
                id = sessionId,
                title = "新会话",
                workspace = "Host",
                updatedLabel = "",
                blank = true,
            )
            // Keep the existing sessions when creating a new one. Clearing
            // this list also rewrites SQLite with only the newly created row.
            if (sessions.none { it.id == created.id }) {
                sessions.add(0, created)
                refreshVisibleSessions()
            }
            localStore?.replaceSessionsAsync(activeConnectionId, sessions.toList())
            if (activeSessionId != originSessionId) return@createSession
            turn.detachForSessionSwitch()
            sessionStore.put(activeSessionId, messages)
            activeSessionId = sessionId
            publishNativeSession(sessionId)
            messages = ObservableList()
            sessionStore.put(sessionId, messages)
            sessionStore.markReady(sessionId)
            ensureConversationPanel(sessionId)
            dshPerfLog("newSession.$traceId.ui.ready", startedAt)
            draft = ""
            applyActiveSessionChrome()
            setTimeout(pagerId, 0) {
                if (activeSessionId == sessionId) {
                    loadSkills(sessionId)
                    models.load(sessionId)
                }
            }
        }, { error ->
            sessionCreationPending = false
            if (!acceptsRequest(hostRepository, generation)) return@createSession
            dshPerfLog("newSession.$traceId.host.create.error:$error", startedAt)
            connectionLabel = "新会话创建失败"
            messages.add(DshMessage(nextLocalMessageId("session-create-error"), DshMessageRole.ERROR, error))
        }, agentPreset = agentPreset)
    }

    private fun loadHistory(
        sessionId: String,
        scrollToEndAfterLoad: Boolean = true,
    ) {
        // Show the selected session immediately. The Host history request is
        // remote and can take a moment, so keeping the previous list here
        // makes a session switch look stuck.
        messages = sessionStore.state(
            sessionId,
            scrollToEndAfterLoad = scrollToEndAfterLoad,
        )
        ensureConversationPanel(sessionId)
        fetchHostHistory(sessionId, scrollToEndAfterLoad)
    }

    private fun fetchHostHistory(
        sessionId: String,
        scrollToEndAfterLoad: Boolean = true,
    ) {
        loadSkills(sessionId)
        loadWebTimeline(sessionId, scrollToEndAfterLoad)
    }

    private fun loadWebTimeline(
        sessionId: String,
        scrollToEndAfterLoad: Boolean = true,
        forceReplace: Boolean = false,
        afterApply: () -> Unit = {},
    ) = history.loadTimeline(sessionId, scrollToEndAfterLoad, forceReplace, afterApply)

    private fun resyncStreamingWithHost(sessionId: String, reason: String) {
        if (sessionId != activeSessionId) return
        DshStreamLog.i(
            "ui.resync.begin reason=$reason session=$sessionId running=$sessionRunning streaming=${turn.streaming} stop=${turn.stopButtonVisible}",
        )
        // A local prompt is already painting this turn. Reloading the web
        // timeline remounts every markdown bubble and delays the first token.
        if (reason == "host-session-running" && turn.isLocalPromptInFlight()) {
            DshStreamLog.i(
                "ui.resync.skip-local-stream reason=$reason session=$sessionId live=${turn.liveId}",
            )
            return
        }
        if (sessionRunning) {
            loadWebTimeline(sessionId, scrollToEndAfterLoad = true, forceReplace = true) {
                turn.resumeFromHistory(sessionId, reason)
            }
        } else {
            val forceReplace = turn.streaming || turn.stopButtonVisible
            loadWebTimeline(sessionId, scrollToEndAfterLoad = true, forceReplace = forceReplace) {
                turn.finishFromHistory(sessionId)
                connectionLabel = "已连接"
                DshStreamLog.i("ui.resync.settled reason=$reason session=$sessionId messages=${messages.size}")
            }
        }
    }

    private fun loadSkills(sessionId: String) = history.loadSkills(sessionId)

    private fun restoreCachedSessions() {
        val store = localStore ?: return
        val cached = runCatching { store.loadSessions(activeConnectionId) }.getOrDefault(emptyList())
        if (cached.isEmpty()) return
        sessions.clear()
        sessions.addAll(cached)
        refreshVisibleSessions()
        val homeId = cached.firstOrNull { it.blank }?.id
        if (homeId != null) {
            activeSessionId = homeId
            val state = sessionStore.state(homeId, loadFromDisk = false)
            state.clear()
            sessionStore.markReady(homeId)
            messages = state
            ensureConversationPanel(homeId)
            return
        }
        val state = ObservableList<DshMessage>()
        messages = state
        sessionStore.put(activeSessionId, state)
        sessionStore.markReady(activeSessionId)
        ensureConversationPanel(activeSessionId)
    }

    private fun selectSession(id: String) {
        val traceId = ++perfTraceSequence
        val startedAt = TimeSource.Monotonic.markNow()
        dshPerfLog("switch.$traceId.request:$id", startedAt)
        dismissKeyboard()
        if (id == activeSessionId) {
            dshPerfLog("switch.$traceId.same-session", startedAt)
            return
        }
        val readyIds = if (sessionStore.isReady(id)) setOf(id) else emptySet()
        when (sessionCoordinator.selectionResult(id, activeSessionId, readyIds, conversationPanelIds.toSet())) {
            DshHomeSessionCoordinator.SelectionResult.READY -> Unit
            DshHomeSessionCoordinator.SelectionResult.WAIT_FOR_DATA -> {
            pendingSessionSelections.add(id)
            dshPerfLog("switch.$traceId.wait-data", startedAt)
            return
            }
            DshHomeSessionCoordinator.SelectionResult.WAIT_FOR_PANEL -> {
            ensureConversationPanel(id)
            addTaskWhenPagerUpdateLayoutFinish {
                dshPerfLog("switch.$traceId.panel.layout-finished", startedAt)
                if (activeSessionId != id) selectSession(id)
            }
            return
            }
        }
        selectMountedSession(id, traceId, startedAt)
    }

    private fun selectMountedSession(id: String, traceId: Int = 0, startedAt: TimeMark? = null) {
        if (id == activeSessionId) return
        dshPerfLog("switch.$traceId.mounted.begin", startedAt)
        scroller.refresh(id)
        turn.detachForSessionSwitch()
        sessionStore.put(activeSessionId, messages)
        val nextMessages = sessionStore.state(id, loadFromDisk = false)
        ensureConversationPanel(id)
        messages = nextMessages
        activeSessionId = id
        publishNativeSession(id)
        dshPerfLog("switch.$traceId.active-state-swapped", startedAt)
        scroller.scrollToEnd()
        addTaskWhenPagerUpdateLayoutFinish {
            scroller.refresh(id)
            dshPerfLog("switch.$traceId.layout.realized", startedAt)
            if (activeSessionId == id) scroller.scrollToEnd()
        }
        // Invalidate any in-flight request for the previous session before
        // starting the new one, so an old response cannot repaint this view.
        history.invalidateHistory()
        sessionStore.loadFromDisk(id)
        fetchHostHistory(id)
        setTimeout(pagerId, 0) {
            if (activeSessionId == id) models.load(id)
        }
        draft = ""
        applyActiveSessionChrome()
        dshPerfLog("switch.$traceId.end", startedAt)
    }

    private fun isBlankSession(sessionId: String = activeSessionId): Boolean =
        sessions.firstOrNull { it.id == sessionId }?.blank == true

    private fun applyActiveSessionChrome() = refreshHomeSessionControllers(interactions, goal, queue, jobs)

    private fun refreshMountedSessionRenderTrees() = conversationPanelIds.toList().forEach { scroller.refresh(it) }

    private fun realizeSessionAfterData(
        sessionId: String,
        scrollToEndAfterLoad: Boolean = true,
    ) {
        scroller.refresh(sessionId)
        addTaskWhenPagerUpdateLayoutFinish {
            scroller.refresh(sessionId)
            if (scrollToEndAfterLoad && activeSessionId == sessionId) scroller.scrollToEnd()
        }
        setTimeout(pagerId, 16) {
            scroller.refresh(sessionId)
            if (scrollToEndAfterLoad && activeSessionId == sessionId) scroller.scrollToEnd()
        }
    }

    private fun completePendingSessionSelection(sessionId: String) {
        if (!pendingSessionSelections.remove(sessionId)) return
        setTimeout(pagerId, 0) {
            if (activeSessionId != sessionId) selectSession(sessionId)
        }
    }

    private fun warmRecentSessionCache(
        sessionIds: kotlin.collections.List<String> = sessionCoordinator.sessionsToWarm(
            sessions.map { it.id }, activeSessionId, conversationPanelIds.toSet(),
        ),
        index: Int = 0,
        scrollToEndAfterLoad: Boolean = true,
    ) {
        if (pageClosed || index >= sessionIds.size) return
        sessionStore.state(
            sessionIds[index],
            loadFromDisk = true,
            scrollToEndAfterLoad = scrollToEndAfterLoad,
        )
        if (sessionStore.isReady(sessionIds[index])) {
            ensureConversationPanel(sessionIds[index])
        }
        setTimeout(pagerId, SESSION_CACHE_WARM_INTERVAL_MS) {
            warmRecentSessionCache(sessionIds, index + 1, scrollToEndAfterLoad)
        }
    }

    private fun ensureConversationPanel(sessionId: String) {
        if (conversationPanelIds.contains(sessionId)) return
        sessionCoordinator.evictionTarget(conversationPanelIds.toList(), activeSessionId)?.let { evictedId ->
            conversationPanelIds.remove(evictedId)
            scroller.forget(evictedId)
        }
        conversationPanelIds.add(sessionId)
    }

    private fun sendDraft(attachment: JSONObject? = null, projectContext: String = "", requestId: String = "",
                          resume: Boolean = false, originalId: String = "", previewRevision: String = "") {
        dismissKeyboard()
        val prompt = draft.trim()
        if ((!resume && prompt.isEmpty() && attachment == null) || turn.streaming) return
        val hostRepository = hostClient
        if (hostRepository == null) {
            connectionLabel = "本地内核尚未连接"
            messages.add(DshMessage(
                nextLocalMessageId("send-engine-error"),
                DshMessageRole.ERROR,
                "本机内核尚未就绪，请稍候再试。",
            ))
            return
        }
        if (!hostRepository.isProductReady()) {
            connectionLabel = connection.syncBusyLabel()
            return
        }
        if (sessions.isEmpty()) {
            if (sessionCreationPending) return
            sessionCreationPending = true
            val generation = hostRepository.currentConnectionState().generation
            bootstrapHomeSession(
                hostClient = hostRepository,
                isCurrent = { acceptsRequest(hostRepository, generation) },
                onFinished = { sessionCreationPending = false },
                addSession = { sessions.add(it) },
                refreshVisibleSessions = { refreshVisibleSessions() },
                persistSessions = { rows -> localStore?.replaceSessionsAsync(activeConnectionId, rows) },
                currentSessions = { sessions.toList() },
                setActiveSessionId = { activeSessionId = it },
                loadModels = { models.load(it) },
                retrySend = { sendDraft(attachment, projectContext, requestId, resume, originalId, previewRevision) },
                setConnectionLabel = { connectionLabel = it },
                addMessage = { messages.add(it) },
                messageCount = { messages.size },
            )
            return
        }
        val sessionId = activeSessionId
        val submittedDraft = draft
        val user = DshMessage(if (originalId.isBlank()) nextLocalMessageId("user") else "draft-$originalId", DshMessageRole.USER,
            prompt.ifEmpty { if (attachment?.optString("type") == "image") "图片" else "文件" })
        val assistantId = nextLocalMessageId("assistant")
        val wasEmpty = messages.isEmpty()
        if (!resume && messages.none { it.id == user.id }) messages.add(user)
        // DSH ChatView keeps the assistant node out of the flow until the
        // first token. The turn-status row ("Deep diving...") occupies that
        // gap so LazyLoop never has to realize an empty markdown bubble.
        sessionStore.put(sessionId, messages)
        if (wasEmpty) sessionStore.remount(sessionId)
        scroller.pinTail()
        if (resume) scroller.scrollToEnd() else scroller.scrollToMessage(user.id)
        draft = ""
        if (resume) turn.send(hostRepository, sessionId, "", assistantId, requestId = requestId,
            previewRevision = previewRevision)
        else turn.send(hostRepository, sessionId, prompt, assistantId, attachment, projectContext, requestId, previewRevision)
        if (nativeHdsShell) {
            bridgeModule.callNativeMethod("composerSent",
                JSONObject().put("sessionId", sessionId).put("text", submittedDraft), null)
        }
    }

    private fun stopStream() {
        if (!turn.stopButtonVisible) return
        dismissKeyboard()
        turn.stop()
    }

    private fun dismissKeyboard() {
        if (!inputFocused && keyboardHeight <= 0f) return
        inputFocused = false
        inputView?.blur()
        bridgeModule.closeKeyboard()
        keyboardHeight = 0f
    }

    private fun updateKeyboard(params: KeyboardParams) {
        keyboardAnimation = Animation.easeInOut(DSH_HOME_ANIMATION_DURATION_S)
        val imeHeight = effectiveKeyboardHeight(params.height)
        keyboardHeight = if (nativeHdsShell) 0f else imeHeight
        if (imeHeight <= 0f) basePageHeight = pagerData.pageViewHeight
        // Closing the keyboard after send must not undo the scroll to the
        // newly sent user message. Scroll to the end only when the composer
        // is opening while no response is being anchored.
        if (imeHeight > 0f && !turn.streaming) scroller.scrollToEnd()
    }

    private fun effectiveKeyboardHeight(rawHeight: Float): Float =
        effectiveKeyboardHeight(rawHeight, pagerData)

    private fun openModelPicker() {
        if (sessions.isEmpty()) return
        dismissKeyboard()
        if (nativeHdsShell) {
            bridgeModule.callNativeMethod("openModelPicker",
                JSONObject().put("sessionId", activeSessionId).put("label", models.selectedLabel), null)
        } else {
            models.open()
        }
    }

    private val nativeSessionProjectionKeys = setOf(
        "tokenUsage", "contextPressure", "sessionStats", "agentPreset", "permissions", "modelSelection",
        "sessionListMetadata", "title",
    )

    private fun publishNativeSession(id: String) {
        if (nativeHdsShell && !pageClosed) {
            bridgeModule.callNativeMethod("updatePureTalkSession", JSONObject().put("sessionId", id), null)
        }
    }

    private fun replaceMessagesIfChanged(next: List<DshMessage>, force: Boolean = false) {
        replaceMessagesIfChanged(messages, next, turn.streaming, force, activeSessionId, sessionStore)
    }

    private fun acceptsRequest(client: DshHostClient, generation: Long): Boolean =
        !pageClosed && hostClient === client && client.currentConnectionState().generation == generation

    private fun nextLocalMessageId(prefix: String): String = "$prefix-$localMessagePrefix-${++localMessageSequence}"

}
