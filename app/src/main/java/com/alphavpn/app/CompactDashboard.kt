package com.alphavpn.app

import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import java.util.Locale

private val CBg=Color(0xFF050A12)
private val CPanel=Color(0xFF0D1725)
private val CPanel2=Color(0xFF142438)
private val CEdge=Color(0xFF263D55)
private val CCyan=Color(0xFF5DE7E2)
private val CBlue=Color(0xFF648DFF)
private val CGreen=Color(0xFF59E3B1)
private val CText=Color(0xFFF2F7FF)
private val CMuted=Color(0xFF8DA2B9)
private val accentOptions=listOf(CCyan,Color(0xFFB69AFF),Color(0xFFFF8FA8),Color(0xFF70E0A1))

@Composable
internal fun CompactDashboard(
    servers:List<Server>, selectedServer:Int, connected:Boolean, busy:Boolean,
    loadingAccess:Boolean, error:String?, accessDescription:String, usageRatio:Float, usageLabel:String,
    networkLatency:Long?, checkingNetwork:Boolean, onCheckNetwork:()->Unit, onRefresh:()->Unit,
    onSelectServer:(Int)->Unit, onToggle:()->Unit, onLogout:()->Unit, isGuest:Boolean,
    onLogin:(String,String)->Unit
) {
    val context= LocalContext.current
    val prefs= remember { context.getSharedPreferences("alphavpn_ui", android.content.Context.MODE_PRIVATE) }
    var page by remember { mutableIntStateOf(0) }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var loginOpen by remember { mutableStateOf(false) }
    var accentIndex by remember { mutableIntStateOf(prefs.getInt("accent",0).coerceIn(0,accentOptions.lastIndex)) }
    var favorites by remember { mutableStateOf(prefs.getStringSet("favorite_servers", emptySet())?.toSet() ?: emptySet()) }
    var favoritesOnly by remember { mutableStateOf(false) }
    var serverQuery by remember { mutableStateOf("") }
    var seconds by remember { mutableLongStateOf(0L) }
    val accent=accentOptions[accentIndex]
    LaunchedEffect(connected) {
        if(!connected) seconds=0L else {
            val start=System.currentTimeMillis()
            while(true) { seconds=(System.currentTimeMillis()-start)/1000L; delay(1000L) }
        }
    }
    val clock=String.format(Locale.US,"%02d:%02d:%02d",seconds/3600,(seconds%3600)/60,seconds%60)
    MaterialTheme(colorScheme=darkColorScheme(primary=accent,background=CBg,surface=CPanel,onSurface=CText)) {
        Scaffold(
            modifier=Modifier.fillMaxSize(),containerColor=CBg,
            bottomBar={
                NavigationBar(containerColor=Color(0xFF09121E),tonalElevation=0.dp,modifier=Modifier.height(66.dp)) {
                    val labels=listOf("Главная","Серверы","Доступ","Профиль","Ещё")
                    val icons=listOf(Icons.Rounded.Home,Icons.Rounded.Public,Icons.Rounded.Shield,Icons.Rounded.Person,Icons.Rounded.Tune)
                    labels.forEachIndexed { i,label ->
                        NavigationBarItem(selected=page==i,onClick={page=i},icon={Icon(icons[i],null,Modifier.size(19.dp))},label={Text(label,fontSize=9.sp,maxLines=1)},colors=NavigationBarItemDefaults.colors(selectedIconColor=accent,selectedTextColor=accent,indicatorColor=accent.copy(alpha=.13f),unselectedIconColor=CMuted,unselectedTextColor=CMuted))
                    }
                }
            }
        ) { inset ->
            BoxWithConstraints(Modifier.fillMaxSize().padding(inset)) {
                val compact=maxHeight<680.dp
                val side=if(compact) 13.dp else 17.dp
                Column(Modifier.fillMaxSize().padding(horizontal=side,vertical=if(compact) 6.dp else 10.dp),verticalArrangement=Arrangement.spacedBy(if(compact) 6.dp else 9.dp)) {
                    // New brand lockup: symbol + split wordmark instead of the old plain ALPHA VPN heading.
                    Row(verticalAlignment=Alignment.CenterVertically) {
                        Box(Modifier.size(if(compact) 36.dp else 40.dp).clip(RoundedCornerShape(13.dp)).background(Brush.linearGradient(listOf(accent,CBlue))),contentAlignment=Alignment.Center) {
                            Text("α",color=Color(0xFF06131C),fontSize=29.sp,fontWeight=FontWeight.Black)
                        }
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f),verticalArrangement=Arrangement.Center) {
                            Row(verticalAlignment=Alignment.Bottom) {
                                Text("ALPHA",color=CText,fontWeight=FontWeight.Black,fontSize=17.sp,letterSpacing=2.sp)
                                Spacer(Modifier.width(5.dp))
                                Text(" / ",color=accent,fontWeight=FontWeight.Light,fontSize=14.sp)
                                Text("NETWORK",color=accent,fontWeight=FontWeight.Bold,fontSize=10.sp,letterSpacing=1.5.sp)
                            }
                            Text("PRIVATE CONNECTION SYSTEM",color=CMuted,fontSize=7.sp,letterSpacing=1.6.sp,fontWeight=FontWeight.Bold)
                        }
                        Surface(color=if(connected) Color(0xFF10372F) else CPanel2,shape=CircleShape,border=BorderStroke(1.dp,if(connected) CGreen.copy(alpha=.35f) else CEdge)) {
                            Text(if(connected) "● SECURE" else "● READY",color=if(connected) CGreen else CMuted,fontSize=8.sp,fontWeight=FontWeight.Bold,modifier=Modifier.padding(horizontal=9.dp,vertical=6.dp))
                        }
                    }
                    when(page) {
                        0 -> {
                            // One single, clearly visible VPN action. The visual core is deliberately not clickable.
                            Column(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(25.dp)).background(Brush.linearGradient(listOf(Color(0xFF12364B),Color(0xFF101A31),Color(0xFF1B1740)))).border(1.dp,accent.copy(alpha=.32f),RoundedCornerShape(25.dp)).padding(horizontal=14.dp,vertical=if(compact) 9.dp else 13.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.Center) {
                                Text(if(connected) "ЗАЩИЩЁННОЕ СОЕДИНЕНИЕ" else "ТВОЯ СЕТЬ. ТВОИ ПРАВИЛА.",color=if(connected) CGreen else accent,fontSize=9.sp,letterSpacing=1.5.sp,fontWeight=FontWeight.Bold)
                                Spacer(Modifier.height(if(compact) 7.dp else 10.dp))
                                val pulse by rememberInfiniteTransition(label="pulse").animateFloat(initialValue=.96f,targetValue=1.03f,animationSpec=infiniteRepeatable(tween(1700),RepeatMode.Reverse),label="scale")
                                Box(Modifier.size(if(compact) 106.dp else 128.dp).scale(if(connected) pulse else 1f).clip(CircleShape).background(Brush.radialGradient(listOf(accent.copy(alpha=.28f),CPanel2,CBg))).border(1.dp,accent.copy(alpha=.6f),CircleShape).padding(10.dp).clip(CircleShape).background(Brush.linearGradient(listOf(accent,CBlue))),contentAlignment=Alignment.Center) {
                                    Icon(if(connected) Icons.Rounded.Shield else Icons.Rounded.Fingerprint,null,tint=Color(0xFF061622),modifier=Modifier.size(if(compact) 43.dp else 50.dp))
                                }
                                Spacer(Modifier.height(8.dp))
                                Text(if(busy) "Подключаем…" else if(connected) "Вы под защитой" else "Защити соединение",color=CText,fontSize=if(compact) 19.sp else 22.sp,fontWeight=FontWeight.ExtraBold)
                                Text(if(connected) "Зашифрованный туннель активен" else "Приватность начинается с одного касания",color=CMuted,fontSize=10.sp,maxLines=1)
                                if(connected) {
                                    Spacer(Modifier.height(6.dp))
                                    Surface(color=Color(0xFF10372F),shape=CircleShape){Text("● СЕАНС  $clock",color=CGreen,fontSize=9.sp,modifier=Modifier.padding(horizontal=11.dp,vertical=5.dp),fontWeight=FontWeight.Bold)}
                                }
                                Spacer(Modifier.height(if(compact) 9.dp else 12.dp))
                                Button(onClick=onToggle,enabled=!busy,modifier=Modifier.fillMaxWidth().height(if(compact) 44.dp else 49.dp),shape=RoundedCornerShape(15.dp),colors=ButtonDefaults.buttonColors(containerColor=accent,contentColor=Color(0xFF061622))) {
                                    if(busy) CircularProgressIndicator(Modifier.size(17.dp),color=Color(0xFF061622),strokeWidth=2.dp) else Icon(if(connected) Icons.Rounded.PowerSettingsNew else Icons.Rounded.Lock,null)
                                    Spacer(Modifier.width(8.dp)); Text(if(connected) "ОТКЛЮЧИТЬ VPN" else "ПОДКЛЮЧИТЬ VPN",fontWeight=FontWeight.Black,letterSpacing=.6.sp)
                                }
                            }
                            Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                                MetricCard(Modifier.weight(1f),"ЛОКАЦИЯ",servers.getOrNull(selectedServer)?.name ?: "Не выбрана",Icons.Rounded.Public,accent){page=1}
                                MetricCard(Modifier.weight(1f),"PING API",networkLatency?.let{it.toString()+" мс"} ?: if(checkingNetwork) "Проверка…" else "Проверить",Icons.Rounded.Speed,CGreen){onCheckNetwork()}
                            }
                            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(CPanel).border(1.dp,CEdge,RoundedCornerShape(16.dp)).padding(horizontal=11.dp,vertical=9.dp)) {
                                Row(horizontalArrangement=Arrangement.spacedBy(10.dp),verticalAlignment=Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f)) {
                                        Text("ТРАФИК",color=CMuted,fontSize=8.sp,letterSpacing=1.sp,fontWeight=FontWeight.Bold)
                                        Text(usageLabel,color=accent,fontWeight=FontWeight.ExtraBold,fontSize=15.sp,maxLines=1)
                                    }
                                    Box(Modifier.width(1.dp).height(31.dp).background(CEdge))
                                    Column(Modifier.weight(2.2f)) {
                                        Text("ПОДПИСКА",color=CMuted,fontSize=8.sp,letterSpacing=1.sp,fontWeight=FontWeight.Bold)
                                        Text(accessDescription,color=CText,fontSize=9.sp,lineHeight=12.sp,maxLines=2,overflow=TextOverflow.Ellipsis)
                                    }
                                }
                                Spacer(Modifier.height(7.dp))
                                LinearProgressIndicator(progress=usageRatio.coerceIn(0f,1f),modifier=Modifier.fillMaxWidth().height(4.dp).clip(CircleShape),color=accent,trackColor=CPanel2)
                            }
                        }
                        1 -> {
                            Row(verticalAlignment=Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)){Text("СЕРВЕРНАЯ СЕТЬ",color=CText,fontSize=17.sp,fontWeight=FontWeight.ExtraBold);Text("${servers.size} точек подключения",color=CMuted,fontSize=10.sp)}
                                TextButton(onClick={favoritesOnly=!favoritesOnly}) { Icon(if(favoritesOnly) Icons.Rounded.Star else Icons.Rounded.StarBorder,null,tint=accent); Text(if(favoritesOnly) "Все" else "Избранное",color=accent,fontSize=10.sp) }
                                IconButton(onClick=onRefresh,enabled=!loadingAccess){Icon(Icons.Rounded.Refresh,null,tint=accent)}
                            }
                            OutlinedTextField(value=serverQuery,onValueChange={serverQuery=it},modifier=Modifier.fillMaxWidth().height(53.dp),singleLine=true,placeholder={Text("Найти сервер…",fontSize=12.sp)},leadingIcon={Icon(Icons.Rounded.Search,null,tint=CMuted)},colors=OutlinedTextFieldDefaults.colors(focusedBorderColor=accent,unfocusedBorderColor=CEdge,focusedTextColor=CText,unfocusedTextColor=CText,focusedPlaceholderColor=CMuted,unfocusedPlaceholderColor=CMuted))
                            val visible=servers.mapIndexed{index,server->index to server}.filter{(_,server)->(!favoritesOnly || server.name in favorites) && (serverQuery.isBlank() || server.name.contains(serverQuery,true))}.take(5)
                            if(visible.isEmpty()) {
                                Column(Modifier.weight(1f).fillMaxWidth(),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.Center) { Icon(Icons.Rounded.CloudOff,null,tint=CMuted,modifier=Modifier.size(35.dp)); Text(if(favoritesOnly) "Избранных серверов пока нет" else "Серверы не найдены",color=CText,fontWeight=FontWeight.Bold); Text("Измени поиск или обнови доступ",color=CMuted,fontSize=10.sp) }
                            } else visible.forEach { (idx,server) ->
                                Surface(onClick={onSelectServer(idx)},color=if(idx==selectedServer) Color(0xFF15384A) else CPanel,shape=RoundedCornerShape(14.dp),border=BorderStroke(1.dp,if(idx==selectedServer) accent else CEdge),modifier=Modifier.fillMaxWidth()) {
                                    Row(Modifier.padding(horizontal=10.dp,vertical=if(compact) 5.dp else 7.dp),verticalAlignment=Alignment.CenterVertically) {
                                        Icon(Icons.Rounded.Public,null,tint=accent,modifier=Modifier.size(19.dp)); Spacer(Modifier.width(9.dp))
                                        Column(Modifier.weight(1f)){Text(server.name,color=CText,fontWeight=FontWeight.Bold,fontSize=11.sp,maxLines=1,overflow=TextOverflow.Ellipsis);Text(if(idx==selectedServer) "Выбран для подключения" else "Доступен",color=CMuted,fontSize=8.sp)}
                                        IconButton(onClick={val next=if(server.name in favorites) favorites-server.name else favorites+server.name;favorites=next;prefs.edit().putStringSet("favorite_servers",next).apply()},modifier=Modifier.size(34.dp)){Icon(if(server.name in favorites) Icons.Rounded.Star else Icons.Rounded.StarBorder,null,tint=if(server.name in favorites) Color(0xFFFFD166) else CMuted,modifier=Modifier.size(18.dp))}
                                        if(idx==selectedServer) Icon(Icons.Rounded.CheckCircle,null,tint=CGreen,modifier=Modifier.size(18.dp))
                                    }
                                }
                            }
                            Spacer(Modifier.weight(1f))
                            Text("Выбранный сервер будет использоваться при следующем подключении.",color=CMuted,fontSize=9.sp,maxLines=1)
                        }
                        2 -> {
                            Text("ТВОЙ ДОСТУП",color=CMuted,fontSize=10.sp,letterSpacing=1.5.sp,fontWeight=FontWeight.Bold)
                            Column(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(CPanel).border(1.dp,CEdge,RoundedCornerShape(22.dp)).padding(16.dp),verticalArrangement=Arrangement.spacedBy(11.dp)) {
                                Icon(Icons.Rounded.VerifiedUser,null,tint=accent,modifier=Modifier.size(34.dp))
                                Text(if(isGuest) "ГОСТЕВОЙ ДОСТУП" else "ПОДПИСКА ALPHA",color=CText,fontSize=19.sp,fontWeight=FontWeight.Black)
                                Text(accessDescription,color=CMuted,fontSize=12.sp,lineHeight=16.sp)
                                Row(verticalAlignment=Alignment.CenterVertically){Text("Использовано",color=CMuted,modifier=Modifier.weight(1f));Text(usageLabel,color=accent,fontWeight=FontWeight.Bold)}
                                LinearProgressIndicator(progress=usageRatio.coerceIn(0f,1f),modifier=Modifier.fillMaxWidth().height(7.dp).clip(CircleShape),color=accent,trackColor=CPanel2)
                                Row(verticalAlignment=Alignment.CenterVertically){Icon(Icons.Rounded.Dns,null,tint=accent);Spacer(Modifier.width(8.dp));Text("${servers.size} доступных серверов",color=CText,fontSize=11.sp)}
                                Spacer(Modifier.weight(1f))
                                Button(onClick=onRefresh,enabled=!loadingAccess,modifier=Modifier.fillMaxWidth().height(47.dp),colors=ButtonDefaults.buttonColors(containerColor=accent,contentColor=Color(0xFF061622))){Icon(Icons.Rounded.Sync,null);Spacer(Modifier.width(7.dp));Text(if(loadingAccess)"ОБНОВЛЯЕМ…" else "ОБНОВИТЬ ДОСТУП",fontWeight=FontWeight.Bold)}
                            }
                        }
                        3 -> {
                            Text("УПРАВЛЕНИЕ АККАУНТОМ",color=CMuted,fontSize=10.sp,letterSpacing=1.5.sp,fontWeight=FontWeight.Bold)
                            Column(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(CPanel).border(1.dp,CEdge,RoundedCornerShape(22.dp)).padding(16.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
                                Icon(Icons.Rounded.AccountCircle,null,tint=accent,modifier=Modifier.size(40.dp))
                                Text(if(isGuest)"Гостевой профиль" else "Аккаунт AlphaVPN",color=CText,fontSize=19.sp,fontWeight=FontWeight.Bold)
                                Text(if(isGuest)"Войди в аккаунт, чтобы управлять подпиской и покупками." else "Аккаунт сохранён на устройстве. VPN можно использовать без повторного входа.",color=CMuted,fontSize=11.sp,lineHeight=15.sp)
                                if(isGuest) {
                                    OutlinedButton(onClick={loginOpen=!loginOpen},modifier=Modifier.fillMaxWidth()){Text(if(loginOpen)"СКРЫТЬ ВХОД" else "ВОЙТИ В АККАУНТ",color=accent)}
                                    if(loginOpen) {
                                        OutlinedTextField(value=email,onValueChange={email=it},modifier=Modifier.fillMaxWidth(),singleLine=true,label={Text("Email")},keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Email))
                                        OutlinedTextField(value=password,onValueChange={password=it},modifier=Modifier.fillMaxWidth(),singleLine=true,label={Text("Пароль")},visualTransformation=PasswordVisualTransformation())
                                        Button(onClick={onLogin(email,password)},enabled=email.isNotBlank() && password.isNotBlank() && !busy,modifier=Modifier.fillMaxWidth()){Text(if(busy)"ВХОД…" else "ВОЙТИ")}
                                    }
                                } else OutlinedButton(onClick=onLogout,modifier=Modifier.fillMaxWidth()){Icon(Icons.Rounded.Logout,null);Spacer(Modifier.width(7.dp));Text("ВЫЙТИ ИЗ АККАУНТА")}
                                Spacer(Modifier.weight(1f));Text("AlphaVPN • Android • Xray Core",color=CMuted,fontSize=9.sp)
                            }
                        }
                        else -> {
                            Text("ЦЕНТР УПРАВЛЕНИЯ",color=CMuted,fontSize=10.sp,letterSpacing=1.5.sp,fontWeight=FontWeight.Bold)
                            Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(8.dp)) {
                                ActionCard(Icons.Rounded.NetworkCheck,"Сетевая диагностика",networkLatency?.let{"API отвечает за ${it} мс"} ?: if(checkingNetwork)"Проверяем…" else "Проверить доступность API",accent,enabled=!checkingNetwork){onCheckNetwork()}
                                ActionCard(Icons.Rounded.Sync,"Синхронизация",if(loadingAccess)"Обновляем…" else "Загрузить актуальную подписку и серверы",accent,enabled=!loadingAccess){onRefresh()}
                                ActionCard(Icons.Rounded.Star,"Избранное","${favorites.size} сохранённых серверов",accent){page=1;favoritesOnly=true}
                                ActionCard(Icons.Rounded.Palette,"Оформление","Цвет: ${listOf("Cyan","Violet","Rose","Emerald")[accentIndex]}",accent){accentIndex=(accentIndex+1)%accentOptions.size;prefs.edit().putInt("accent",accentIndex).apply()}
                                ActionCard(Icons.Rounded.Info,"О приложении","AlphaVPN • Android • Xray",accent){}
                            }
                        }
                    }
                    if(!error.isNullOrBlank()) Surface(color=Color(0xFF3A1D2A),shape=RoundedCornerShape(11.dp),border=BorderStroke(1.dp,Color(0xFF744052))) { Text(error,color=Color(0xFFFFC1CC),fontSize=10.sp,maxLines=2,overflow=TextOverflow.Ellipsis,modifier=Modifier.padding(8.dp)) }
                }
            }
        }
    }
}

@Composable
private fun MetricCard(modifier:Modifier,title:String,value:String,icon:androidx.compose.ui.graphics.vector.ImageVector,tint:Color,onClick:()->Unit) {
    Surface(onClick=onClick,modifier=modifier.height(48.dp),color=CPanel,shape=RoundedCornerShape(14.dp),border=BorderStroke(1.dp,CEdge)) {
        Row(Modifier.padding(horizontal=9.dp,vertical=7.dp),verticalAlignment=Alignment.CenterVertically){Icon(icon,null,tint=tint,modifier=Modifier.size(18.dp));Spacer(Modifier.width(7.dp));Column(Modifier.weight(1f)){Text(title,color=CMuted,fontSize=7.sp,fontWeight=FontWeight.Bold,letterSpacing=.8.sp);Text(value,color=CText,fontSize=10.sp,fontWeight=FontWeight.Bold,maxLines=1,overflow=TextOverflow.Ellipsis)}}
    }
}
@Composable
private fun ActionCard(icon:androidx.compose.ui.graphics.vector.ImageVector,title:String,subtitle:String,tint:Color,enabled:Boolean=true,onClick:()->Unit) {
    Surface(onClick=onClick,enabled=enabled,modifier=Modifier.fillMaxWidth().height(58.dp),color=CPanel,shape=RoundedCornerShape(15.dp),border=BorderStroke(1.dp,CEdge)) {
        Row(Modifier.padding(horizontal=12.dp,vertical=7.dp),verticalAlignment=Alignment.CenterVertically){Icon(icon,null,tint=tint,modifier=Modifier.size(21.dp));Spacer(Modifier.width(10.dp));Column(Modifier.weight(1f)){Text(title,color=CText,fontSize=11.sp,fontWeight=FontWeight.Bold);Text(subtitle,color=CMuted,fontSize=9.sp,maxLines=1,overflow=TextOverflow.Ellipsis)};Icon(Icons.Rounded.ChevronRight,null,tint=CMuted)}
    }
}
