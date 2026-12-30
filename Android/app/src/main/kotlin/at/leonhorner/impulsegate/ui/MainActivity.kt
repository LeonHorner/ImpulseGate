package at.leonhorner.impulsegate.ui

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.ChatBubbleOutline
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.HourglassTop
import androidx.compose.material.icons.filled.Shield
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import at.leonhorner.impulsegate.R
import at.leonhorner.impulsegate.ai.GatekeeperAvailability
import at.leonhorner.impulsegate.ai.GeminiNanoGatekeeperEngine
import at.leonhorner.impulsegate.blocking.InstalledAppInfo
import at.leonhorner.impulsegate.blocking.PermissionHelper
import at.leonhorner.impulsegate.core.ChatRole
import at.leonhorner.impulsegate.core.FocusMode
import at.leonhorner.impulsegate.core.FocusSessionEngine
import at.leonhorner.impulsegate.core.GatekeeperDecisionKind
import at.leonhorner.impulsegate.core.GatekeeperPersonality
import at.leonhorner.impulsegate.core.RuleUpdateOutcome
import at.leonhorner.impulsegate.core.StrictnessLevel
import at.leonhorner.impulsegate.data.FileStateStore
import java.io.File
import java.text.DateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private enum class MainTab {
    DASHBOARD,
    CHECK_IN,
    FOCUS,
    RULES,
}

class MainActivity : ComponentActivity() {
    private lateinit var controller: AppController
    private var openCheckInState = mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val store = FileStateStore(File(filesDir, "impulsegate-state.json"))
        controller = AppController(store = store, aiEngine = GeminiNanoGatekeeperEngine())
        openCheckInState.value = intent.getBooleanExtra(EXTRA_OPEN_CHECKIN, false)

        setContent {
            MaterialTheme {
                ImpulseGateRoot(
                    controller = controller,
                    openCheckIn = openCheckInState.value,
                    onConsumedOpenCheckIn = { openCheckInState.value = false },
                )
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra(EXTRA_OPEN_CHECKIN, false)) {
            openCheckInState.value = true
        }
    }

    override fun onResume() {
        super.onResume()
        controller.refreshState()
    }

    override fun onDestroy() {
        super.onDestroy()
        controller.close()
    }

    companion object {
        const val EXTRA_OPEN_CHECKIN = "extra_open_checkin"
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ImpulseGateRoot(
    controller: AppController,
    openCheckIn: Boolean,
    onConsumedOpenCheckIn: () -> Unit,
) {
    var selectedTab by remember { mutableStateOf(MainTab.DASHBOARD) }
    var refreshTick by remember { mutableIntStateOf(0) }

    LaunchedEffect(Unit) { controller.refreshAiAvailability() }
    LaunchedEffect(openCheckIn) {
        if (openCheckIn) {
            selectedTab = MainTab.CHECK_IN
            onConsumedOpenCheckIn()
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    val title =
                        when (selectedTab) {
                            MainTab.DASHBOARD -> stringResource(R.string.app_name)
                            MainTab.CHECK_IN -> controller.state.config.gatekeeper.name
                            MainTab.FOCUS -> stringResource(R.string.tab_focus)
                            MainTab.RULES -> stringResource(R.string.tab_rules)
                        }
                    Text(title)
                },
                actions = {
                    if (selectedTab == MainTab.CHECK_IN && controller.chatMessages.isNotEmpty()) {
                        TextButton(
                            onClick = {
                                controller.resetCheckInChat()
                                refreshTick++
                            }
                        ) {
                            Text(stringResource(R.string.reset_chat))
                        }
                    }
                },
            )
        },
        bottomBar = {
            NavigationBar {
                NavigationBarItem(
                    selected = selectedTab == MainTab.DASHBOARD,
                    onClick = { selectedTab = MainTab.DASHBOARD },
                    icon = { Icon(Icons.Default.Shield, contentDescription = null) },
                    label = { Text(stringResource(R.string.tab_dashboard)) },
                )
                NavigationBarItem(
                    selected = selectedTab == MainTab.CHECK_IN,
                    onClick = { selectedTab = MainTab.CHECK_IN },
                    icon = { Icon(Icons.Default.ChatBubbleOutline, contentDescription = null) },
                    label = { Text(stringResource(R.string.tab_checkin)) },
                )
                NavigationBarItem(
                    selected = selectedTab == MainTab.FOCUS,
                    onClick = { selectedTab = MainTab.FOCUS },
                    icon = { Icon(Icons.Default.Timer, contentDescription = null) },
                    label = { Text(stringResource(R.string.tab_focus)) },
                )
                NavigationBarItem(
                    selected = selectedTab == MainTab.RULES,
                    onClick = { selectedTab = MainTab.RULES },
                    icon = { Icon(Icons.Default.Tune, contentDescription = null) },
                    label = { Text(stringResource(R.string.tab_rules)) },
                )
            }
        },
    ) { padding ->
        // Read refreshTick to recompose after imperative controller state updates.
        val tick = refreshTick
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            when (selectedTab) {
                MainTab.DASHBOARD ->
                    DashboardScreen(
                        controller = controller,
                        tick = tick,
                        onNavigate = { selectedTab = it },
                        onStateChanged = { refreshTick++ },
                    )
                MainTab.CHECK_IN ->
                    CheckInScreen(
                        controller = controller,
                        tick = tick,
                        onStateChanged = { refreshTick++ },
                    )
                MainTab.FOCUS ->
                    FocusScreen(
                        controller = controller,
                        tick = tick,
                        onStateChanged = { refreshTick++ },
                    )
                MainTab.RULES ->
                    RulesScreen(
                        controller = controller,
                        tick = tick,
                        onStateChanged = { refreshTick++ },
                    )
            }
        }
    }
}

@Composable
private fun DashboardScreen(
    controller: AppController,
    tick: Int,
    onNavigate: (MainTab) -> Unit,
    onStateChanged: () -> Unit,
) {
    val context = LocalContext.current
    val state = controller.state
    val now = controller.currentTimeMillis()
    var showEmergencyDialog by remember { mutableStateOf(false) }
    var showCancelPendingDialog by remember { mutableStateOf(false) }

    val hasUsage = PermissionHelper.hasUsageAccess(context)
    val hasAccessibility = PermissionHelper.isAccessibilityEnabled(context)
    val hasAdmin = PermissionHelper.isDeviceAdminActive(context)

    LazyColumn(
        modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item(key = "spacer_top_$tick") { Spacer(modifier = Modifier.height(4.dp)) }

        if (
            !hasUsage || !hasAccessibility || (state.config.protection.denyAppRemoval && !hasAdmin)
        ) {
            item {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(
                        modifier = Modifier.padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text(
                            text = stringResource(R.string.permissions_title),
                            style = MaterialTheme.typography.titleMedium,
                        )
                        if (!hasUsage) {
                            Button(
                                onClick = {
                                    context.startActivity(PermissionHelper.usageAccessIntent())
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Text(stringResource(R.string.permissions_usage))
                            }
                        }
                        if (!hasAccessibility) {
                            Button(
                                onClick = {
                                    context.startActivity(PermissionHelper.accessibilityIntent())
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Text(stringResource(R.string.permissions_accessibility))
                            }
                        }
                        if (state.config.protection.denyAppRemoval && !hasAdmin) {
                            OutlinedButton(
                                onClick = {
                                    context.startActivity(
                                        PermissionHelper.deviceAdminIntent(context)
                                    )
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Text(stringResource(R.string.permissions_device_admin))
                            }
                        }
                    }
                }
            }
        }

        if (state.blockedPackages.isEmpty()) {
            item {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(
                        modifier = Modifier.padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text(
                            text = stringResource(R.string.no_apps_selected),
                            style = MaterialTheme.typography.titleMedium,
                        )
                        OutlinedButton(onClick = { onNavigate(MainTab.RULES) }) {
                            Text(stringResource(R.string.choose_apps_in_rules))
                        }
                    }
                }
            }
        }

        item {
            Card(modifier = Modifier.fillMaxWidth()) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        text =
                            "${state.config.gatekeeper.name} · Level ${state.config.gatekeeper.strictness.level}/5 · ${state.config.dailyLimitMinutes} min",
                        style = MaterialTheme.typography.titleMedium,
                    )
                    val pass = state.activePass?.takeIf { it.isActive(now) }
                    val hold = state.activeHold?.takeIf { it.isActive(now) }
                    when {
                        pass != null -> {
                            Text(
                                text =
                                    if (pass.isEmergency) {
                                        stringResource(R.string.status_emergency_pass)
                                    } else {
                                        stringResource(R.string.status_gatekeeper_pass)
                                    },
                                color = MaterialTheme.colorScheme.primary,
                            )
                            Text(
                                text =
                                    DateFormat.getTimeInstance(DateFormat.SHORT)
                                        .format(Date(pass.expiresAtEpochMillis)),
                                style = MaterialTheme.typography.bodySmall,
                            )
                            TextButton(
                                onClick = {
                                    controller.endActivePassEarly()
                                    onStateChanged()
                                }
                            ) {
                                Text(stringResource(R.string.lock_again_now))
                            }
                        }
                        hold != null -> {
                            Text(
                                text = "Hold (${hold.remainingMinutes(now)} min)",
                                color = MaterialTheme.colorScheme.error,
                            )
                        }
                        state.config.bedtime.contains(now) -> {
                            Text(stringResource(R.string.status_bedtime_active))
                        }
                        else -> {
                            Text(stringResource(R.string.status_protection_active))
                        }
                    }
                }
            }
        }

        val pending = state.pendingRuleChange
        if (pending != null) {
            item {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(
                        modifier = Modifier.padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text(
                            text =
                                DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT)
                                    .format(Date(pending.effectiveAtEpochMillis)),
                            style = MaterialTheme.typography.bodyMedium,
                        )
                        OutlinedButton(onClick = { showCancelPendingDialog = true }) {
                            Text(stringResource(R.string.cancel_pending_change))
                        }
                    }
                }
            }
        }

        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Button(
                    onClick = { onNavigate(MainTab.CHECK_IN) },
                    modifier = Modifier.weight(1f),
                ) {
                    Text(stringResource(R.string.tab_checkin))
                }
                OutlinedButton(
                    onClick = { showEmergencyDialog = true },
                    modifier = Modifier.weight(1f),
                ) {
                    Text(stringResource(R.string.emergency_pass))
                }
            }
        }

        items(state.history.take(10), key = { it.id }) { entry ->
            Card(modifier = Modifier.fillMaxWidth()) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(entry.userReason, style = MaterialTheme.typography.bodyMedium)
                        Text(
                            DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT)
                                .format(Date(entry.timestampEpochMillis)),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        val isPass = entry.decision.kind == GatekeeperDecisionKind.GRANT_PASS
                        Icon(
                            imageVector =
                                if (isPass) Icons.Default.CheckCircle
                                else Icons.Default.HourglassTop,
                            contentDescription = null,
                            tint =
                                if (isPass) {
                                    MaterialTheme.colorScheme.primary
                                } else {
                                    MaterialTheme.colorScheme.error
                                },
                        )
                        Text(
                            text =
                                if (isPass) {
                                    " Pass +${entry.decision.minutes}m"
                                } else {
                                    " Hold ${entry.decision.minutes}m"
                                },
                            style = MaterialTheme.typography.labelMedium,
                        )
                    }
                }
            }
        }

        item { Spacer(modifier = Modifier.height(12.dp)) }
    }

    if (showEmergencyDialog) {
        EmergencyPassDialog(
            onDismiss = { showEmergencyDialog = false },
            onConfirm = { minutes ->
                controller.activateEmergencyPass(minutes)
                showEmergencyDialog = false
                onStateChanged()
            },
        )
    }

    if (showCancelPendingDialog) {
        AlertDialog(
            onDismissRequest = { showCancelPendingDialog = false },
            title = { Text(stringResource(R.string.cancel_pending_title)) },
            text = { Text(stringResource(R.string.cancel_pending_message)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        controller.cancelPendingRuleChange()
                        showCancelPendingDialog = false
                        onStateChanged()
                    }
                ) {
                    Text(stringResource(R.string.cancel_pending_change))
                }
            },
            dismissButton = {
                TextButton(onClick = { showCancelPendingDialog = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }
}

@Composable
private fun CheckInScreen(
    controller: AppController,
    tick: Int,
    onStateChanged: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var draft by remember { mutableStateOf("") }
    var isSending by remember { mutableStateOf(false) }
    val availability = controller.aiAvailability

    Column(modifier = Modifier.fillMaxSize()) {
        when (availability) {
            GatekeeperAvailability.AVAILABLE -> Unit
            GatekeeperAvailability.DOWNLOADABLE -> {
                Card(modifier = Modifier.fillMaxWidth().padding(12.dp)) {
                    Column(
                        modifier = Modifier.padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text(stringResource(R.string.ai_downloadable))
                        Button(
                            onClick = {
                                scope.launch {
                                    controller.downloadAiModel()
                                    onStateChanged()
                                }
                            }
                        ) {
                            Text(stringResource(R.string.ai_download_button))
                        }
                    }
                }
            }
            GatekeeperAvailability.DOWNLOADING -> {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    CircularProgressIndicator()
                    Text(stringResource(R.string.ai_downloading))
                }
            }
            GatekeeperAvailability.UNAVAILABLE -> {
                Card(modifier = Modifier.fillMaxWidth().padding(12.dp)) {
                    Text(
                        text = stringResource(R.string.ai_unavailable),
                        modifier = Modifier.padding(12.dp),
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        }

        LazyColumn(
            modifier = Modifier.weight(1f).fillMaxWidth().padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (controller.chatMessages.isEmpty()) {
                item(key = "intro_$tick") {
                    Card(modifier = Modifier.fillMaxWidth().padding(top = 8.dp)) {
                        Text(
                            text = stringResource(R.string.checkin_intro_title),
                            modifier = Modifier.padding(16.dp),
                            style = MaterialTheme.typography.titleMedium,
                        )
                    }
                }
            }
            items(controller.chatMessages, key = { it.id }) { message ->
                val isUser = message.role == ChatRole.USER
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = if (isUser) Arrangement.End else Arrangement.Start,
                ) {
                    Card {
                        Text(
                            text = message.text,
                            modifier = Modifier.padding(12.dp),
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                }
            }
            if (isSending) {
                item { CircularProgressIndicator(modifier = Modifier.padding(8.dp)) }
            }
        }

        controller.lastErrorMessage?.let { error ->
            Text(
                text = error,
                color = MaterialTheme.colorScheme.error,
                style = MaterialTheme.typography.bodySmall,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
            )
        }

        HorizontalDivider()
        Row(
            modifier = Modifier.fillMaxWidth().padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            OutlinedTextField(
                value = draft,
                onValueChange = { draft = it },
                placeholder = { Text(stringResource(R.string.state_your_reason)) },
                modifier = Modifier.weight(1f),
                maxLines = 4,
            )
            IconButton(
                enabled =
                    draft.isNotBlank() &&
                        !isSending &&
                        availability == GatekeeperAvailability.AVAILABLE,
                onClick = {
                    val toSend = draft
                    draft = ""
                    isSending = true
                    scope.launch {
                        val ok =
                            controller.submitCheckInMessage(
                                text = toSend,
                                languageCode = Locale.getDefault().language,
                            )
                        if (!ok && draft.isEmpty()) {
                            draft = toSend
                        }
                        isSending = false
                        onStateChanged()
                    }
                },
            ) {
                Icon(
                    imageVector = Icons.AutoMirrored.Filled.Send,
                    contentDescription = stringResource(R.string.send_message),
                )
            }
        }
    }
}

@Composable
private fun FocusScreen(
    controller: AppController,
    tick: Int,
    onStateChanged: () -> Unit,
) {
    val context = LocalContext.current
    var selectedMode by remember { mutableStateOf(FocusMode.POMODORO_25) }
    var customMinutes by remember { mutableIntStateOf(30) }
    var nowMillis by remember { mutableStateOf(controller.currentTimeMillis()) }
    var showFocusPicker by remember { mutableStateOf(false) }

    LaunchedEffect(controller.state.focusSession, tick) {
        while (FocusSessionEngine.isActive(controller.state.focusSession, nowMillis)) {
            delay(1000L)
            nowMillis = controller.currentTimeMillis()
        }
    }

    val activeSession =
        controller.state.focusSession?.takeIf { FocusSessionEngine.isActive(it, nowMillis) }

    Column(
        modifier = Modifier.fillMaxSize().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        if (activeSession != null) {
            val remainingSec =
                (FocusSessionEngine.remainingMillis(activeSession, nowMillis) / 1000L)
            val mins = remainingSec / 60L
            val secs = remainingSec % 60L
            Card(modifier = Modifier.fillMaxWidth()) {
                Column(
                    modifier = Modifier.fillMaxWidth().padding(24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text(
                        text = String.format(Locale.US, "%02d:%02d", mins, secs),
                        style =
                            MaterialTheme.typography.displayMedium.copy(
                                fontFamily = FontFamily.Monospace
                            ),
                        maxLines = 1,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        OutlinedButton(
                            onClick = {
                                controller.toggleFocusPause()
                                onStateChanged()
                            }
                        ) {
                            Text(
                                if (activeSession.isPaused) {
                                    stringResource(R.string.resume)
                                } else {
                                    stringResource(R.string.pause)
                                }
                            )
                        }
                        Button(
                            onClick = {
                                controller.stopFocusSession()
                                onStateChanged()
                            }
                        ) {
                            Text(stringResource(R.string.end_session))
                        }
                    }
                }
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FocusMode.entries.forEach { mode ->
                    FilterChip(
                        selected = selectedMode == mode,
                        onClick = { selectedMode = mode },
                        label = { Text("${mode.defaultDurationMinutes}m") },
                    )
                }
            }
            if (selectedMode == FocusMode.CUSTOM) {
                Text("Duration: $customMinutes min")
                Slider(
                    value = customMinutes.toFloat(),
                    onValueChange = { customMinutes = (it.toInt() / 5) * 5 },
                    valueRange = 5f..180f,
                )
            }
            Button(
                onClick = {
                    controller.startFocusSession(
                        mode = selectedMode,
                        customMinutes =
                            if (selectedMode == FocusMode.CUSTOM) customMinutes else null,
                    )
                    nowMillis = controller.currentTimeMillis()
                    onStateChanged()
                },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(stringResource(R.string.start_focus_session))
            }
        }

        OutlinedButton(
            onClick = { showFocusPicker = true },
            modifier = Modifier.fillMaxWidth(),
        ) {
            val count = controller.state.focusPackages.size
            Text(
                if (count == 0) {
                    stringResource(R.string.choose_apps_in_rules)
                } else {
                    "$count Focus Apps"
                }
            )
        }
    }

    if (showFocusPicker) {
        val apps = remember { PermissionHelper.loadLaunchableApps(context) }
        AppPickerDialog(
            apps = apps,
            selected = controller.state.focusPackages,
            onDismiss = { showFocusPicker = false },
            onSave = { selected ->
                controller.updateFocusPackages(selected)
                showFocusPicker = false
                onStateChanged()
            },
        )
    }
}

@Composable
private fun RulesScreen(
    controller: AppController,
    tick: Int,
    onStateChanged: () -> Unit,
) {
    val context = LocalContext.current
    var draft by remember(controller.state.config, tick) { mutableStateOf(controller.state.config) }
    var newAlternative by remember { mutableStateOf("") }
    var statusBanner by remember { mutableStateOf<String?>(null) }
    var showAppPicker by remember { mutableStateOf(false) }

    LazyColumn(
        modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            OutlinedButton(
                onClick = { showAppPicker = true },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text("Blocked Apps (${controller.state.blockedPackages.size})")
            }
        }

        item {
            Text("Daily limit: ${draft.dailyLimitMinutes} min")
            Slider(
                value = draft.dailyLimitMinutes.toFloat(),
                onValueChange = {
                    val minutes = ((it.toInt() / 5) * 5).coerceIn(5, 240)
                    draft = draft.copy(dailyLimitMinutes = minutes)
                },
                valueRange = 5f..240f,
            )
        }

        item {
            OutlinedTextField(
                value = draft.gatekeeper.name,
                onValueChange = {
                    draft = draft.copy(gatekeeper = draft.gatekeeper.copy(name = it))
                },
                label = { Text("Gatekeeper") },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
            )
        }

        item {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                GatekeeperPersonality.entries.forEach { personality ->
                    FilterChip(
                        selected = draft.gatekeeper.personality == personality,
                        onClick = {
                            draft =
                                draft.copy(
                                    gatekeeper = draft.gatekeeper.copy(personality = personality)
                                )
                        },
                        label = {
                            Text(personality.name.lowercase().replaceFirstChar { it.uppercase() })
                        },
                    )
                }
            }
        }

        item {
            Text("Strictness: ${draft.gatekeeper.strictness.level} / 5")
            Slider(
                value = draft.gatekeeper.strictness.level.toFloat(),
                onValueChange = {
                    draft =
                        draft.copy(
                            gatekeeper =
                                draft.gatekeeper.copy(
                                    strictness = StrictnessLevel.fromLevel(it.toInt())
                                )
                        )
                },
                valueRange = 1f..5f,
                steps = 3,
            )
        }

        item {
            Text(
                text = stringResource(R.string.goal_and_alternatives),
                style = MaterialTheme.typography.titleMedium,
            )
            OutlinedTextField(
                value = draft.gatekeeper.personalGoal,
                onValueChange = {
                    draft = draft.copy(gatekeeper = draft.gatekeeper.copy(personalGoal = it))
                },
                modifier = Modifier.fillMaxWidth(),
                maxLines = 3,
            )
        }

        itemsIndexed(draft.gatekeeper.suggestedAlternatives) { index, item ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(item, modifier = Modifier.weight(1f))
                IconButton(
                    onClick = {
                        val updated = draft.gatekeeper.suggestedAlternatives.toMutableList()
                        updated.removeAt(index)
                        draft =
                            draft.copy(
                                gatekeeper = draft.gatekeeper.copy(suggestedAlternatives = updated)
                            )
                    }
                ) {
                    Icon(
                        imageVector = Icons.Default.Delete,
                        contentDescription = stringResource(R.string.remove_item, item),
                    )
                }
            }
        }

        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                OutlinedTextField(
                    value = newAlternative,
                    onValueChange = { newAlternative = it },
                    modifier = Modifier.weight(1f),
                    singleLine = true,
                )
                Button(
                    enabled = newAlternative.isNotBlank(),
                    onClick = {
                        val trimmed = newAlternative.trim()
                        val updated = draft.gatekeeper.suggestedAlternatives + trimmed
                        draft =
                            draft.copy(
                                gatekeeper = draft.gatekeeper.copy(suggestedAlternatives = updated)
                            )
                        newAlternative = ""
                    },
                ) {
                    Text(stringResource(R.string.add))
                }
            }
        }

        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("Bedtime (${draft.bedtime.start.hour}:30 – ${draft.bedtime.end.hour}:00)")
                Switch(
                    checked = draft.bedtime.isEnabled,
                    onCheckedChange = {
                        draft = draft.copy(bedtime = draft.bedtime.copy(isEnabled = it))
                    },
                )
            }
        }

        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("Prevent app removal")
                Switch(
                    checked = draft.protection.denyAppRemoval,
                    onCheckedChange = {
                        draft = draft.copy(protection = draft.protection.copy(denyAppRemoval = it))
                    },
                )
            }
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("Require automatic time")
                Switch(
                    checked = draft.protection.requireAutomaticDateAndTime,
                    onCheckedChange = {
                        draft =
                            draft.copy(
                                protection = draft.protection.copy(requireAutomaticDateAndTime = it)
                            )
                    },
                )
            }
        }

        statusBanner?.let { banner ->
            item { Text(banner, style = MaterialTheme.typography.bodySmall) }
        }

        item {
            Button(
                enabled = draft != controller.state.config,
                onClick = {
                    val outcome = controller.proposeRuleConfig(draft)
                    statusBanner =
                        when (outcome) {
                            is RuleUpdateOutcome.Unchanged -> null
                            is RuleUpdateOutcome.AppliedImmediately -> "Rules updated immediately."
                            is RuleUpdateOutcome.ScheduledCoolingOff -> {
                                draft = controller.state.config
                                "Loosening scheduled (24h cooling-off)."
                            }
                        }
                    onStateChanged()
                },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(stringResource(R.string.save_rule_changes))
            }
            Spacer(modifier = Modifier.height(16.dp))
        }
    }

    if (showAppPicker) {
        val apps = remember { PermissionHelper.loadLaunchableApps(context) }
        AppPickerDialog(
            apps = apps,
            selected = controller.state.blockedPackages,
            onDismiss = { showAppPicker = false },
            onSave = { selected ->
                controller.updateBlockedPackages(selected)
                showAppPicker = false
                onStateChanged()
            },
        )
    }
}

@Composable
private fun EmergencyPassDialog(onDismiss: () -> Unit, onConfirm: (Int) -> Unit) {
    val presets = listOf(30 to "30 min", 60 to "1 h", 180 to "3 h", 720 to "12 h", 1440 to "24 h")
    var selected by remember { mutableIntStateOf(60) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.emergency_pass)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                presets.forEach { (minutes, label) ->
                    FilterChip(
                        selected = selected == minutes,
                        onClick = { selected = minutes },
                        label = { Text(label) },
                    )
                }
            }
        },
        confirmButton = {
            Button(onClick = { onConfirm(selected) }) {
                Text(stringResource(R.string.emergency_pass))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
        },
    )
}

@Composable
private fun AppPickerDialog(
    apps: List<InstalledAppInfo>,
    selected: Set<String>,
    onDismiss: () -> Unit,
    onSave: (Set<String>) -> Unit,
) {
    var current by remember { mutableStateOf(selected) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Select Apps") },
        text = {
            LazyColumn(modifier = Modifier.height(320.dp)) {
                items(apps, key = { it.packageName }) { app ->
                    val checked = app.packageName in current
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Checkbox(
                            checked = checked,
                            onCheckedChange = { isChecked ->
                                current =
                                    if (isChecked) current + app.packageName
                                    else current - app.packageName
                            },
                        )
                        Text(app.label)
                    }
                }
            }
        },
        confirmButton = { Button(onClick = { onSave(current) }) { Text("Save") } },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
        },
    )
}
