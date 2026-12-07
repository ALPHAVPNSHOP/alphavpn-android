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
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.style.TextAlign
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

private val Night = Color(0xFF070C14)
private val Panel = Color(0xFF101A29)
private val Panel2 = Color(0xFF152438)
private val Edge = Color(0xFF263B52)
private val Cyan = Color(0xFF63E8E4)
private val Blue = Color(0xFF6D9EFF)
private val Mint = Color(0xFF57E2B3)
private val Ink = Color(0xFFF2F7FF)
private val Muted = Color(0xFF91A4BA)
private val Danger = Color(0xFFFF7188)

private val AlphaColors = darkColorScheme(
    primary = Cyan, secondary = Blue, background = Night, surface = Panel,
    onPrimary = Color(0xFF04131B), onBackground = Ink, onSurface = Ink,
    error = Danger
)

class MainActivity : ComponentActivity() {
    private val prefs by lazy { getSharedPreferences("alphavpn", Context.MODE_PRIVATE) }
    private var token by mutableStateOf<String?>(null)
    private var servers by mutableStateOf<List<Server>>(emptyList())
    private var selectedServer by mutableIntStateOf(0)
    private var connected by mutableStateOf(false)
    private var busy by mutableStateOf(false)
    private var loadingAccess by mutableStateOf(false)
    private var error by mutableStateOf<String?>(null)
    private var accessDescription by mutableStateOf("Проверяем доступ аккаунта…")
    private var usageRatio by mutableFloatStateOf(0f)
    private var usageLabel by mutableStateOf("—")
    private var pendingConfig: String? = null
    private lateinit var vpnPermission: androidx.activity.result.ActivityResultLauncher<Intent>

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        token = prefs.getString("token", null)
        selectedServer = prefs.getInt("server", 0)
        connected = AlphaVpnService.running
        window.statusBarColor = android.graphics.Color.rgb(7, 12, 20)
        window.navigationBarColor = android.graphics.Color.rgb(7, 12, 20)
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
                        loggedIn = token != null,
                        servers = servers,
                        selectedServer = selectedServer,
                        connected = connected,
                        busy = busy,
                        loadingAccess = loadingAccess,
                        error = error,
                        accessDescription = accessDescription,
                        usageRatio = usageRatio,
                        usageLabel = usageLabel,
                        onLogin = ::login,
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
        if (token != null) loadAccess()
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
                prefs.edit().putString("token", result).apply()
                token = result
                loadAccess()
            } catch (e: Exception) {
                error = e.message ?: "Не удалось войти"
            } finally {
                busy = false
            }
        }
    }

    private fun loadAccess() {
        val auth = token ?: return
        if (loadingAccess) return
        loadingAccess = true
        error = null
        accessDescription = "Загружаем доступ аккаунта…"
        lifecycleScope.launch {
            try {
                val info = withContext(Dispatchers.IO) {
                    val url = Api.subscriptionUrl(auth)
                    Api.fetchSubscription(url, deviceHeaders())
                }
                servers = info.servers
                if (selectedServer !in servers.indices) selectedServer = 0
                prefs.edit().putInt("server", selectedServer).apply()
                val gb = 1024.0 * 1024 * 1024
                val used = String.format(Locale.US, "%.1f", info.usedBytes / gb)
                val total = if (info.totalBytes > 0) String.format(Locale.US, "%.0f ГБ", info.totalBytes / gb) else "Безлимит"
                val expiry = if (info.expireEpoch > 0) SimpleDateFormat("dd.MM.yyyy", Locale.getDefault()).format(Date(info.expireEpoch * 1000)) else "—"
                accessDescription = "$used ГБ из $total использовано  •  до $expiry"
                usageRatio = if (info.totalBytes > 0) (info.usedBytes.toDouble() / info.totalBytes).toFloat().coerceIn(0f, 1f) else 0f
                usageLabel = if (info.totalBytes > 0) "${(usageRatio * 100).toInt()}%" else "∞"
            } catch (e: Exception) {
                if (e.message == "SESSION") logout()
                else {
                    accessDescription = "Доступ не загружен"
                    error = e.message ?: "Проверьте интернет и повторите попытку"
                }
            } finally {
                loadingAccess = false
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
            error = "Для подключения нужен активный доступ аккаунта"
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
        prefs.edit().clear().apply()
        token = null
        servers = emptyList()
        selectedServer = 0
        connected = false
        accessDescription = "Войдите, чтобы проверить доступ"
        usageRatio = 0f
        usageLabel = "—"
        error = null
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
    servers: List<Server>,
    selectedServer: Int,
    connected: Boolean,
    busy: Boolean,
    loadingAccess: Boolean,
    error: String?,
    accessDescription: String,
    usageRatio: Float,
    usageLabel: String,
    onLogin: (String, String) -> Unit,
    onRefresh: () -> Unit,
    onSelectServer: (Int) -> Unit,
    onToggle: () -> Unit,
    onLogout: () -> Unit
) {
    if (!loggedIn) LoginScreen(busy, error, onLogin) else Dashboard(
        servers, selectedServer, connected, busy, loadingAccess, error,
        accessDescription, usageRatio, usageLabel, onRefresh, onSelectServer, onToggle, onLogout
    )
}

@Composable
private fun LoginScreen(busy: Boolean, error: String?, onLogin: (String, String) -> Unit) {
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
    usageRatio: Float, usageLabel: String, onRefresh: () -> Unit,
    onSelectServer: (Int) -> Unit, onToggle: () -> Unit, onLogout: () -> Unit
) {
    var tab by remember { mutableIntStateOf(0) }
    var picker by remember { mutableStateOf(false) }
    val fill by animateFloatAsState(usageRatio, label = "traffic")
    Scaffold(
        containerColor = Night,
        bottomBar = {
            NavigationBar(containerColor = Color(0xFF0D1724), contentColor = Cyan) {
                NavigationBarItem(selected = tab == 0, onClick = { tab = 0 }, icon = { Icon(Icons.Rounded.Home, null) }, label = { Text("Главная") })
                NavigationBarItem(selected = tab == 1, onClick = { tab = 1; picker = true }, icon = { Icon(Icons.Rounded.Public, null) }, label = { Text("Серверы") })
                NavigationBarItem(selected = tab == 2, onClick = { tab = 2 }, icon = { Icon(Icons.Rounded.Shield, null) }, label = { Text("Доступ") })
                NavigationBarItem(selected = tab == 3, onClick = { tab = 3 }, icon = { Icon(Icons.Rounded.Person, null) }, label = { Text("Профиль") })
            }
        }
    ) { inset ->
        LazyColumn(
            Modifier.fillMaxSize().padding(inset),
            contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 20.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            item { BrandHeader(compact = true) }
            item {
                Column(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(30.dp))
                        .background(Brush.linearGradient(listOf(Color(0xFF173B55), Color(0xFF111C31), Color(0xFF171D3C))))
                        .border(1.dp, Color(0xFF31546D), RoundedCornerShape(30.dp)).padding(22.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text("SECURE CONNECTION", color = Cyan, fontSize = 9.sp, letterSpacing = 1.5.sp, modifier = Modifier.weight(1f))
                        StatusChip(connected)
                    }
                    Spacer(Modifier.height(25.dp))
                    Text(if (connected) "Вы под защитой" else "Ваш интернет\nне защищён",
                        color = if (connected) Mint else Ink, fontSize = 26.sp, lineHeight = 31.sp,
                        fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
                    Spacer(Modifier.height(5.dp))
                    Text(if (connected) "Соединение AlphaVPN активно" else "Подключитесь к защищённой сети",
                        color = Muted, fontSize = 12.sp, textAlign = TextAlign.Center)
                    Spacer(Modifier.height(25.dp))
                    Box(
                        Modifier.size(164.dp).clip(CircleShape)
                            .background(Brush.radialGradient(listOf(Color(0xFF286D88), Color(0xFF152D48), Color(0xFF17263C))))
                            .border(1.dp, Color(0xFF438AA4), CircleShape),
                        contentAlignment = Alignment.Center
                    ) {
                        Box(
                            Modifier.size(128.dp).shadow(20.dp, CircleShape)
                                .background(Brush.linearGradient(listOf(Cyan, Blue)), CircleShape)
                                .border(2.dp, Color.White.copy(alpha = .24f), CircleShape)
                                .clickable(enabled = !busy) { onToggle() },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Rounded.PowerSettingsNew, null, tint = Color(0xFF061722), modifier = Modifier.size(58.dp))
                        }
                    }
                    Spacer(Modifier.height(22.dp))
                    GradientButton(if (connected) "ОТКЛЮЧИТЬ VPN" else "ПОДКЛЮЧИТЬ VPN", busy,
                        Modifier.fillMaxWidth(), onClick = onToggle)
                    Spacer(Modifier.height(13.dp))
                    Text("ЗАЩИТА НА БАЗЕ XRAY", color = Muted, fontSize = 9.sp, letterSpacing = 1.4.sp)
                }
            }
            item {
                PremiumCard {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.Public, null, tint = Cyan, modifier = Modifier.size(25.dp))
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text("ЛОКАЦИЯ", color = Muted, fontSize = 9.sp, letterSpacing = 1.5.sp)
                            Text(servers.getOrNull(selectedServer)?.name ?: "Сервер не выбран",
                                color = Ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                        }
                        TextButton(onClick = { picker = true }) { Text("ИЗМЕНИТЬ", color = Cyan, fontSize = 10.sp) }
                    }
                    Spacer(Modifier.height(14.dp))
                    Surface(
                        onClick = { picker = true }, color = Panel2, shape = RoundedCornerShape(16.dp),
                        border = BorderStroke(1.dp, Edge), modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(servers.getOrNull(selectedServer)?.name ?: if (loadingAccess) "Загрузка серверов…" else "Нет доступных серверов",
                                color = Ink, modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                            Icon(Icons.Rounded.ExpandMore, null, tint = Cyan)
                        }
                    }
                }
            }
            item {
                PremiumCard {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("ДОСТУП АККАУНТА", color = Muted, fontSize = 9.sp, letterSpacing = 1.5.sp)
                            Text("Состояние доступа", color = Ink, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                        }
                        IconButton(onClick = onRefresh, enabled = !loadingAccess) {
                            if (loadingAccess) CircularProgressIndicator(Modifier.size(20.dp), color = Cyan, strokeWidth = 2.dp)
                            else Icon(Icons.Rounded.Refresh, null, tint = Cyan)
                        }
                    }
                    Spacer(Modifier.height(10.dp))
                    Text(accessDescription, color = Ink, fontSize = 13.sp)
                    Spacer(Modifier.height(16.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("ИСПОЛЬЗОВАНИЕ ТРАФИКА", color = Muted, fontSize = 9.sp, letterSpacing = 1.sp, modifier = Modifier.weight(1f))
                        Text(usageLabel, color = Cyan, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    }
                    Spacer(Modifier.height(9.dp))
                    LinearProgressIndicator(progress = { fill }, modifier = Modifier.fillMaxWidth().height(7.dp).clip(CircleShape),
                        color = Cyan, trackColor = Panel2)
                }
            }
            if (!error.isNullOrBlank()) item {
                Surface(color = Color(0xFF351D2A), shape = RoundedCornerShape(14.dp), border = BorderStroke(1.dp, Color(0xFF6A3546))) {
                    Text(error, color = Color(0xFFFFB6C2), fontSize = 12.sp, modifier = Modifier.padding(14.dp))
                }
            }
            item {
                PremiumCard {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.AccountCircle, null, tint = Cyan, modifier = Modifier.size(28.dp))
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text("ПРОФИЛЬ", color = Muted, fontSize = 9.sp, letterSpacing = 1.5.sp)
                            Text("Ваш аккаунт AlphaVPN", color = Ink, fontSize = 17.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                    Spacer(Modifier.height(10.dp))
                    Text("Доступ к VPN предоставляется после входа в аккаунт.", color = Muted, fontSize = 12.sp)
                    Spacer(Modifier.height(14.dp))
                    OutlinedButton(onClick = onLogout, modifier = Modifier.fillMaxWidth(),
                        border = BorderStroke(1.dp, Edge), shape = RoundedCornerShape(15.dp)) {
                        Icon(Icons.Rounded.Logout, null, tint = Ink)
                        Spacer(Modifier.width(8.dp))
                        Text("Выйти из аккаунта", color = Ink)
                    }
                }
            }
            item { Text("ALPHAVPN  •  PRIVACY IS YOUR POWER", color = Muted, fontSize = 9.sp, letterSpacing = 1.2.sp, modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center) }
        }
    }
    if (picker) {
        AlertDialog(
            onDismissRequest = { picker = false },
            title = { Text("Выберите сервер") },
            text = {
                if (servers.isEmpty()) Text("Нет доступных серверов. Обновите доступ аккаунта.")
                else Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    servers.forEachIndexed { index, server ->
                        Surface(
                            onClick = { onSelectServer(index); picker = false },
                            color = if (index == selectedServer) Color(0xFF17394A) else Panel2,
                            shape = RoundedCornerShape(12.dp), modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Rounded.Public, null, tint = Cyan)
                                Spacer(Modifier.width(10.dp))
                                Text(server.name, color = Ink, modifier = Modifier.weight(1f))
                                if (index == selectedServer) Icon(Icons.Rounded.Check, null, tint = Mint)
                            }
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { picker = false }) { Text("ГОТОВО") } },
            containerColor = Panel, titleContentColor = Ink, textContentColor = Muted
        )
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
