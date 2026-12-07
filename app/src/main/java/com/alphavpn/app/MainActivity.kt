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
    private var infoView: TextView? = null
    private var errorView: TextView? = null
    private var spinner: Spinner? = null
    private var connectBtn: Button? = null
    private var refreshBtn: Button? = null

    private val bg = Color.rgb(7, 11, 18)
    private val panel = Color.rgb(15, 23, 35)
    private val panel2 = Color.rgb(20, 31, 46)
    private val accent = Color.rgb(0, 205, 255)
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
        root.addView(scroll, ViewGroup.LayoutParams(-1, -1))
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
        val body = screen()

        val top = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val brand = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        brand.addView(text("ALPHA VPN", 19, white, true, letterSpacing = 0.08f))
        brand.addView(text("SECURE CONNECTION", 10, dim, true, letterSpacing = 0.16f))
        top.addView(brand, LinearLayout.LayoutParams(0, -2, 1f))
        val badge = text("●  PROTECTED", 10, green, true).apply {
            background = shape(Color.rgb(13, 54, 51), 30)
            setPadding(dp(12), dp(9), dp(12), dp(9))
        }
        top.addView(badge)
        body.addView(top)
        body.addView(space(26))

        val hero = card(panel2, 26)
        hero.addView(text("ВАША ПРИВАТНОСТЬ", 11, accent, true, letterSpacing = 0.16f))
        statusView = text("Не подключено", 24, white, true)
        hero.addView(space(8))
        hero.addView(statusView)
        hero.addView(text("Ваш трафик будет проходить через защищённый туннель", 13, dim))
        hero.addView(space(24))

        val orb = TextView(this).apply {
            text = "⏻"
            textSize = 42f
            gravity = Gravity.CENTER
            setTextColor(bg)
            typeface = Typeface.DEFAULT_BOLD
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(accent, green)
            ).apply { shape = GradientDrawable.OVAL }
            elevation = dp(8).toFloat()
        }
        hero.addView(orb, LinearLayout.LayoutParams(dp(104), dp(104)).apply {
            gravity = Gravity.CENTER_HORIZONTAL
        })
        connectBtn = button("Подключить VPN", primary = true)
        hero.addView(connectBtn)
        connectBtn?.setOnClickListener { toggle() }
        hero.addView(space(4))
        hero.addView(text("Шифрование и маршрутизация обеспечиваются Xray", 11, dim).apply {
            gravity = Gravity.CENTER
        })
        body.addView(hero)
        body.addView(space(18))

        val serverCard = card()
        serverCard.addView(text("ЛОКАЦИЯ", 11, accent, true, letterSpacing = 0.15f))
        serverCard.addView(space(5))
        serverCard.addView(text("Выберите сервер", 18, white, true))
        spinner = Spinner(this).apply {
            background = shape(panel2, 14)
            setPadding(dp(12), dp(4), dp(12), dp(4))
        }
        serverCard.addView(spinner, LinearLayout.LayoutParams(-1, dp(54)).apply { topMargin = dp(12) })
        body.addView(serverCard)
        body.addView(space(18))

        val subCard = card()
        subCard.addView(text("ВАША ПОДПИСКА", 11, accent, true, letterSpacing = 0.15f))
        infoView = text("Загрузка данных подписки…", 15, white, true)
        subCard.addView(space(8))
        subCard.addView(infoView)
        errorView = text("", 13, danger)
        subCard.addView(errorView)
        refreshBtn = button("Обновить подписку", primary = false)
        subCard.addView(refreshBtn)
        refreshBtn?.setOnClickListener { loadSubscription() }
        body.addView(subCard)
        body.addView(space(18))

        val account = card()
        account.addView(text("АККАУНТ", 11, accent, true, letterSpacing = 0.15f))
        account.addView(text("Управление подпиской и устройствами", 16, white, true))
        account.addView(text("Оплата, продление и удаление устройств доступны в личном кабинете на сайте.", 13, dim))
        val logout = button("Выйти из аккаунта", primary = false)
        account.addView(logout)
        logout.setOnClickListener { logout() }
        body.addView(account)
        body.addView(space(22))
        body.addView(text("ALPHAVPN  •  PRIVATE BY DESIGN", 10, dim, true, letterSpacing = 0.12f))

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
        statusView?.text = if (running) "Защищённое соединение активно" else "Не подключено"
        statusView?.setTextColor(if (running) green else white)
        connectBtn?.text = if (running) "Отключить VPN" else "Подключить VPN"
        connectBtn?.isEnabled = running || servers.isNotEmpty()
        if (error != null) {
            errorView?.text = error
            statusView?.text = "Не удалось подключиться"
        }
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

