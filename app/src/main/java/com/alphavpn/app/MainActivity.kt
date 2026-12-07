package com.alphavpn.app

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

/** AlphaVPN Ultra — premium native UI. Existing API and VPN engine contracts are preserved. */
class MainActivity : Activity() {
    private val ui = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private lateinit var prefs: SharedPreferences
    private lateinit var root: LinearLayout
    private var servers: List<Server> = emptyList()
    private var selectedServer = 0
    private var pendingConfig: String? = null
    private var scroll: ScrollView? = null

    private var statusView: TextView? = null
    private var statusPill: TextView? = null
    private var connectAction: TextView? = null
    private var selectedServerName: TextView? = null
    private var subscriptionInfo: TextView? = null
    private var usageFill: View? = null
    private var usageTrack: FrameLayout? = null
    private var usagePercent: TextView? = null
    private var errorView: TextView? = null
    private var refreshAction: TextView? = null
    private val navItems = mutableListOf<Pair<TextView, TextView>>()
    private val sectionViews = mutableListOf<View>()

    private val bg = Color.rgb(5, 9, 16)
    private val surface = Color.rgb(12, 19, 30)
    private val surface2 = Color.rgb(17, 28, 43)
    private val surface3 = Color.rgb(22, 37, 54)
    private val line = Color.rgb(31, 49, 68)
    private val cyan = Color.rgb(83, 225, 238)
    private val blue = Color.rgb(92, 151, 255)
    private val mint = Color.rgb(62, 224, 173)
    private val white = Color.rgb(241, 247, 255)
    private val muted = Color.rgb(133, 153, 177)
    private val red = Color.rgb(255, 104, 124)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        prefs = getSharedPreferences("alphavpn", Context.MODE_PRIVATE)
        selectedServer = prefs.getInt("server", 0)
        window.statusBarColor = bg
        window.navigationBarColor = bg
        if (Build.VERSION.SDK_INT >= 29) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        root = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(bg) }
        setContentView(root)
        if (prefs.getString("token", null) == null) showLogin() else showMain()
    }

    override fun onResume() {
        super.onResume()
        AlphaVpnService.listener = { running, err -> render(running, err) }
        render(AlphaVpnService.running, null)
    }

    override fun onPause() {
        AlphaVpnService.listener = null
        super.onPause()
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    private fun beginScreen(): LinearLayout {
        root.removeAllViews()
        val sc = ScrollView(this).apply {
            isFillViewport = true
            clipToPadding = false
            isVerticalScrollBarEnabled = false
            overScrollMode = View.OVER_SCROLL_NEVER
        }
        scroll = sc
        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(18), dp(20), dp(30))
        }
        sc.addView(body, ScrollView.LayoutParams(-1, -2))
        root.addView(sc, LinearLayout.LayoutParams(-1, 0, 1f))
        return body
    }

    private fun showLogin() {
        clearUiRefs()
        val body = beginScreen()
        body.addView(space(30))
        val brandRow = row()
        brandRow.addView(logoMark(58))
        val brandText = column().apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(13), 0, 0, 0)
            addView(txt("ALPHA VPN", 20, white, true, 0.08f))
            addView(txt("PRIVATE NETWORK", 9, cyan, true, 0.2f))
        }
        brandRow.addView(brandText)
        body.addView(brandRow)
        body.addView(space(42))
        body.addView(txt("ВАШ ИНТЕРНЕТ.\nВАШИ ПРАВИЛА.", 31, white, true, -0.02f))
        body.addView(space(12))
        body.addView(txt("Защищённое соединение и приватность\nв одном касании.", 15, muted))
        body.addView(space(30))

        val panel = card(26)
        panel.addView(txt("С возвращением", 23, white, true))
        panel.addView(space(5))
        panel.addView(txt("Войдите в свой аккаунт AlphaVPN", 13, muted))
        val email = input("Email", InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS)
        val password = input("Пароль", InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD)
        panel.addView(email, matchHeight(56, 14))
        panel.addView(password, matchHeight(56, 12))
        val err = txt("", 12, red)
        errorView = err
        panel.addView(err)
        val login = action("Войти в AlphaVPN", true)
        panel.addView(login, matchHeight(56, 17))
        login.setOnClickListener {
            val e = email.text.toString().trim()
            val p = password.text.toString()
            if (e.isEmpty() || p.isEmpty()) {
                err.text = "Введите email и пароль"
                return@setOnClickListener
            }
            login.isEnabled = false
            login.text = "Проверяем данные…"
            err.text = ""
            io.execute {
                try {
                    val token = Api.login(e, p)
                    prefs.edit().putString("token", token).apply()
                    ui.post { showMain() }
                } catch (ex: Exception) {
                    ui.post {
                        err.text = ex.message ?: "Не удалось войти"
                        login.isEnabled = true
                        login.text = "Войти в AlphaVPN"
                    }
                }
            }
        }
        body.addView(panel)
        body.addView(space(22))
        body.addView(centerTxt("ЗАЩИТА • СВОБОДА • КОНФИДЕНЦИАЛЬНОСТЬ", 9, muted, true))
    }

    private fun showMain() {
        clearUiRefs()
        val body = beginScreen()
        val header = row()
        header.addView(logoMark(44))
        val brand = column().apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(11), 0, 0, 0)
            addView(txt("ALPHA VPN", 18, white, true, 0.07f))
            addView(txt("ULTRA PRIVATE NETWORK", 8, muted, true, 0.16f))
        }
        header.addView(brand, LinearLayout.LayoutParams(0, -2, 1f))
        val accountButton = iconTile("⌘")
        header.addView(accountButton, size(44, 44))
        body.addView(header)
        body.addView(space(25))

        val hero = column().apply {
            setPadding(dp(20), dp(20), dp(20), dp(20))
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.rgb(17, 43, 64), Color.rgb(10, 21, 37), Color.rgb(18, 27, 52))
            ).apply { cornerRadius = dp(28).toFloat(); setStroke(dp(1), Color.rgb(37, 75, 101)) }
            elevation = dp(3).toFloat()
        }
        val heroTop = row()
        heroTop.addView(txt("SECURE CONNECTION", 9, cyan, true, 0.18f), LinearLayout.LayoutParams(0, -2, 1f))
        statusPill = pill("●  DISCONNECTED", muted, Color.rgb(34, 45, 61))
        heroTop.addView(statusPill)
        hero.addView(heroTop)
        hero.addView(space(23))
        statusView = centerTxt("Ваш интернет\nне защищён", 25, white, true)
        hero.addView(statusView)
        hero.addView(space(5))
        hero.addView(centerTxt("Подключитесь к защищённой сети AlphaVPN", 11, muted))
        hero.addView(space(24))

        val orbOuter = FrameLayout(this)
        orbOuter.addView(View(this).apply {
            background = oval(Color.rgb(21, 72, 94), Color.rgb(44, 126, 151), 1)
        }, FrameLayout.LayoutParams(dp(154), dp(154), Gravity.CENTER))
        orbOuter.addView(View(this).apply {
            background = oval(Color.rgb(18, 52, 75), Color.rgb(43, 102, 137), 1)
        }, FrameLayout.LayoutParams(dp(132), dp(132), Gravity.CENTER))
        val orb = TextView(this).apply {
            text = "⏻"
            textSize = 48f
            gravity = Gravity.CENTER
            typeface = Typeface.create("sans-serif-light", Typeface.NORMAL)
            setTextColor(Color.rgb(4, 20, 32))
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.rgb(110, 244, 241), Color.rgb(50, 180, 230), Color.rgb(108, 139, 255))
            ).apply { shape = GradientDrawable.OVAL }
            elevation = dp(12).toFloat()
            isClickable = true
            isFocusable = true
        }
        orbOuter.addView(orb, FrameLayout.LayoutParams(dp(104), dp(104), Gravity.CENTER))
        hero.addView(orbOuter, LinearLayout.LayoutParams(-1, dp(164)))
        orbOuter.setOnClickListener { toggle() }
        orb.setOnClickListener { toggle() }
        hero.addView(space(20))
        connectAction = action("ПОДКЛЮЧИТЬ VPN", true).apply {
            textSize = 14f
            letterSpacing = 0.07f
        }
        hero.addView(connectAction, matchHeight(56))
        connectAction?.setOnClickListener { toggle() }
        hero.addView(space(12))
        hero.addView(centerTxt("ЗАЩИТА НА БАЗЕ XRAY", 8, muted, true))
        body.addView(hero)
        sectionViews.add(hero)
        body.addView(space(20))

        val serverCard = card(23)
        val serverTop = row()
        serverTop.addView(iconTile("◎"), size(44, 44))
        val serverHeading = column().apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), 0, 0, 0)
            addView(txt("ЛОКАЦИЯ", 9, muted, true, 0.16f))
            addView(txt("Ваш сервер", 17, white, true))
        }
        serverTop.addView(serverHeading, LinearLayout.LayoutParams(0, -2, 1f))
        serverTop.addView(pill("CHANGE", cyan, Color.rgb(17, 54, 74)))
        serverCard.addView(serverTop)
        serverCard.addView(space(15))
        val selector = row().apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(15), dp(13), dp(13), dp(13))
            background = rounded(surface2, 16, line)
            isClickable = true
            isFocusable = true
        }
        selectedServerName = txt("Загрузка серверов…", 14, white, true)
        selector.addView(selectedServerName, LinearLayout.LayoutParams(0, -2, 1f))
        selector.addView(txt("⌄", 22, cyan, true))
        selector.setOnClickListener { showServerPicker() }
        serverCard.addView(selector)
        serverCard.addView(space(10))
        serverCard.addView(txt("Выберите доступную локацию для подключения", 10, muted))
        body.addView(serverCard)
        sectionViews.add(serverCard)
        body.addView(space(15))

        val sub = card(23)
        val subTop = row()
        val subHead = column().apply {
            addView(txt("ВАШ ALPHA PLAN", 9, muted, true, 0.17f))
            addView(txt("Подписка", 18, white, true))
        }
        subTop.addView(subHead, LinearLayout.LayoutParams(0, -2, 1f))
        subTop.addView(pill("ACTIVE PLAN", cyan, Color.rgb(17, 54, 74)))
        sub.addView(subTop)
        subscriptionInfo = txt("Загружаем данные подписки…", 13, white)
        subscriptionInfo?.setPadding(0, dp(15), 0, dp(14))
        sub.addView(subscriptionInfo)
        val usageHeader = row()
        usageHeader.addView(txt("ИСПОЛЬЗОВАНО ТРАФИКА", 8, muted, true, 0.13f), LinearLayout.LayoutParams(0, -2, 1f))
        usagePercent = txt("—", 10, cyan, true)
        usageHeader.addView(usagePercent)
        sub.addView(usageHeader)
        usageTrack = FrameLayout(this).apply {
            background = rounded(Color.rgb(29, 44, 61), 20)
            clipToOutline = true
        }
        usageFill = View(this).apply {
            background = GradientDrawable(
                GradientDrawable.Orientation.LEFT_RIGHT,
                intArrayOf(Color.rgb(54, 226, 218), Color.rgb(77, 151, 255))
            ).apply { cornerRadius = dp(8).toFloat() }
        }
        usageTrack?.addView(usageFill, FrameLayout.LayoutParams(0, dp(7), Gravity.START))
        sub.addView(usageTrack, matchHeight(7, 9))
        sub.addView(space(14))
        val subFooter = row()
        subFooter.addView(txt("Данные обновляются из вашей подписки", 9, muted), LinearLayout.LayoutParams(0, -2, 1f))
        refreshAction = txt("ОБНОВИТЬ ↻", 9, cyan, true, 0.07f).apply {
            isClickable = true
            setPadding(dp(8), dp(5), 0, dp(5))
        }
        subFooter.addView(refreshAction)
        refreshAction?.setOnClickListener { loadSubscription() }
        sub.addView(subFooter)
        errorView = txt("", 11, red).apply { setPadding(0, dp(6), 0, 0) }
        sub.addView(errorView)
        body.addView(sub)
        sectionViews.add(sub)
        body.addView(space(15))

        val account = card(23)
        val accountTop = row()
        accountTop.addView(iconTile("◉"), size(44, 44))
        val accountHeading = column().apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), 0, 0, 0)
            addView(txt("ПРОФИЛЬ", 9, muted, true, 0.16f))
            addView(txt("Ваш аккаунт", 17, white, true))
        }
        accountTop.addView(accountHeading)
        account.addView(accountTop)
        account.addView(space(10))
        account.addView(txt("Управление аккаунтом и подпиской доступно в личном кабинете AlphaVPN.", 11, muted))
        val logout = action("Выйти из аккаунта", false)
        account.addView(logout, matchHeight(50, 14))
        logout.setOnClickListener { logout() }
        body.addView(account)
        sectionViews.add(account)
        accountButton.setOnClickListener { scrollToSection(3) }
        body.addView(space(22))
        body.addView(centerTxt("ALPHAVPN  •  PRIVACY IS YOUR POWER", 8, muted, true))

        createBottomNav()
        render(AlphaVpnService.running, null)
        loadSubscription()
    }

    private fun createBottomNav() {
        navItems.clear()
        val nav = row().apply {
            gravity = Gravity.CENTER
            setPadding(dp(8), dp(7), dp(8), dp(7))
            background = rounded(Color.rgb(10, 17, 27), 22, line)
            elevation = dp(12).toFloat()
        }
        val entries = listOf(Triple("⌂", "Главная", 0), Triple("◎", "Серверы", 1),
            Triple("◇", "Подписка", 2), Triple("◉", "Профиль", 3))
        entries.forEachIndexed { index, entry ->
            val item = column().apply {
                gravity = Gravity.CENTER
                setPadding(dp(4), dp(5), dp(4), dp(5))
                background = if (index == 0) rounded(Color.rgb(18, 52, 72), 15) else null
                isClickable = true
                isFocusable = true
            }
            val glyph = centerTxt(entry.first, 19, if (index == 0) cyan else muted, true)
            val label = centerTxt(entry.second, 9, if (index == 0) white else muted, true)
            item.addView(glyph)
            item.addView(label)
            item.setOnClickListener {
                updateNav(index)
                scrollToSection(index)
            }
            navItems.add(glyph to label)
            nav.addView(item, LinearLayout.LayoutParams(0, -1, 1f).apply {
                setMargins(dp(3), 0, dp(3), 0)
            })
        }
        root.addView(nav, LinearLayout.LayoutParams(-1, dp(66)).apply {
            setMargins(dp(12), dp(5), dp(12), dp(9))
        })
    }

    private fun updateNav(active: Int) {
        navItems.forEachIndexed { i, pair ->
            pair.first.setTextColor(if (i == active) cyan else muted)
            pair.second.setTextColor(if (i == active) white else muted)
            (pair.first.parent as? View)?.background =
                if (i == active) rounded(Color.rgb(18, 52, 72), 15) else null
        }
    }

    private fun scrollToSection(index: Int) {
        val target = sectionViews.getOrNull(index) ?: return
        scroll?.post { scroll?.smoothScrollTo(0, target.top - dp(14)) }
    }

    private fun showServerPicker() {
        if (servers.isEmpty()) {
            errorView?.text = "Список серверов ещё не загружен"
            return
        }
        AlertDialog.Builder(this)
            .setTitle("Выберите локацию")
            .setItems(servers.map { it.name }.toTypedArray()) { _, which ->
                selectedServer = which
                prefs.edit().putInt("server", which).apply()
                updateSelectedServer()
            }
            .setNegativeButton("Отмена", null)
            .show()
    }

    private fun updateSelectedServer() {
        selectedServerName?.text = servers.getOrNull(selectedServer)?.name ?: "Выберите сервер"
    }

    private fun loadSubscription() {
        val token = prefs.getString("token", null) ?: return showLogin()
        subscriptionInfo?.text = "Синхронизируем подписку…"
        errorView?.text = ""
        refreshAction?.alpha = 0.45f
        io.execute {
            try {
                val url = Api.subscriptionUrl(token)
                val sub = Api.fetchSubscription(url, deviceHeaders())
                ui.post {
                    servers = sub.servers
                    if (selectedServer !in servers.indices) selectedServer = 0
                    prefs.edit().putInt("server", selectedServer).apply()
                    updateSelectedServer()
                    subscriptionInfo?.text = describe(sub)
                    val ratio = if (sub.totalBytes > 0) (sub.usedBytes.toDouble() / sub.totalBytes).coerceIn(0.0, 1.0) else 0.0
                    usagePercent?.text = if (sub.totalBytes > 0) "\${(ratio * 100).toInt()}%" else "∞"
                    usageTrack?.post {
                        val width = usageTrack?.width ?: 0
                        usageFill?.layoutParams = FrameLayout.LayoutParams(
                            (width * ratio).toInt().coerceAtLeast(if (ratio > 0) dp(4) else 0),
                            dp(7), Gravity.START
                        )
                    }
                    refreshAction?.alpha = 1f
                }
            } catch (ex: Exception) {
                ui.post {
                    if (ex.message == "SESSION") {
                        logout()
                        return@post
                    }
                    subscriptionInfo?.text = "Не удалось загрузить подписку"
                    errorView?.text = ex.message ?: "Проверьте интернет и повторите попытку"
                    refreshAction?.alpha = 1f
                }
            }
        }
    }

    private fun toggle() {
        if (AlphaVpnService.running) {
            startService(Intent(this, AlphaVpnService::class.java).setAction(AlphaVpnService.ACTION_STOP))
            return
        }
        val server = servers.getOrNull(selectedServer) ?: run {
            errorView?.text = "Сначала дождитесь загрузки серверов"
            return
        }
        pendingConfig = try {
            XrayConfig.build(server.link)
        } catch (ex: Exception) {
            errorView?.text = ex.message ?: "Ошибка конфигурации сервера"
            return
        }
        errorView?.text = ""
        val prep = VpnService.prepare(this)
        if (prep != null) {
            @Suppress("DEPRECATION")
            startActivityForResult(prep, REQ_VPN)
        } else startVpn()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_VPN) {
            if (resultCode == RESULT_OK) startVpn()
            else render(false, "Разрешение на VPN не предоставлено")
        }
    }

    private fun startVpn() {
        val cfg = pendingConfig ?: return
        statusView?.text = "Подключаемся…"
        connectAction?.isEnabled = false
        startService(Intent(this, AlphaVpnService::class.java)
            .setAction(AlphaVpnService.ACTION_START)
            .putExtra(AlphaVpnService.EXTRA_CONFIG, cfg))
    }

    private fun logout() {
        startService(Intent(this, AlphaVpnService::class.java).setAction(AlphaVpnService.ACTION_STOP))
        prefs.edit().clear().apply()
        servers = emptyList()
        showLogin()
    }

    private fun render(running: Boolean, error: String?) {
        statusView?.text = when {
            error != null -> "Не удалось\nподключиться"
            running -> "Вы под защитой"
            else -> "Ваш интернет\nне защищён"
        }
        statusView?.setTextColor(if (running) mint else white)
        statusPill?.text = if (running) "●  PROTECTED" else "●  DISCONNECTED"
        statusPill?.setTextColor(if (running) mint else muted)
        statusPill?.background = rounded(
            if (running) Color.rgb(13, 61, 54) else Color.rgb(34, 45, 61), 30)
        connectAction?.text = if (running) "ОТКЛЮЧИТЬ VPN" else "ПОДКЛЮЧИТЬ VPN"
        connectAction?.isEnabled = running || servers.isNotEmpty()
        if (error != null) errorView?.text = error
    }

    private fun deviceHeaders(): Map<String, String> {
        val id = Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"
        val hwid = MessageDigest.getInstance("SHA-256")
            .digest("alphavpn:$id".toByteArray())
            .joinToString("") { "%02x".format(it) }.take(32)
        return mapOf("x-hwid" to hwid, "x-device-os" to "Android",
            "x-ver-os" to Build.VERSION.RELEASE,
            "x-device-model" to Build.MODEL.filter { it.code in 32..126 }.ifEmpty { "Android" })
    }

    private fun describe(s: SubInfo): String {
        val gb = 1024.0 * 1024 * 1024
        val used = String.format(Locale.US, "%.1f", s.usedBytes / gb)
        val total = if (s.totalBytes > 0) String.format(Locale.US, "%.0f ГБ", s.totalBytes / gb) else "Безлимит"
        val until = if (s.expireEpoch > 0)
            SimpleDateFormat("dd.MM.yyyy", Locale.getDefault()).format(Date(s.expireEpoch * 1000))
        else "—"
        return "Израсходовано  $used ГБ из $total\nДействует до  $until\nДоступно серверов  \${s.servers.size}"
    }

    private fun clearUiRefs() {
        statusView = null
        statusPill = null
        connectAction = null
        selectedServerName = null
        subscriptionInfo = null
        usageFill = null
        usageTrack = null
        usagePercent = null
        errorView = null
        refreshAction = null
        navItems.clear()
        sectionViews.clear()
    }

    private fun logoMark(d: Int): View = TextView(this).apply {
        text = "A"
        textSize = d * 0.43f
        gravity = Gravity.CENTER
        typeface = Typeface.create("sans-serif-black", Typeface.BOLD)
        setTextColor(Color.rgb(5, 18, 29))
        background = GradientDrawable(GradientDrawable.Orientation.TL_BR,
            intArrayOf(cyan, blue)).apply { cornerRadius = dp((d * 0.29f).toInt()).toFloat() }
        elevation = dp(5).toFloat()
    }.also { it.layoutParams = size(d, d) }

    private fun iconTile(symbol: String) = TextView(this).apply {
        text = symbol
        textSize = 23f
        gravity = Gravity.CENTER
        typeface = Typeface.DEFAULT_BOLD
        setTextColor(cyan)
        background = rounded(surface3, 15, line)
    }

    private fun pill(value: String, color: Int, fill: Int) = TextView(this).apply {
        text = value
        textSize = 8f
        letterSpacing = 0.08f
        typeface = Typeface.create("sans-serif-bold", Typeface.BOLD)
        setTextColor(color)
        gravity = Gravity.CENTER
        setPadding(dp(10), dp(8), dp(10), dp(8))
        background = rounded(fill, 30)
    }

    private fun card(radius: Int = 22) = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(17), dp(17), dp(17), dp(17))
        background = rounded(surface, radius, line)
        elevation = dp(2).toFloat()
        layoutParams = LinearLayout.LayoutParams(-1, -2)
    }

    private fun txt(value: String, size: Int, color: Int, bold: Boolean = false, spacing: Float = 0f) =
        TextView(this).apply {
            text = value
            textSize = size.toFloat()
            setTextColor(color)
            typeface = Typeface.create("sans-serif", if (bold) Typeface.BOLD else Typeface.NORMAL)
            letterSpacing = spacing
            includeFontPadding = true
            setPadding(0, dp(2), 0, dp(2))
        }

    private fun centerTxt(value: String, size: Int, color: Int, bold: Boolean = false) =
        txt(value, size, color, bold).apply { gravity = Gravity.CENTER }

    private fun input(hintText: String, type: Int) = EditText(this).apply {
        hint = hintText
        inputType = type
        setSingleLine(true)
        setTextColor(white)
        setHintTextColor(muted)
        textSize = 14f
        setPadding(dp(15), 0, dp(15), 0)
        background = rounded(surface2, 15, line)
    }

    private fun action(label: String, primary: Boolean) = TextView(this).apply {
        text = label
        textSize = 13f
        typeface = Typeface.create("sans-serif-bold", Typeface.BOLD)
        gravity = Gravity.CENTER
        letterSpacing = if (primary) 0.02f else 0f
        setTextColor(if (primary) Color.rgb(4, 19, 30) else white)
        background = if (primary) GradientDrawable(
            GradientDrawable.Orientation.LEFT_RIGHT,
            intArrayOf(Color.rgb(101, 240, 233), Color.rgb(78, 159, 255))
        ).apply { cornerRadius = dp(17).toFloat() } else rounded(surface3, 15, line)
        isClickable = true
        isFocusable = true
        stateListAnimator = null
    }

    private fun rounded(color: Int, radius: Int, stroke: Int? = null) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
        if (stroke != null) setStroke(dp(1), stroke)
    }

    private fun oval(color: Int, stroke: Int, strokeDp: Int) = GradientDrawable().apply {
        shape = GradientDrawable.OVAL
        setColor(color)
        setStroke(dp(strokeDp), stroke)
    }

    private fun row() = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
    }

    private fun column() = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

    private fun space(height: Int) = View(this).apply {
        layoutParams = LinearLayout.LayoutParams(1, dp(height))
    }

    private fun size(w: Int, h: Int) = LinearLayout.LayoutParams(dp(w), dp(h))

    private fun matchHeight(h: Int, top: Int = 0) = LinearLayout.LayoutParams(-1, dp(h)).apply {
        if (top > 0) topMargin = dp(top)
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    companion object { private const val REQ_VPN = 1 }
}
