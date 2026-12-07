package com.alphavpn.app

import android.app.Activity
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
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Spinner
import android.widget.TextView
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

/**
 * AlphaVPN refreshed native UI. No external UI dependency is required.
 * The VPN and backend operations remain behind the existing Api/Xray adapters.
 */
class MainActivity : Activity() {

    private val ui = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private lateinit var prefs: SharedPreferences
    private lateinit var root: LinearLayout

    private var servers: List<Server> = emptyList()
    private var pendingConfig: String? = null

    private var statusView: TextView? = null
    private var connectionBadge: TextView? = null
    private var infoView: TextView? = null
    private var errorView: TextView? = null
    private var spinner: Spinner? = null
    private var connectBtn: Button? = null
    private var refreshBtn: Button? = null
    private var usageFill: View? = null

    private val bg = Color.rgb(7, 11, 18)
    private val panel = Color.rgb(13, 20, 31)
    private val panel2 = Color.rgb(18, 29, 43)
    private val accent = Color.rgb(70, 224, 239)
    private val green = Color.rgb(43, 226, 164)
    private val white = Color.rgb(241, 247, 255)
    private val dim = Color.rgb(139, 158, 181)
    private val danger = Color.rgb(255, 91, 112)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        prefs = getSharedPreferences("alphavpn", Context.MODE_PRIVATE)
        window.statusBarColor = bg
        window.navigationBarColor = bg
        if (Build.VERSION.SDK_INT >= 29) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(bg)
        }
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

    private fun screen(): LinearLayout {
        root.removeAllViews()
        val scroll = ScrollView(this).apply {
            isFillViewport = true
            clipToPadding = false
            isVerticalScrollBarEnabled = false
        }
        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(22), dp(28), dp(22), dp(30))
        }
        scroll.addView(body)
        root.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1f))
        return body
    }

    private fun showLogin() {
        statusView = null
        connectBtn = null
        spinner = null
        infoView = null
        val body = screen()

        body.addView(space(22))
        val logo = TextView(this).apply {
            text = "A"
            textSize = 34f
            gravity = Gravity.CENTER
            typeface = Typeface.create("sans-serif-black", Typeface.BOLD)
            setTextColor(bg)
            background = shape(accent, 22)
        }
        body.addView(logo, LinearLayout.LayoutParams(dp(66), dp(66)))
        body.addView(space(24))
        body.addView(text("ALPHA VPN", 13, accent, true, letterSpacing = 0.22f))
        body.addView(text("Интернет без границ.", 30, white, true))
        body.addView(text("Защищённое соединение в одно касание.", 15, dim))
        body.addView(space(30))

        val loginCard = card()
        loginCard.addView(text("Добро пожаловать", 21, white, true))
        loginCard.addView(text("Войдите с данными аккаунта AlphaVPN", 13, dim))
        val email = field("Email", InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS)
        val pass = field("Пароль", InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD)
        loginCard.addView(email)
        loginCard.addView(pass)
        val err = text("", 13, danger)
        errorView = err
        loginCard.addView(err)
        val btn = button("Войти в аккаунт", primary = true)
        loginCard.addView(btn)
        btn.setOnClickListener {
            val e = email.text.toString().trim()
            val p = pass.text.toString()
            if (e.isEmpty() || p.isEmpty()) {
                err.text = "Введите email и пароль"
                return@setOnClickListener
            }
            btn.isEnabled = false
            btn.text = "Проверяем данные…"
            err.text = ""
            io.execute {
                try {
                    val token = Api.login(e, p)
                    prefs.edit().putString("token", token).apply()
                    ui.post { showMain() }
                } catch (ex: Exception) {
                    ui.post {
                        err.text = ex.message ?: "Не удалось войти"
                        btn.isEnabled = true
                        btn.text = "Войти в аккаунт"
                    }
                }
            }
        }
        body.addView(loginCard)
        body.addView(space(18))
        body.addView(text("ALPHAVPN  •  PRIVATE NETWORK", 11, dim, true, letterSpacing = 0.12f))
    }

    private fun showMain() {
        statusView = null
        infoView = null
        errorView = null
        spinner = null
        connectBtn = null
        connectionBadge = null
        val body = screen()
        val contentScroll = root.getChildAt(0) as ScrollView

        val top = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(2), dp(2), dp(2), dp(2))
        }
        val logo = TextView(this).apply {
            text = "A"
            textSize = 23f
            gravity = Gravity.CENTER
            typeface = Typeface.create("sans-serif-black", Typeface.BOLD)
            setTextColor(bg)
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(accent, Color.rgb(103, 116, 255))
            ).apply { shape = GradientDrawable.RECTANGLE; cornerRadius = dp(15).toFloat() }
        }
        top.addView(logo, LinearLayout.LayoutParams(dp(48), dp(48)))
        val brand = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), 0, 0, 0)
        }
        brand.addView(text("ALPHA VPN", 19, white, true, letterSpacing = 0.06f))
        brand.addView(text("YOUR PRIVATE INTERNET", 9, dim, true, letterSpacing = 0.15f))
        top.addView(brand, LinearLayout.LayoutParams(0, -2, 1f))
        val profile = TextView(this).apply {
            text = "⌘"
            textSize = 22f
            gravity = Gravity.CENTER
            setTextColor(white)
            background = shape(panel2, 16)
        }
        top.addView(profile, LinearLayout.LayoutParams(dp(46), dp(46)))
        profile.setOnClickListener { contentScroll.smoothScrollTo(0, account.top) }
        body.addView(top)
        body.addView(space(24))

        val hero = card(panel2, 30)
        hero.background = GradientDrawable(
            GradientDrawable.Orientation.TL_BR,
            intArrayOf(Color.rgb(20, 43, 66), Color.rgb(12, 21, 36), Color.rgb(20, 28, 54))
        ).apply {
            cornerRadius = dp(30).toFloat()
            setStroke(dp(1), Color.rgb(38, 67, 91))
        }
        val heroTop = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val eyebrow = text("PRIVATE CONNECTION", 10, accent, true, letterSpacing = 0.16f)
        heroTop.addView(eyebrow, LinearLayout.LayoutParams(0, -2, 1f))
        connectionBadge = text("●  OFF", 10, dim, true).apply {
            background = shape(Color.rgb(34, 43, 57), 30)
            setPadding(dp(11), dp(8), dp(11), dp(8))
        }
        heroTop.addView(connectionBadge)
        hero.addView(heroTop)
        hero.addView(space(18))

        statusView = text("Ваш интернет не защищён", 23, white, true).apply {
            gravity = Gravity.CENTER
        }
        hero.addView(statusView)
        hero.addView(text("Подключитесь, чтобы защитить интернет-трафик", 12, dim).apply {
            gravity = Gravity.CENTER
        })
        hero.addView(space(22))

        val orbWrap = LinearLayout(this).apply {
            gravity = Gravity.CENTER
            setPadding(dp(10), dp(10), dp(10), dp(10))
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.rgb(20, 61, 83))
                setStroke(dp(1), Color.rgb(39, 117, 145))
            }
        }
        val orb = TextView(this).apply {
            text = "⏻"
            textSize = 42f
            gravity = Gravity.CENTER
            setTextColor(Color.rgb(5, 20, 31))
            typeface = Typeface.DEFAULT_BOLD
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.rgb(73, 226, 238), Color.rgb(34, 171, 224), Color.rgb(112, 132, 255))
            ).apply { shape = GradientDrawable.OVAL }
            elevation = dp(10).toFloat()
        }
        orbWrap.addView(orb, LinearLayout.LayoutParams(dp(112), dp(112)))
        orbWrap.isClickable = true
        orbWrap.isFocusable = true
        orbWrap.setOnClickListener { toggle() }
        orb.isClickable = true
        orb.setOnClickListener { toggle() }
        hero.addView(orbWrap, LinearLayout.LayoutParams(-1, -2))
        hero.addView(space(18))

        connectBtn = button("Подключить VPN", primary = true).apply {
            textSize = 16f
            background = GradientDrawable(
                GradientDrawable.Orientation.LEFT_RIGHT,
                intArrayOf(Color.rgb(65, 220, 232), Color.rgb(76, 158, 255))
            ).apply { cornerRadius = dp(17).toFloat() }
        }
        hero.addView(connectBtn)
        connectBtn?.setOnClickListener { toggle() }
        hero.addView(text("Защита на базе Xray • Одно касание", 10, dim).apply {
            gravity = Gravity.CENTER
            setPadding(0, dp(11), 0, 0)
        })
        body.addView(hero)
        body.addView(space(20))

        val serverCard = card(panel, 24)
        val serverHeader = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val serverIcon = TextView(this).apply {
            text = "◎"
            textSize = 24f
            gravity = Gravity.CENTER
            setTextColor(accent)
            background = shape(panel2, 14)
        }
        serverHeader.addView(serverIcon, LinearLayout.LayoutParams(dp(46), dp(46)))
        val serverTitle = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), 0, 0, 0)
        }
        serverTitle.addView(text("ЛОКАЦИЯ", 9, dim, true, letterSpacing = 0.15f))
        serverTitle.addView(text("Выберите сервер", 17, white, true))
        serverHeader.addView(serverTitle, LinearLayout.LayoutParams(0, -2, 1f))
        serverCard.addView(serverHeader)
        spinner = Spinner(this).apply {
            background = shape(panel2, 15)
            setPadding(dp(12), dp(4), dp(12), dp(4))
        }
        serverCard.addView(spinner, LinearLayout.LayoutParams(-1, dp(56)).apply {
            topMargin = dp(16)
        })
        serverCard.addView(text("Выбранная локация будет использоваться при следующем подключении", 11, dim).apply {
            setPadding(0, dp(9), 0, 0)
        })
        body.addView(serverCard)
        body.addView(space(16))

        val subCard = card(panel, 24)
        val subHeader = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val subTitle = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        subTitle.addView(text("ВАШ ТАРИФ", 9, dim, true, letterSpacing = 0.15f))
        subTitle.addView(text("Подписка AlphaVPN", 17, white, true))
        subHeader.addView(subTitle, LinearLayout.LayoutParams(0, -2, 1f))
        val subMark = text("PRO", 10, accent, true).apply {
            background = shape(Color.rgb(18, 53, 76), 9)
            setPadding(dp(10), dp(6), dp(10), dp(6))
        }
        subHeader.addView(subMark)
        subCard.addView(subHeader)
        infoView = text("Загружаем данные подписки…", 14, white, true).apply {
            setPadding(0, dp(14), 0, dp(8))
        }
        subCard.addView(infoView)
        subCard.addView(text("ИСПОЛЬЗОВАНИЕ ТРАФИКА", 9, dim, true, letterSpacing = 0.13f))
        val usageTrack = android.widget.FrameLayout(this).apply {
            background = shape(Color.rgb(31, 45, 62), 20)
            clipToOutline = true
        }
        usageFill = View(this).apply {
            background = GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT,
                intArrayOf(Color.rgb(43, 220, 220), Color.rgb(69, 143, 255))).apply {
                cornerRadius = dp(20).toFloat()
            }
        }
        usageTrack.addView(usageFill, android.widget.FrameLayout.LayoutParams(0, dp(7), Gravity.START))
        subCard.addView(usageTrack, LinearLayout.LayoutParams(-1, dp(7)).apply { topMargin = dp(9) })
        subCard.addView(text("Статистика обновляется из вашей подписки", 10, dim).apply {
            setPadding(0, dp(8), 0, 0)
        })
        errorView = text("", 12, danger).apply { setPadding(0, dp(4), 0, 0) }
        subCard.addView(errorView)
        refreshBtn = button("Обновить данные", primary = false)
        subCard.addView(refreshBtn)
        refreshBtn?.setOnClickListener { loadSubscription() }
        body.addView(subCard)
        body.addView(space(16))

        val account = card(panel, 24)
        account.addView(text("АККАУНТ", 9, dim, true, letterSpacing = 0.15f))
        account.addView(space(5))
        account.addView(text("Всё под контролем", 18, white, true))
        account.addView(text("Управление оплатой, подпиской и устройствами доступно в личном кабинете.", 12, dim))
        val logout = button("Выйти из аккаунта", primary = false)
        account.addView(logout)
        logout.setOnClickListener { logout() }
        body.addView(account)
        body.addView(space(22))
        body.addView(text("ALPHAVPN  •  PRIVACY IS YOUR POWER", 9, dim, true, letterSpacing = 0.12f).apply {
            gravity = Gravity.CENTER
        })

        val nav = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(dp(8), dp(7), dp(8), dp(7))
            background = GradientDrawable().apply {
                setColor(Color.rgb(12, 19, 30))
                setStroke(dp(1), Color.rgb(30, 47, 66))
            }
        }
        fun addNav(icon: String, label: String, target: View, selected: Boolean = false) {
            val item = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                background = if (selected) shape(Color.rgb(17, 48, 67), 15) else null
                setPadding(dp(3), dp(5), dp(3), dp(5))
                isClickable = true
                isFocusable = true
                setOnClickListener { contentScroll.smoothScrollTo(0, target.top) }
            }
            item.addView(TextView(this).apply {
                text = icon
                textSize = 19f
                gravity = Gravity.CENTER
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(if (selected) accent else dim)
            })
            item.addView(TextView(this).apply {
                text = label
                textSize = 10f
                gravity = Gravity.CENTER
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                setTextColor(if (selected) white else dim)
                setPadding(0, dp(2), 0, 0)
            })
            nav.addView(item, LinearLayout.LayoutParams(0, -1, 1f).apply {
                setMargins(dp(3), 0, dp(3), 0)
            })
        }
        addNav("⌂", "Главная", top, true)
        addNav("◎", "Серверы", serverCard)
        addNav("◇", "Подписка", subCard)
        addNav("◉", "Профиль", account)
        root.addView(nav, LinearLayout.LayoutParams(-1, dp(76)).apply { setMargins(dp(10), 0, dp(10), dp(8)) })

        render(AlphaVpnService.running, null)
        loadSubscription()
    }

    private fun loadSubscription() {
        val token = prefs.getString("token", null) ?: return showLogin()
        infoView?.text = "Загружаем данные подписки…"
        errorView?.text = ""
        connectBtn?.isEnabled = false
        refreshBtn?.isEnabled = false
        io.execute {
            try {
                val url = Api.subscriptionUrl(token)
                val sub = Api.fetchSubscription(url, deviceHeaders())
                ui.post {
                    servers = sub.servers
                    spinner?.adapter = ArrayAdapter(
                        this,
                        android.R.layout.simple_spinner_dropdown_item,
                        servers.map { it.name }
                    )
                    val saved = prefs.getInt("server", 0)
                    if (saved in servers.indices) spinner?.setSelection(saved)
                    infoView?.text = describe(sub)
                    val ratio = if (sub.totalBytes > 0) (sub.usedBytes.toDouble() / sub.totalBytes).coerceIn(0.0, 1.0) else 0.0
                    usageFill?.post {
                        val track = usageFill?.parent as? android.widget.FrameLayout
                        val width = track?.width ?: 0
                        usageFill?.layoutParams = android.widget.FrameLayout.LayoutParams((width * ratio).toInt().coerceAtLeast(if (ratio > 0) dp(4) else 0), dp(7), Gravity.START)
                    }
                    connectBtn?.isEnabled = servers.isNotEmpty()
                    refreshBtn?.isEnabled = true
                }
            } catch (ex: Exception) {
                ui.post {
                    if (ex.message == "SESSION") {
                        logout()
                        return@post
                    }
                    infoView?.text = "Не удалось загрузить подписку"
                    errorView?.text = ex.message ?: "Проверьте интернет и повторите попытку"
                    connectBtn?.isEnabled = false
                    refreshBtn?.isEnabled = true
                }
            }
        }
    }

    private fun toggle() {
        if (AlphaVpnService.running) {
            startService(Intent(this, AlphaVpnService::class.java).setAction(AlphaVpnService.ACTION_STOP))
            return
        }
        val idx = spinner?.selectedItemPosition ?: 0
        val server = servers.getOrNull(idx) ?: return
        prefs.edit().putInt("server", idx).apply()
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
        } else {
            startVpn()
        }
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
        connectBtn?.isEnabled = false
        startService(
            Intent(this, AlphaVpnService::class.java)
                .setAction(AlphaVpnService.ACTION_START)
                .putExtra(AlphaVpnService.EXTRA_CONFIG, cfg)
        )
    }

    private fun logout() {
        startService(Intent(this, AlphaVpnService::class.java).setAction(AlphaVpnService.ACTION_STOP))
        prefs.edit().clear().apply()
        servers = emptyList()
        showLogin()
    }

    private fun render(running: Boolean, error: String?) {
        statusView?.text = when {
            error != null -> "Не удалось подключиться"
            running -> "Вы под защитой"
            else -> "Ваш интернет не защищён"
        }
        statusView?.setTextColor(if (running) green else white)
        connectionBadge?.text = if (running) "●  ON" else "●  OFF"
        connectionBadge?.setTextColor(if (running) green else dim)
        connectionBadge?.background = shape(
            if (running) Color.rgb(13, 61, 54) else Color.rgb(34, 43, 57), 30
        )
        connectBtn?.text = if (running) "Отключить VPN" else "Подключить VPN"
        connectBtn?.isEnabled = running || servers.isNotEmpty()
        if (error != null) errorView?.text = error
    }

    private fun deviceHeaders(): Map<String, String> {
        val id = Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"
        val hwid = MessageDigest.getInstance("SHA-256")
            .digest("alphavpn:$id".toByteArray())
            .joinToString("") { "%02x".format(it) }.take(32)
        return mapOf(
            "x-hwid" to hwid,
            "x-device-os" to "Android",
            "x-ver-os" to Build.VERSION.RELEASE,
            "x-device-model" to Build.MODEL.filter { it.code in 32..126 }.ifEmpty { "Android" }
        )
    }

    private fun describe(s: SubInfo): String {
        val gb = 1024.0 * 1024 * 1024
        val used = String.format(Locale.US, "%.1f", s.usedBytes / gb)
        val total = if (s.totalBytes > 0) String.format(Locale.US, "%.0f ГБ", s.totalBytes / gb) else "Безлимит"
        val until = if (s.expireEpoch > 0)
            SimpleDateFormat("dd.MM.yyyy", Locale.getDefault()).format(Date(s.expireEpoch * 1000))
        else "—"
        return "Трафик: $used ГБ из $total\nДействует до: $until\nДоступных серверов: ${s.servers.size}"
    }

    private fun card(color: Int = panel, radius: Int = 22) = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(18), dp(18), dp(18), dp(18))
        background = shape(color, radius)
        elevation = dp(2).toFloat()
        layoutParams = LinearLayout.LayoutParams(-1, -2)
    }

    private fun text(
        value: String,
        size: Int,
        color: Int,
        bold: Boolean = false,
        letterSpacing: Float = 0f
    ) = TextView(this).apply {
        text = value
        textSize = size.toFloat()
        setTextColor(color)
        typeface = Typeface.create("sans-serif", if (bold) Typeface.BOLD else Typeface.NORMAL)
        this.letterSpacing = letterSpacing
        setPadding(0, dp(3), 0, dp(3))
    }

    private fun field(hint: String, type: Int) = EditText(this).apply {
        this.hint = hint
        inputType = type
        setSingleLine(true)
        setTextColor(white)
        setHintTextColor(dim)
        textSize = 15f
        setPadding(dp(15), 0, dp(15), 0)
        background = shape(panel2, 14)
        layoutParams = LinearLayout.LayoutParams(-1, dp(54)).apply { topMargin = dp(12) }
    }

    private fun button(label: String, primary: Boolean) = Button(this).apply {
        text = label
        isAllCaps = false
        textSize = 15f
        typeface = Typeface.DEFAULT_BOLD
        gravity = Gravity.CENTER
        setTextColor(if (primary) bg else white)
        background = shape(if (primary) accent else panel2, 15)
        minHeight = dp(52)
        stateListAnimator = null
        layoutParams = LinearLayout.LayoutParams(-1, dp(54)).apply { topMargin = dp(14) }
    }

    private fun shape(color: Int, radius: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
        if (color == panel || color == panel2) {
            setStroke(dp(1), Color.rgb(34, 49, 68))
        }
    }

    private fun space(height: Int) = View(this).apply {
        layoutParams = LinearLayout.LayoutParams(1, dp(height))
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    companion object {
        private const val REQ_VPN = 1
    }
}

