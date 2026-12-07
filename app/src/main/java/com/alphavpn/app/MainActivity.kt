package com.alphavpn.app

import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private data class AlphaPalette(
    val id: String, val title: String, val subtitle: String,
    val bg: Color, val panel: Color, val panel2: Color, val edge: Color,
    val accent: Color, val secondary: Color, val mint: Color,
    val ink: Color, val muted: Color, val danger: Color
)

private val palettes = listOf(
    AlphaPalette("midnight", "Midnight", "Фирменная бирюза", Color(0xFF070C14), Color(0xFF101A29), Color(0xFF152438), Color(0xFF263B52), Color(0xFF63E8E4), Color(0xFF6D9EFF), Color(0xFF57E2B3), Color(0xFFF2F7FF), Color(0xFF91A4BA), Color(0xFFFF7188)),
    AlphaPalette("emerald", "Emerald", "Изумрудный неон", Color(0xFF06110F), Color(0xFF0D211C), Color(0xFF143329), Color(0xFF245344), Color(0xFF62E6A7), Color(0xFF55CFC2), Color(0xFF8BF0B5), Color(0xFFF0FFF7), Color(0xFF91B9A7), Color(0xFFFF8294)),
    AlphaPalette("violet", "Violet", "Космический фиолетовый", Color(0xFF0D0918), Color(0xFF19132B), Color(0xFF251B3D), Color(0xFF443365), Color(0xFFB99AFF), Color(0xFF7C9DFF), Color(0xFF77E4D0), Color(0xFFF8F3FF), Color(0xFFB0A3C9), Color(0xFFFF829F)),
    AlphaPalette("crimson", "Crimson", "Глубокий рубиновый", Color(0xFF15090D), Color(0xFF251219), Color(0xFF351A24), Color(0xFF61303F), Color(0xFFFF829E), Color(0xFFFFB36B), Color(0xFF8BE0B5), Color(0xFFFFF3F5), Color(0xFFC5A0AA), Color(0xFFFF7188)),
    AlphaPalette("light", "Arctic", "Светлая арктика", Color(0xFFF1F6FC), Color(0xFFFFFFFF), Color(0xFFE5EDF7), Color(0xFFC9D6E6), Color(0xFF087F91), Color(0xFF4169C8), Color(0xFF168A66), Color(0xFF122238), Color(0xFF60748C), Color(0xFFC53D5B))
)
private var activePalette by mutableStateOf(palettes.first())
private val Night get() = activePalette.bg
private val Panel get() = activePalette.panel
private val Panel2 get() = activePalette.panel2
private val Edge get() = activePalette.edge
private val Cyan get() = activePalette.accent
private val Blue get() = activePalette.secondary
private val Mint get() = activePalette.mint
private val Ink get() = activePalette.ink
private val Muted get() = activePalette.muted
private val Danger get() = activePalette.danger
private val AlphaColors get() = if (activePalette.id == "light") lightColorScheme(
    primary = Cyan, secondary = Blue, background = Night, surface = Panel,
    onPrimary = Color.White, onBackground = Ink, onSurface = Ink, error = Danger
) else darkColorScheme(
    primary = Cyan, secondary = Blue, background = Night, surface = Panel,
    onPrimary = Color(0xFF04131B), onBackground = Ink, onSurface = Ink, error = Danger
)

class MainActivity : ComponentActivity() {
    private val prefs by lazy { getSharedPreferences("alphavpn", Context.MODE_PRIVATE) }
    private var token by mutableStateOf<String?>(null)
    private var guestMode by mutableStateOf(false)
    private var servers by mutableStateOf<List<Server>>(emptyList())
    private var selectedServer by mutableIntStateOf(0)
    private var connected by mutableStateOf(false)
    private var busy by mutableStateOf(false)
    private var loadingAccess by mutableStateOf(false)
    private var error by mutableStateOf<String?>(null)
    private var accessDescription by mutableStateOf("Проверяем доступ аккаунта…")
    private var usageRatio by mutableFloatStateOf(0f)
    private var usageLabel by mutableStateOf("—")
    private var networkLatency by mutableStateOf<Long?>(null)
    private var checkingNetwork by mutableStateOf(false)
    private var pendingConfig: String? = null
    private lateinit var vpnPermission: androidx.activity.result.ActivityResultLauncher<Intent>

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        token = prefs.getString("token", null)
        guestMode = BuildConfig.GUEST_TRIAL_ENABLED && token == null
        if (guestMode) prefs.edit().putBoolean("guest_mode", true).apply()
        activePalette = palettes.firstOrNull { it.id == prefs.getString("theme", "midnight") } ?: palettes.first()
        selectedServer = prefs.getInt("server", 0)
        connected = AlphaVpnService.running
        window.statusBarColor = Night.toArgb()
        window.navigationBarColor = Night.toArgb()
        if (Build.VERSION.SDK_INT >= 29) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
        vpnPermission = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) {
            if (it.resultCode == RESULT_OK) startVpn()
            else error = "Разрешение на VPN не предоставлено"
        }
        setContent {
            MaterialTheme(colorScheme = AlphaColors) {
                Surface(Modifier.fillMaxSize(), color = Night) {
                    AlphaApp(
                        loggedIn = token != null || guestMode,
                        isGuest = guestMode && token == null,
                        servers = servers,
                        selectedServer = selectedServer,
                        connected = connected,
                        busy = busy,
                        loadingAccess = loadingAccess,
                        error = error,
                        accessDescription = accessDescription,
                        usageRatio = usageRatio,
                        usageLabel = usageLabel,
                        networkLatency = networkLatency,
                        checkingNetwork = checkingNetwork,
                        onCheckNetwork = ::checkNetwork,
                        onLogin = ::login,
                        onGuest = ::startGuestTrial,
                        onRefresh = ::loadAccess,
                        onSelectServer = {
                            selectedServer = it
                            prefs.edit().putInt("server", it).apply()
                        },
                        onToggle = ::toggleVpn,
                        onLogout = ::logout
                    )
                }
            }
        }
        if (token != null || guestMode) loadAccess()
    }

    override fun onResume() {
        super.onResume()
        AlphaVpnService.listener = { state, message ->
            connected = state
            if (message != null) error = message
            if (state) error = null
            busy = false
        }
        connected = AlphaVpnService.running
        if (token != null || guestMode) loadAccess()
    }

    override fun onPause() {
        AlphaVpnService.listener = null
        super.onPause()
    }

    private fun login(email: String, password: String) {
        if (busy) return
        busy = true
        error = null
        lifecycleScope.launch {
            try {
                val result = withContext(Dispatchers.IO) { Api.login(email.trim(), password) }
                prefs.edit().putString("token", result).putBoolean("guest_mode", false).apply()
                token = result
                guestMode = false
                loadAccess()
            } catch (e: Exception) {
                error = e.message ?: "Не удалось войти"
            } finally {
                busy = false
            }
        }
    }

    private fun loadAccess() {
        val auth = token
        val isGuest = guestMode && auth == null
        if (auth == null && !isGuest) return
        if (loadingAccess) return
        loadingAccess = true
        error = null
        accessDescription = if (isGuest) "Загружаем бесплатный гостевой доступ…" else "Загружаем доступ аккаунта…"
        lifecycleScope.launch {
            try {
                val info = withContext(Dispatchers.IO) {
                    val headers = deviceHeaders()
                    if (isGuest) {
                        val cachedUrl = GuestIdentity.getSubscriptionUrl(this@MainActivity)
                        if (cachedUrl == null) {
                            val identity = GuestIdentity.getOrCreate(this@MainActivity)
                            val trial = Api.guestTrial(identity.installId, identity.accessKey)
                            GuestIdentity.saveSubscriptionUrl(this@MainActivity, trial.subscriptionUrl)
                            Api.fetchSubscription(trial.subscriptionUrl, headers)
                        } else {
                            try {
                                Api.fetchSubscription(cachedUrl, headers)
                            } catch (e: ApiException) {
                                val subscriptionRejected = listOf(403, 404, 410).any {
                                    e.message?.startsWith("Сервер подписки вернул $it") == true
                                }
                                if (!subscriptionRejected) throw e
                                val identity = GuestIdentity.getOrCreate(this@MainActivity)
                                val trial = Api.guestTrial(identity.installId, identity.accessKey)
                                GuestIdentity.saveSubscriptionUrl(this@MainActivity, trial.subscriptionUrl)
                                Api.fetchSubscription(trial.subscriptionUrl, headers)
                            }
                        }
                    } else {
                        Api.fetchSubscription(Api.subscriptionUrl(auth!!), headers)
                    }
                }
                servers = info.servers
                if (selectedServer !in servers.indices) selectedServer = 0
                prefs.edit().putInt("server", selectedServer).apply()
                val gb = 1024.0 * 1024 * 1024
                val used = String.format(Locale.US, "%.1f", info.usedBytes / gb)
                val total = if (info.totalBytes > 0) String.format(Locale.US, "%.0f ГБ", info.totalBytes / gb) else "Безлимит"
                val expiry = if (info.expireEpoch > 0) SimpleDateFormat("dd.MM.yyyy", Locale.getDefault()).format(Date(info.expireEpoch * 1000)) else "—"
                val remaining = remainingAccessLabel(info.expireEpoch)
                accessDescription = if (isGuest) {
                    "Бесплатный доступ • 1 устройство • $remaining"
                } else {
                    "$used ГБ из $total использовано  •  до $expiry"
                }
                usageRatio = if (info.totalBytes > 0) (info.usedBytes.toDouble() / info.totalBytes).toFloat().coerceIn(0f, 1f) else 0f
                usageLabel = if (info.totalBytes > 0) "${(usageRatio * 100).toInt()}%" else "∞"
            } catch (e: Exception) {
                if (e.message == "SESSION") logout()
                else {
                    if (isGuest && e.message?.contains("Бесплатный период завершён") == true) {
                        // Keep dashboard available after trial expiry for optional account login.
                        servers = emptyList()
                    }
                    accessDescription = "Доступ не загружен"
                    error = e.message ?: "Проверьте интернет и повторите попытку"
                }
            } finally {
                loadingAccess = false
            }
        }
    }

    private fun checkNetwork() {
        if (checkingNetwork) return
        checkingNetwork = true
        lifecycleScope.launch {
            try {
                networkLatency = withContext(Dispatchers.IO) { Api.checkReachability() }
            } catch (e: Exception) {
                networkLatency = null
                error = e.message ?: "Не удалось проверить связь с сервером"
            } finally {
                checkingNetwork = false
            }
        }
    }

    private fun startGuestTrial() {
        if (!BuildConfig.GUEST_TRIAL_ENABLED || busy || loadingAccess) return
        busy = true
        error = null
        lifecycleScope.launch {
            try {
                withContext(Dispatchers.IO) {
                    val identity = GuestIdentity.getOrCreate(this@MainActivity)
                    val trial = Api.guestTrial(identity.installId, identity.accessKey)
                    GuestIdentity.saveSubscriptionUrl(this@MainActivity, trial.subscriptionUrl)
                }
                prefs.edit().putBoolean("guest_mode", true).remove("token").apply()
                token = null
                guestMode = true
                loadAccess()
            } catch (e: Exception) {
                error = e.message ?: "Не удалось активировать бесплатный доступ"
            } finally {
                busy = false
            }
        }
    }

    private fun toggleVpn() {
        if (connected) {
            startService(Intent(this, AlphaVpnService::class.java).setAction(AlphaVpnService.ACTION_STOP))
            connected = false
            return
        }
        val server = servers.getOrNull(selectedServer) ?: run {
            error = "Сначала получите доступ: войдите в аккаунт или активируйте бесплатный режим"
            return
        }
        pendingConfig = try { XrayConfig.build(server.link) }
        catch (e: Exception) { error = e.message ?: "Ошибка конфигурации"; return }
        error = null
        val prepare = VpnService.prepare(this)
        if (prepare != null) vpnPermission.launch(prepare) else startVpn()
    }

    private fun startVpn() {
        val config = pendingConfig ?: return
        busy = true
        startService(Intent(this, AlphaVpnService::class.java)
            .setAction(AlphaVpnService.ACTION_START)
            .putExtra(AlphaVpnService.EXTRA_CONFIG, config))
    }

    private fun logout() {
        startService(Intent(this, AlphaVpnService::class.java).setAction(AlphaVpnService.ACTION_STOP))
        prefs.edit().remove("token").putBoolean("guest_mode", BuildConfig.GUEST_TRIAL_ENABLED).apply()
        token = null
        guestMode = BuildConfig.GUEST_TRIAL_ENABLED
        servers = emptyList()
        selectedServer = 0
        connected = false
        accessDescription = if (guestMode) "Проверяем гостевой доступ…" else "Доступ не загружен"
        usageRatio = 0f
        usageLabel = "—"
        error = null
        if (guestMode) loadAccess()
    }

    private fun remainingAccessLabel(expireEpoch: Long): String {
    if (expireEpoch <= 0L) return "срок не указан"
    val seconds = expireEpoch - System.currentTimeMillis() / 1000L
    if (seconds <= 0L) return "бесплатный период завершён"
    val days = seconds / 86400L
    val hours = (seconds % 86400L) / 3600L
    return when {
        days > 0 -> "осталось $days дн. $hours ч."
        hours > 0 -> "осталось $hours ч."
        else -> "осталось менее часа"
    }
}

private fun deviceHeaders(): Map<String, String> {
        val id = Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"
        val hwid = MessageDigest.getInstance("SHA-256")
            .digest("alphavpn:$id".toByteArray())
            .joinToString("") { "%02x".format(it) }.take(32)
        return mapOf(
            "x-hwid" to hwid, "x-device-os" to "Android",
            "x-ver-os" to Build.VERSION.RELEASE,
            "x-device-model" to Build.MODEL.filter { it.code in 32..126 }.ifEmpty { "Android" }
        )
    }
}

@Composable
private fun AlphaApp(
    loggedIn: Boolean,
    isGuest: Boolean,
    servers: List<Server>,
    selectedServer: Int,
    connected: Boolean,
    busy: Boolean,
    loadingAccess: Boolean,
    error: String?,
    accessDescription: String,
    usageRatio: Float,
    usageLabel: String,
    networkLatency: Long?,
    checkingNetwork: Boolean,
    onCheckNetwork: () -> Unit,
    onLogin: (String, String) -> Unit,
    onGuest: () -> Unit,
    onRefresh: () -> Unit,
    onSelectServer: (Int) -> Unit,
    onToggle: () -> Unit,
    onLogout: () -> Unit
) {
    CompactDashboard(
        servers, selectedServer, connected, busy, loadingAccess, error,
        accessDescription, usageRatio, usageLabel, networkLatency, checkingNetwork, onCheckNetwork,
        onRefresh, onSelectServer, onToggle, onLogout, isGuest, onLogin
    )
}

@Composable
private fun LoginScreen(busy: Boolean, error: String?, onLogin: (String, String) -> Unit, onGuest: () -> Unit) {
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color(0xFF0B1C2C), Night)))) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 24.dp, end = 24.dp, top = 58.dp, bottom = 36.dp),
            horizontalAlignment = Alignment.Start
        ) {
            item {
                BrandHeader()
                Spacer(Modifier.height(54.dp))
                Text("ИНТЕРНЕТ\nБЕЗ ГРАНИЦ.", color = Ink, fontSize = 34.sp, lineHeight = 39.sp, fontWeight = FontWeight.ExtraBold)
                Spacer(Modifier.height(12.dp))
                Text("Ваше приватное пространство в сети.", color = Muted, fontSize = 15.sp)
                Spacer(Modifier.height(34.dp))
                Column(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(28.dp))
                        .background(Brush.linearGradient(listOf(Color(0xFF172B40), Panel)))
                        .border(1.dp, Edge, RoundedCornerShape(28.dp)).padding(22.dp)
                ) {
                    Text("С возвращением", color = Ink, fontSize = 23.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.height(6.dp))
                    Text("Войдите в аккаунт AlphaVPN", color = Muted, fontSize = 13.sp)
                    Spacer(Modifier.height(22.dp))
                    OutlinedTextField(
                        value = email, onValueChange = { email = it }, modifier = Modifier.fillMaxWidth(),
                        singleLine = true, label = { Text("Email") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
                        shape = RoundedCornerShape(16.dp), colors = fieldColors()
                    )
                    Spacer(Modifier.height(12.dp))
                    OutlinedTextField(
                        value = password, onValueChange = { password = it }, modifier = Modifier.fillMaxWidth(),
                        singleLine = true, label = { Text("Пароль") }, visualTransformation = PasswordVisualTransformation(),
                        shape = RoundedCornerShape(16.dp), colors = fieldColors()
                    )
                    if (!error.isNullOrBlank()) {
                        Spacer(Modifier.height(12.dp))
                        Text(error, color = Danger, fontSize = 12.sp)
                    }
                    Spacer(Modifier.height(20.dp))
                    GradientButton("ВОЙТИ В ALPHAVPN", busy, Modifier.fillMaxWidth()) {
                        onLogin(email, password)
                    }
                }
                Spacer(Modifier.height(16.dp))
                OutlinedButton(
                    onClick = onGuest, enabled = !busy && BuildConfig.GUEST_TRIAL_ENABLED,
                    modifier = Modifier.fillMaxWidth().height(54.dp),
                    border = BorderStroke(1.dp, Cyan.copy(alpha = .8f)),
                    shape = RoundedCornerShape(17.dp)
                ) {
                    if (busy) {
                        CircularProgressIndicator(Modifier.size(17.dp), color = Cyan, strokeWidth = 2.dp)
                        Spacer(Modifier.width(9.dp))
                    }
                    Text(if (BuildConfig.GUEST_TRIAL_ENABLED) "ПОПРОБОВАТЬ БЕСПЛАТНО • 3 ДНЯ" else "БЕСПЛАТНЫЙ ДОСТУП • СКОРО", color = if (BuildConfig.GUEST_TRIAL_ENABLED) Cyan else Muted, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                }
                Spacer(Modifier.height(24.dp))
                Text("ЗАЩИТА  •  СВОБОДА  •  КОНФИДЕНЦИАЛЬНОСТЬ", color = Muted, fontSize = 9.sp, letterSpacing = 1.5.sp)
            }
        }
    }
}

@Composable
private fun Dashboard(
    servers: List<Server>, selectedServer: Int, connected: Boolean, busy: Boolean,
    loadingAccess: Boolean, error: String?, accessDescription: String,
    usageRatio: Float, usageLabel: String, networkLatency: Long?, checkingNetwork: Boolean,
    onCheckNetwork: () -> Unit, onRefresh: () -> Unit,
    onSelectServer: (Int) -> Unit, onToggle: () -> Unit, onLogout: () -> Unit,
    isGuest: Boolean, onLogin: (String, String) -> Unit
) {
    var loginExpanded by remember { mutableStateOf(false) }
    var loginEmail by remember { mutableStateOf("") }
    var loginPassword by remember { mutableStateOf("") }
    var tab by remember { mutableIntStateOf(0) }
    val context = LocalContext.current
    val uiPrefs = remember { context.getSharedPreferences("alphavpn_ui", Context.MODE_PRIVATE) }
    var serverQuery by remember { mutableStateOf("") }
    var favoritesOnly by remember { mutableStateOf(false) }
    var favoriteNames by remember { mutableStateOf(uiPrefs.getStringSet("favorites", emptySet())?.toSet() ?: emptySet()) }
    var recentNames by remember { mutableStateOf(uiPrefs.getString("recent", "")?.split("|")?.filter { it.isNotBlank() } ?: emptyList()) }
    LaunchedEffect(activePalette.id) {
        uiPrefs.edit().putString("theme", activePalette.id).apply()
    }
    val fill by animateFloatAsState(usageRatio, label = "traffic")
    var sessionSeconds by remember { mutableLongStateOf(0L) }
    LaunchedEffect(connected) {
        if (!connected) {
            sessionSeconds = 0L
        } else {
            val startedAt = System.currentTimeMillis()
            while (true) {
                sessionSeconds = ((System.currentTimeMillis() - startedAt) / 1000L).coerceAtLeast(0L)
                kotlinx.coroutines.delay(1000L)
            }
        }
    }
    val sessionClock = String.format(
        Locale.US, "%02d:%02d:%02d",
        sessionSeconds / 3600L, (sessionSeconds % 3600L) / 60L, sessionSeconds % 60L
    )
    val tabs = listOf("Главная", "Серверы", "Доступ", "Профиль")
    Scaffold(
        containerColor = Night,
        bottomBar = {
            NavigationBar(
                containerColor = Color(0xFF0A1420),
                contentColor = Cyan,
                tonalElevation = 0.dp
            ) {
                NavigationBarItem(
                    selected = tab == 0, onClick = { tab = 0 },
                    icon = { Icon(Icons.Rounded.Home, null) }, label = { Text("Главная") },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = Cyan, selectedTextColor = Cyan,
                        indicatorColor = Color(0xFF183548), unselectedIconColor = Muted,
                        unselectedTextColor = Muted
                    )
                )
                NavigationBarItem(
                    selected = tab == 1, onClick = { tab = 1 },
                    icon = { Icon(Icons.Rounded.Public, null) }, label = { Text("Серверы") },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = Cyan, selectedTextColor = Cyan,
                        indicatorColor = Color(0xFF183548), unselectedIconColor = Muted,
                        unselectedTextColor = Muted
                    )
                )
                NavigationBarItem(
                    selected = tab == 2, onClick = { tab = 2 },
                    icon = { Icon(Icons.Rounded.Shield, null) }, label = { Text("Доступ") },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = Cyan, selectedTextColor = Cyan,
                        indicatorColor = Color(0xFF183548), unselectedIconColor = Muted,
                        unselectedTextColor = Muted
                    )
                )
                NavigationBarItem(
                    selected = tab == 3, onClick = { tab = 3 },
                    icon = { Icon(Icons.Rounded.Person, null) }, label = { Text("Профиль") },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = Cyan, selectedTextColor = Cyan,
                        indicatorColor = Color(0xFF183548), unselectedIconColor = Muted,
                        unselectedTextColor = Muted
                    )
                )
                NavigationBarItem(
                    selected = tab == 4, onClick = { tab = 4 },
                    icon = { Icon(Icons.Rounded.Settings, null) }, label = { Text("Ещё") },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = Cyan, selectedTextColor = Cyan,
                        indicatorColor = Color(0xFF183548), unselectedIconColor = Muted,
                        unselectedTextColor = Muted
                    )
                )
            }
        }
    ) { inset ->
        Column(
            Modifier.fillMaxSize()
                .padding(inset)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp, vertical = 18.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                BrandHeader(compact = true)
                Spacer(Modifier.weight(1f))
                if (tab == 0) StatusChip(connected)
            }
            Text(
                when (tab) {
                    0 -> "ТВОЯ СЕТЬ.\nТВОИ ПРАВИЛА."
                    1 -> "ВЫБЕРИ\nСВОЮ ЛОКАЦИЮ."
                    2 -> "ТВОЙ ДОСТУП."
                    3 -> "ТВОЙ\nАККАУНТ."
                    else -> "НАСТРОЙ\nПОД СЕБЯ."
                },
                color = Ink, fontSize = 27.sp, lineHeight = 31.sp,
                fontWeight = FontWeight.ExtraBold, letterSpacing = (-.5).sp
            )
            Text(
                when (tab) {
                    0 -> "Управляй защищённым соединением в одно касание."
                    1 -> "Выбери точку подключения для своего соединения."
                    2 -> "Информация о состоянии VPN-доступа."
                    3 -> "Управление аккаунтом AlphaVPN."
                    else -> "Инструменты и информация о приложении."
                },
                color = Muted, fontSize = 13.sp
            )

            when (tab) {
                0 -> {
                    Column(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(28.dp))
                            .background(Brush.linearGradient(listOf(Color(0xFF173B55), Color(0xFF101D30), Color(0xFF171D3C))))
                            .border(1.dp, Color(0xFF31546D), RoundedCornerShape(28.dp))
                            .padding(22.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text(
                            if (connected) "СОЕДИНЕНИЕ ЗАЩИЩЕНО" else "ЗАЩИТА ОТКЛЮЧЕНА",
                            color = if (connected) Mint else Muted,
                            fontSize = 10.sp, letterSpacing = 1.7.sp, fontWeight = FontWeight.Bold
                        )
                        Spacer(Modifier.height(20.dp))
                        Box(
                            Modifier.size(174.dp).clip(CircleShape)
                                .background(Brush.radialGradient(listOf(Color(0xFF286D88), Color(0xFF152D48), Color(0xFF101B2D))))
                                .border(1.dp, Color(0xFF438AA4), CircleShape),
                            contentAlignment = Alignment.Center
                        ) {
                            Box(
                                Modifier.size(132.dp).shadow(22.dp, CircleShape)
                                    .background(Brush.linearGradient(listOf(Cyan, Blue)), CircleShape)
                                    .border(2.dp, Color.White.copy(alpha = .25f), CircleShape)
                                    .clickable(enabled = !busy) { onToggle() },
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Rounded.PowerSettingsNew, null, tint = Color(0xFF061722), modifier = Modifier.size(58.dp))
                            }
                        }
                        Spacer(Modifier.height(20.dp))
                        Text(
                            if (connected) "Вы под защитой" else "Подключиться",
                            color = Ink, fontSize = 22.sp, fontWeight = FontWeight.Bold
                        )
                        Spacer(Modifier.height(5.dp))
                        Text(
                            if (connected) "AlphaVPN активно защищает соединение" else "Нажми кнопку, чтобы включить VPN",
                            color = Muted, fontSize = 12.sp, textAlign = TextAlign.Center
                        )
                        if (connected) {
                            Spacer(Modifier.height(9.dp))
                            Surface(color = Color(0xFF123D36), shape = CircleShape) {
                                Row(
                                    Modifier.padding(horizontal = 13.dp, vertical = 7.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Box(Modifier.size(7.dp).background(Mint, CircleShape))
                                    Spacer(Modifier.width(8.dp))
                                    Text("СЕАНС  $sessionClock", color = Mint, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp)
                                }
                            }
                        }
                        Spacer(Modifier.height(20.dp))
                        GradientButton(if (connected) "ОТКЛЮЧИТЬ VPN" else "ПОДКЛЮЧИТЬ VPN", busy, Modifier.fillMaxWidth(), onClick = onToggle)
                    }
                    PremiumCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Public, null, tint = Cyan, modifier = Modifier.size(25.dp))
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text("ТЕКУЩИЙ СЕРВЕР", color = Muted, fontSize = 9.sp, letterSpacing = 1.4.sp)
                                Text(servers.getOrNull(selectedServer)?.name ?: "Нет доступного сервера", color = Ink, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                            }
                            TextButton(onClick = { tab = 1 }) { Text("ВЫБРАТЬ", color = Cyan, fontSize = 10.sp) }
                        }
                    }
                    PremiumCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text("ТРАФИК АККАУНТА", color = Muted, fontSize = 9.sp, letterSpacing = 1.3.sp)
                                Text(accessDescription, color = Ink, fontSize = 13.sp)
                            }
                            Text(usageLabel, color = Cyan, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                        }
                        Spacer(Modifier.height(12.dp))
                        LinearProgressIndicator(progress = fill, modifier = Modifier.fillMaxWidth().height(7.dp).clip(CircleShape), color = Cyan, trackColor = Panel2)
                        TextButton(onClick = { tab = 2 }) { Text("ПОДРОБНЕЕ О ДОСТУПЕ", color = Cyan, fontSize = 10.sp) }
                    }
                }
                1 -> {
                    PremiumCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text("ЛОКАЦИИ", color = Ink, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                                Text(if (servers.isEmpty()) "Список пока пуст" else "${servers.size} доступно для подключения", color = Muted, fontSize = 12.sp)
                            }
                            IconButton(onClick = onRefresh, enabled = !loadingAccess) {
                                if (loadingAccess) CircularProgressIndicator(Modifier.size(20.dp), color = Cyan, strokeWidth = 2.dp)
                                else Icon(Icons.Rounded.Refresh, null, tint = Cyan)
                            }
                        }
                        Spacer(Modifier.height(10.dp))
                        if (servers.isEmpty()) {
                            Text("Серверы появятся здесь после загрузки доступа аккаунта.", color = Muted, fontSize = 13.sp)
                        } else {
                            OutlinedTextField(
                                value = serverQuery, onValueChange = { serverQuery = it },
                                modifier = Modifier.fillMaxWidth(), singleLine = true,
                                placeholder = { Text("Поиск страны или сервера", color = Muted) },
                                leadingIcon = { Icon(Icons.Rounded.Search, null, tint = Muted) },
                                shape = RoundedCornerShape(15.dp), colors = fieldColors()
                            )
                            Spacer(Modifier.height(8.dp))
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                FilterChip(selected = !favoritesOnly, onClick = { favoritesOnly = false }, label = { Text("Все") })
                                FilterChip(selected = favoritesOnly, onClick = { favoritesOnly = true }, label = { Text("Избранное") })
                            }
                            val visibleServers = servers.withIndex().filter { (_, server) ->
                                server.name.contains(serverQuery, ignoreCase = true) && (!favoritesOnly || server.name in favoriteNames)
                            }
                            if (visibleServers.isEmpty()) Text(if (favoritesOnly) "Избранное пока пусто." else "Ничего не найдено.", color = Muted, fontSize = 13.sp)
                            visibleServers.forEach { indexed ->
                                val index = indexed.index
                                val server = indexed.value
                                val selected = index == selectedServer
                                Surface(
                                    onClick = { recentNames = (listOf(server.name) + recentNames.filterNot { it == server.name }).take(5).also { uiPrefs.edit().putString("recent", it.joinToString("|")).apply() }; onSelectServer(index) },
                                    color = if (selected) Color(0xFF17394A) else Panel2,
                                    shape = RoundedCornerShape(17.dp),
                                    border = BorderStroke(1.dp, if (selected) Cyan.copy(alpha = .55f) else Edge),
                                    modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp)
                                ) {
                                    Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                                        Box(Modifier.size(40.dp).clip(RoundedCornerShape(13.dp)).background(Color(0xFF203D52)), contentAlignment = Alignment.Center) {
                                            Icon(Icons.Rounded.Public, null, tint = Cyan)
                                        }
                                        Spacer(Modifier.width(13.dp))
                                        Column(Modifier.weight(1f)) {
                                            Text(server.name, color = Ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                            Text(if (selected) "Выбран для подключения" else "Нажмите, чтобы выбрать", color = Muted, fontSize = 11.sp)
                                        }
                                        IconButton(onClick = {
                                            (if (server.name in favoriteNames) favoriteNames - server.name else favoriteNames + server.name).also { favoriteNames = it; uiPrefs.edit().putStringSet("favorites", it).apply() }
                                        }) {
                                            Icon(if (server.name in favoriteNames) Icons.Rounded.Star else Icons.Rounded.StarBorder, null,
                                                tint = if (server.name in favoriteNames) Color(0xFFFFD166) else Muted)
                                        }
                                        if (selected) Icon(Icons.Rounded.CheckCircle, null, tint = Mint)
                                        else Icon(Icons.Rounded.ChevronRight, null, tint = Muted)
                                    }
                                }
                            }
                        }
                    }
                }
                2 -> {
                    PremiumCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Shield, null, tint = Cyan, modifier = Modifier.size(30.dp))
                            Spacer(Modifier.width(12.dp))
                            Column {
                                Text("СТАТУС ДОСТУПА", color = Muted, fontSize = 9.sp, letterSpacing = 1.4.sp)
                                Text(if (servers.isNotEmpty()) "Аккаунт загружен" else "Нет активного доступа", color = Ink, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                        Spacer(Modifier.height(18.dp))
                        Text(accessDescription, color = Ink, fontSize = 14.sp)
                        Spacer(Modifier.height(18.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("Использовано", color = Muted, modifier = Modifier.weight(1f), fontSize = 12.sp)
                            Text(usageLabel, color = Cyan, fontWeight = FontWeight.Bold)
                        }
                        Spacer(Modifier.height(8.dp))
                        LinearProgressIndicator(progress = fill, modifier = Modifier.fillMaxWidth().height(8.dp).clip(CircleShape), color = Cyan, trackColor = Panel2)
                        Spacer(Modifier.height(18.dp))
                        GradientButton("ОБНОВИТЬ ДАННЫЕ", loadingAccess, Modifier.fillMaxWidth(), onClick = onRefresh)
                    }
                    Text("Доступ привязан к вашему аккаунту AlphaVPN. При повторном входе приложение загрузит его снова.", color = Muted, fontSize = 12.sp)
                }
                3 -> {
                    PremiumCard {
                        Box(Modifier.size(58.dp).clip(RoundedCornerShape(18.dp)).background(Color(0xFF203D52)), contentAlignment = Alignment.Center) {
                            Icon(Icons.Rounded.AccountCircle, null, tint = Cyan, modifier = Modifier.size(34.dp))
                        }
                        Spacer(Modifier.height(14.dp))
                        Text(if (isGuest) "Гостевой доступ AlphaVPN" else "Аккаунт AlphaVPN", color = Ink, fontSize = 19.sp, fontWeight = FontWeight.Bold)
                        Text(if (isGuest) "Бесплатный доступ на 3 дня и 1 устройство. Вход в аккаунт необязателен." else "Вход выполнен. Управление доступом и подключением доступно в приложении.", color = Muted, fontSize = 12.sp)
                        Spacer(Modifier.height(18.dp))
                        if (isGuest) {
                            OutlinedButton(onClick = { loginExpanded = !loginExpanded }, modifier = Modifier.fillMaxWidth(), border = BorderStroke(1.dp, Cyan.copy(alpha = .7f)), shape = RoundedCornerShape(15.dp)) {
                                Icon(Icons.Rounded.Login, null, tint = Cyan)
                                Spacer(Modifier.width(8.dp))
                                Text(if (loginExpanded) "Скрыть вход" else "Войти в аккаунт", color = Cyan)
                            }
                            if (loginExpanded) {
                                Spacer(Modifier.height(12.dp))
                                OutlinedTextField(value = loginEmail, onValueChange = { loginEmail = it }, modifier = Modifier.fillMaxWidth(), singleLine = true, label = { Text("Email") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email), shape = RoundedCornerShape(15.dp), colors = fieldColors())
                                Spacer(Modifier.height(10.dp))
                                OutlinedTextField(value = loginPassword, onValueChange = { loginPassword = it }, modifier = Modifier.fillMaxWidth(), singleLine = true, label = { Text("Пароль") }, visualTransformation = PasswordVisualTransformation(), shape = RoundedCornerShape(15.dp), colors = fieldColors())
                                Spacer(Modifier.height(12.dp))
                                GradientButton("ВОЙТИ В АККАУНТ", busy, Modifier.fillMaxWidth()) { onLogin(loginEmail, loginPassword) }
                            }
                        } else {
                            OutlinedButton(onClick = onLogout, modifier = Modifier.fillMaxWidth(), border = BorderStroke(1.dp, Edge), shape = RoundedCornerShape(15.dp)) {
                                Icon(Icons.Rounded.Logout, null, tint = Ink)
                                Spacer(Modifier.width(8.dp))
                                Text("Выйти из аккаунта", color = Ink)
                            }
                        }
                    }
                    PremiumCard {
                        Text("ALPHAVPN", color = Cyan, fontSize = 10.sp, letterSpacing = 2.sp, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(7.dp))
                        Text("Privacy is your power.", color = Ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                        Text("Версия приложения 2.0", color = Muted, fontSize = 12.sp)
                    }
                }
                else -> {
                    PremiumCard {
                        Text("БЫСТРЫЕ ИНСТРУМЕНТЫ", color = Cyan, fontSize = 10.sp, letterSpacing = 1.5.sp, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(12.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.History, null, tint = Cyan)
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text("Недавние серверы", color = Ink, fontWeight = FontWeight.SemiBold)
                                Text(if (recentNames.isEmpty()) "История появится после выбора сервера" else recentNames.joinToString(" • "), color = Muted, fontSize = 11.sp)
                            }
                        }
                        Spacer(Modifier.height(16.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Favorite, null, tint = Color(0xFFFFD166))
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text("Избранные серверы", color = Ink, fontWeight = FontWeight.SemiBold)
                                Text("${favoriteNames.size} в избранном", color = Muted, fontSize = 11.sp)
                            }
                            TextButton(onClick = { tab = 1; favoritesOnly = true }) { Text("ОТКРЫТЬ", color = Cyan) }
                        }
                    }
                    PremiumCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text("ВНЕШНИЙ ВИД", color = Cyan, fontSize = 10.sp, letterSpacing = 1.5.sp, fontWeight = FontWeight.Bold)
                                Text("Выбери тему AlphaVPN", color = Ink, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                                Text("Изменения применяются сразу и сохраняются на устройстве.", color = Muted, fontSize = 11.sp)
                            }
                            Icon(Icons.Rounded.Palette, null, tint = Cyan, modifier = Modifier.size(28.dp))
                        }
                        Spacer(Modifier.height(14.dp))
                        palettes.forEach { palette ->
                            val chosen = activePalette.id == palette.id
                            Surface(
                                onClick = { activePalette = palette },
                                color = if (chosen) palette.panel2 else Panel,
                                shape = RoundedCornerShape(16.dp),
                                border = BorderStroke(if (chosen) 2.dp else 1.dp, if (chosen) palette.accent else Edge),
                                modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp)
                            ) {
                                Row(Modifier.padding(13.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                        listOf(palette.bg, palette.panel, palette.accent, palette.secondary).forEach { shade ->
                                            Box(Modifier.size(17.dp).clip(CircleShape).background(shade).border(1.dp, palette.muted.copy(alpha = .35f), CircleShape))
                                        }
                                    }
                                    Spacer(Modifier.width(12.dp))
                                    Column(Modifier.weight(1f)) {
                                        Text(palette.title, color = Ink, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                        Text(palette.subtitle, color = Muted, fontSize = 10.sp)
                                    }
                                    if (chosen) Icon(Icons.Rounded.CheckCircle, null, tint = palette.accent)
                                }
                            }
                        }
                    }
                    PremiumCard {
                        Text("ДИАГНОСТИКА", color = Cyan, fontSize = 10.sp, letterSpacing = 1.5.sp, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(10.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Security, null, tint = if (connected) Mint else Muted)
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text("VPN-туннель", color = Ink, fontWeight = FontWeight.SemiBold)
                                Text(if (connected) "Сервис сообщает: подключено" else "Сервис сообщает: отключено", color = Muted, fontSize = 11.sp)
                            }
                        }
                        Spacer(Modifier.height(14.dp))
                        OutlinedButton(onClick = onRefresh, enabled = !loadingAccess, modifier = Modifier.fillMaxWidth(), shape = RoundedCornerShape(14.dp)) {
                            Icon(Icons.Rounded.Sync, null)
                            Spacer(Modifier.width(8.dp))
                            Text(if (loadingAccess) "Обновление…" else "Обновить подписку и серверы")
                        }
                    }
                    PremiumCard {
                        Text("СЕТЕВАЯ ДИАГНОСТИКА", color = Cyan, fontSize = 10.sp, letterSpacing = 1.5.sp, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(9.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.NetworkCheck, null, tint = if (networkLatency != null) Mint else Muted, modifier = Modifier.size(25.dp))
                            Spacer(Modifier.width(11.dp))
                            Column(Modifier.weight(1f)) {
                                Text("Связь с AlphaVPN API", color = Ink, fontWeight = FontWeight.SemiBold)
                                Text(
                                    when {
                                        checkingNetwork -> "Проверяем доступность сервера…"
                                        networkLatency != null -> "Сервер отвечает за ${networkLatency} мс"
                                        else -> "Проверь доступность сервера"
                                    },
                                    color = Muted, fontSize = 11.sp
                                )
                            }
                            if (checkingNetwork) CircularProgressIndicator(Modifier.size(20.dp), color = Cyan, strokeWidth = 2.dp)
                            else Icon(Icons.Rounded.Verified, null, tint = if (networkLatency != null) Mint else Muted)
                        }
                        Spacer(Modifier.height(13.dp))
                        OutlinedButton(
                            onClick = onCheckNetwork,
                            enabled = !checkingNetwork,
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(14.dp)
                        ) {
                            Icon(Icons.Rounded.Speed, null)
                            Spacer(Modifier.width(8.dp))
                            Text(if (checkingNetwork) "Проверка…" else "Проверить соединение")
                        }
                    }
                    PremiumCard {
                        Text("О ПРИЛОЖЕНИИ", color = Cyan, fontSize = 10.sp, letterSpacing = 1.5.sp, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(8.dp))
                        Text("AlphaVPN Android", color = Ink, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                        Text("Версия 2.0 • Xray core", color = Muted, fontSize = 12.sp)
                    }
                }
            }
            if (!error.isNullOrBlank()) {
                Surface(color = Color(0xFF351D2A), shape = RoundedCornerShape(14.dp), border = BorderStroke(1.dp, Color(0xFF6A3546))) {
                    Text(error, color = Color(0xFFFFB6C2), fontSize = 12.sp, modifier = Modifier.padding(14.dp))
                }
            }
            Spacer(Modifier.height(8.dp))
        }
    }
}

@Composable
private fun BrandHeader(compact: Boolean = false) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier.size(if (compact) 44.dp else 56.dp).clip(RoundedCornerShape(16.dp))
                .background(Brush.linearGradient(listOf(Cyan, Blue))),
            contentAlignment = Alignment.Center
        ) {
            Text("A", color = Color(0xFF061622), fontSize = if (compact) 25.sp else 31.sp, fontWeight = FontWeight.Black)
        }
        Spacer(Modifier.width(12.dp))
        Column {
            Text("ALPHA VPN", color = Ink, fontSize = if (compact) 18.sp else 21.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.2.sp)
            Text("PRIVATE NETWORK", color = Cyan, fontSize = 9.sp, letterSpacing = 2.sp, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun StatusChip(connected: Boolean) {
    Surface(color = if (connected) Color(0xFF123D36) else Color(0xFF273344), shape = CircleShape) {
        Text(if (connected) "● ЗАЩИЩЕНО" else "● НЕ ПОДКЛЮЧЕНО",
            color = if (connected) Mint else Muted, fontSize = 9.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(horizontal = 11.dp, vertical = 7.dp))
    }
}

@Composable
private fun PremiumCard(content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxWidth().shadow(8.dp, RoundedCornerShape(23.dp))
            .clip(RoundedCornerShape(23.dp)).background(Panel)
            .border(1.dp, Edge, RoundedCornerShape(23.dp)).padding(18.dp),
        content = content
    )
}

@Composable
private fun GradientButton(text: String, busy: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Button(
        onClick = onClick, enabled = !busy, modifier = modifier.height(54.dp),
        shape = RoundedCornerShape(17.dp),
        colors = ButtonDefaults.buttonColors(containerColor = Cyan, contentColor = Color(0xFF061722), disabledContainerColor = Cyan.copy(alpha = .45f))
    ) {
        if (busy) {
            CircularProgressIndicator(Modifier.size(18.dp), color = Color(0xFF061722), strokeWidth = 2.dp)
            Spacer(Modifier.width(10.dp))
        }
        Text(text, fontWeight = FontWeight.ExtraBold, letterSpacing = .7.sp, fontSize = 13.sp)
    }
}

@Composable
private fun fieldColors() = OutlinedTextFieldDefaults.colors(
    focusedBorderColor = Cyan, unfocusedBorderColor = Edge,
    focusedLabelColor = Cyan, unfocusedLabelColor = Muted,
    focusedTextColor = Ink, unfocusedTextColor = Ink, cursorColor = Cyan
)