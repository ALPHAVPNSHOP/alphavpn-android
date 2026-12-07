package com.alphavpn.app

import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.style.TextOverflow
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

@Composable
internal fun CompactDashboard(
    servers:List<Server>, selectedServer:Int, connected:Boolean, busy:Boolean,
    loadingAccess:Boolean, error:String?, accessDescription:String, usageRatio:Float, usageLabel:String,
    networkLatency:Long?, checkingNetwork:Boolean, onCheckNetwork:()->Unit, onRefresh:()->Unit,
    onSelectServer:(Int)->Unit, onToggle:()->Unit, onLogout:()->Unit, isGuest:Boolean,
    onLogin:(String,String)->Unit
) {
    var page by remember { mutableIntStateOf(0) }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var loginOpen by remember { mutableStateOf(false) }
    var accentIndex by remember { mutableIntStateOf(0) }
    var seconds by remember { mutableLongStateOf(0L) }
    val accents=listOf(CCyan,Color(0xFFB69AFF),Color(0xFFFF8FA8))
    val accent=accents[accentIndex]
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
                NavigationBar(containerColor=Color(0xFF09121E),tonalElevation=0.dp,modifier=Modifier.height(68.dp)) {
                    val labels=listOf("Главная","Серверы","Доступ","Профиль","Ещё")
                    val icons=listOf(Icons.Rounded.Home,Icons.Rounded.Public,Icons.Rounded.Shield,Icons.Rounded.Person,Icons.Rounded.Tune)
                    labels.forEachIndexed { i,label ->
                        NavigationBarItem(selected=page==i,onClick={page=i},icon={Icon(icons[i],null,Modifier.size(20.dp))},label={Text(label,fontSize=9.sp,maxLines=1)},colors=NavigationBarItemDefaults.colors(selectedIconColor=accent,selectedTextColor=accent,indicatorColor=accent.copy(alpha=.13f),unselectedIconColor=CMuted,unselectedTextColor=CMuted))
                    }
                }
            }
        ) { inset ->
            BoxWithConstraints(Modifier.fillMaxSize().padding(inset)) {
                val compact=maxHeight<650.dp
                Column(Modifier.fillMaxSize().padding(horizontal=16.dp,vertical=if(compact) 8.dp else 12.dp),verticalArrangement=Arrangement.spacedBy(9.dp)) {
                    Row(verticalAlignment=Alignment.CenterVertically) {
                        Box(Modifier.size(38.dp).clip(RoundedCornerShape(12.dp)).background(Brush.linearGradient(listOf(accent,CBlue))),contentAlignment=Alignment.Center) { Text("A",color=Color(0xFF06131C),fontSize=24.sp,fontWeight=FontWeight.Black) }
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f)) { Text("ALPHA VPN",color=CText,fontWeight=FontWeight.Black,fontSize=16.sp,letterSpacing=1.4.sp); Text("PRIVATE NETWORK",color=accent,fontSize=8.sp,letterSpacing=2.sp,fontWeight=FontWeight.Bold) }
                        Surface(color=if(connected) Color(0xFF10372F) else CPanel2,shape=CircleShape,border=BorderStroke(1.dp,if(connected) CGreen.copy(alpha=.35f) else CEdge)) {
                            Text(if(connected) "● ЗАЩИЩЕНО" else "● OFFLINE",color=if(connected) CGreen else CMuted,fontSize=9.sp,fontWeight=FontWeight.Bold,modifier=Modifier.padding(horizontal=10.dp,vertical=7.dp))
                        }
                    }
                    when(page) {
                        0 -> {
                            Text("ТВОЯ СЕТЬ. ТВОИ ПРАВИЛА.",color=CMuted,fontSize=10.sp,letterSpacing=1.5.sp,fontWeight=FontWeight.Bold)
                            Column(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(26.dp)).background(Brush.linearGradient(listOf(Color(0xFF12364B),Color(0xFF101A31),Color(0xFF1B1740)))).border(1.dp,accent.copy(alpha=.32f),RoundedCornerShape(26.dp)).padding(14.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.Center) {
                                Text(if(connected) "ЗАЩИЩЁННОЕ СОЕДИНЕНИЕ" else "ПРИВАТНОСТЬ В ОДНО КАСАНИЕ",color=if(connected) CGreen else accent,fontSize=9.sp,letterSpacing=1.3.sp,fontWeight=FontWeight.Bold)
                                Spacer(Modifier.height(8.dp))
                                val pulse by rememberInfiniteTransition(label="pulse").animateFloat(initialValue=.95f,targetValue=1.04f,animationSpec=infiniteRepeatable(tween(1600),RepeatMode.Reverse),label="scale")
                                Box(Modifier.size(if(compact) 138.dp else 158.dp).scale(if(connected) pulse else 1f).clip(CircleShape).background(Brush.radialGradient(listOf(accent.copy(alpha=.28f),CPanel2,CBg))).border(1.dp,accent.copy(alpha=.6f),CircleShape).padding(12.dp).clip(CircleShape).background(Brush.linearGradient(listOf(accent,CBlue))).clickable(enabled=!busy){onToggle()},contentAlignment=Alignment.Center) {
                                    Icon(if(connected) Icons.Rounded.Shield else Icons.Rounded.PowerSettingsNew,null,tint=Color(0xFF061622),modifier=Modifier.size(56.dp))
                                }
                                Spacer(Modifier.height(9.dp))
                                Text(if(busy) "Подключаем…" else if(connected) "Вы под защитой" else "Подключиться",color=CText,fontSize=22.sp,fontWeight=FontWeight.ExtraBold)
                                Text(if(connected) "Туннель AlphaVPN активен" else "Зашифруй своё соединение",color=CMuted,fontSize=11.sp)
                                if(connected) { Spacer(Modifier.height(7.dp)); Surface(color=Color(0xFF10372F),shape=CircleShape){Text("● СЕАНС  "+clock,color=CGreen,fontSize=10.sp,modifier=Modifier.padding(horizontal=12.dp,vertical=6.dp),fontWeight=FontWeight.Bold)} }
                                Spacer(Modifier.height(12.dp))
                                Button(onClick=onToggle,enabled=!busy,modifier=Modifier.fillMaxWidth().height(47.dp),shape=RoundedCornerShape(15.dp),colors=ButtonDefaults.buttonColors(containerColor=accent,contentColor=Color(0xFF061622))) {
                                    if(busy) CircularProgressIndicator(Modifier.size(17.dp),color=Color(0xFF061622),strokeWidth=2.dp) else Icon(if(connected) Icons.Rounded.PowerSettingsNew else Icons.Rounded.Lock,null)
                                    Spacer(Modifier.width(8.dp)); Text(if(connected) "ОТКЛЮЧИТЬ VPN" else "ВКЛЮЧИТЬ ЗАЩИТУ",fontWeight=FontWeight.Black)
                                }
                            }
                            Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                                MetricCard(Modifier.weight(1f),"СЕРВЕР",servers.getOrNull(selectedServer)?.name ?: "Не выбран",Icons.Rounded.Public,accent){page=1}
                                MetricCard(Modifier.weight(1f),"ЗАДЕРЖКА",networkLatency?.let{it.toString()+" мс"} ?: "Проверить",Icons.Rounded.Speed,CGreen){onCheckNetwork()}
                            }
                            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(17.dp)).background(CPanel).border(1.dp,CEdge,RoundedCornerShape(17.dp)).padding(12.dp)) {
                                Row(verticalAlignment=Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f)) { Text("ТРАФИК И ПОДПИСКА",color=CMuted,fontSize=9.sp,letterSpacing=1.sp,fontWeight=FontWeight.Bold); Text(accessDescription,color=CText,fontSize=11.sp,maxLines=1,overflow=TextOverflow.Ellipsis) }
                                    Text(usageLabel,color=accent,fontWeight=FontWeight.ExtraBold,fontSize=15.sp)
                                }
                                Spacer(Modifier.height(7.dp)); LinearProgressIndicator(progress={usageRatio.coerceIn(0f,1f)},modifier=Modifier.fillMaxWidth().height(5.dp).clip(CircleShape),color=accent,trackColor=CPanel2)
                            }
                        }
                        1 -> {
                            Row(verticalAlignment=Alignment.CenterVertically) { Column(Modifier.weight(1f)){Text("ТОЧКИ ПОДКЛЮЧЕНИЯ",color=CText,fontSize=17.sp,fontWeight=FontWeight.ExtraBold);Text(servers.size.toString()+" доступно",color=CMuted,fontSize=11.sp)}; IconButton(onClick=onRefresh,enabled=!loadingAccess){Icon(Icons.Rounded.Refresh,null,tint=accent)} }
                            if(servers.isEmpty()) {
                                Column(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(CPanel).border(1.dp,CEdge,RoundedCornerShape(20.dp)).padding(20.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.Center) { Icon(Icons.Rounded.CloudOff,null,tint=CMuted,modifier=Modifier.size(38.dp)); Text("Нет доступных серверов",color=CText,fontWeight=FontWeight.Bold); Text("Обнови подписку или проверь аккаунт",color=CMuted,fontSize=11.sp) }
                            } else {
                                servers.take(6).forEach { server ->
                                    val idx=servers.indexOf(server)
                                    Surface(onClick={onSelectServer(idx)},color=if(idx==selectedServer) Color(0xFF15384A) else CPanel,shape=RoundedCornerShape(15.dp),border=BorderStroke(1.dp,if(idx==selectedServer) accent else CEdge),modifier=Modifier.fillMaxWidth()) {
                                        Row(Modifier.padding(horizontal=12.dp,vertical=if(compact) 8.dp else 11.dp),verticalAlignment=Alignment.CenterVertically) { Icon(Icons.Rounded.Public,null,tint=accent); Spacer(Modifier.width(10.dp)); Column(Modifier.weight(1f)){Text(server.name,color=CText,fontWeight=FontWeight.Bold,fontSize=12.sp,maxLines=1,overflow=TextOverflow.Ellipsis);Text(if(idx==selectedServer) "ВЫБРАН" else "Доступен",color=CMuted,fontSize=9.sp)}; if(idx==selectedServer) Icon(Icons.Rounded.CheckCircle,null,tint=CGreen) else Icon(Icons.Rounded.ChevronRight,null,tint=CMuted) }
                                    }
                                }
                                if(servers.size>6) Text("Показаны первые 6 серверов",color=CMuted,fontSize=10.sp)
                            }
                            Spacer(Modifier.weight(1f)); Text("Новый сервер будет использован при следующем подключении.",color=CMuted,fontSize=10.sp)
                        }
                        2 -> {
                            Text("ТВОЙ ALPHAVPN",color=CMuted,fontSize=10.sp,letterSpacing=1.5.sp,fontWeight=FontWeight.Bold)
                            Column(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(CPanel).border(1.dp,CEdge,RoundedCornerShape(22.dp)).padding(18.dp),verticalArrangement=Arrangement.spacedBy(13.dp)) {
                                Icon(Icons.Rounded.VerifiedUser,null,tint=accent,modifier=Modifier.size(36.dp)); Text(if(isGuest) "ГОСТЕВОЙ ДОСТУП" else "ПОДПИСКА АКТИВНА",color=CText,fontSize=20.sp,fontWeight=FontWeight.Black); Text(accessDescription,color=CMuted,fontSize=13.sp)
                                Row(verticalAlignment=Alignment.CenterVertically){Text("Использовано",color=CMuted,modifier=Modifier.weight(1f));Text(usageLabel,color=accent,fontWeight=FontWeight.Bold)}
                                LinearProgressIndicator(progress={usageRatio.coerceIn(0f,1f)},modifier=Modifier.fillMaxWidth().height(7.dp).clip(CircleShape),color=accent,trackColor=CPanel2)
                                Spacer(Modifier.weight(1f)); Button(onClick=onRefresh,enabled=!loadingAccess,modifier=Modifier.fillMaxWidth().height(48.dp),colors=ButtonDefaults.buttonColors(containerColor=accent,contentColor=Color(0xFF061622))){Icon(Icons.Rounded.Sync,null);Spacer(Modifier.width(7.dp));Text(if(loadingAccess)"ОБНОВЛЯЕМ…" else "ОБНОВИТЬ ДОСТУП",fontWeight=FontWeight.Bold)}
                            }
                        }
                        3 -> {
                            Text("ПРОФИЛЬ",color=CMuted,fontSize=10.sp,letterSpacing=1.5.sp,fontWeight=FontWeight.Bold)
                            Column(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(CPanel).border(1.dp,CEdge,RoundedCornerShape(22.dp)).padding(18.dp),verticalArrangement=Arrangement.spacedBy(11.dp)) {
                                Icon(Icons.Rounded.AccountCircle,null,tint=accent,modifier=Modifier.size(42.dp)); Text(if(isGuest)"Гостевой профиль" else "Аккаунт AlphaVPN",color=CText,fontSize=19.sp,fontWeight=FontWeight.Bold); Text(if(isGuest)"Войди в аккаунт, чтобы управлять подпиской и покупками." else "Данные аккаунта сохранены на устройстве.",color=CMuted,fontSize=12.sp)
                                if(isGuest) {
                                    OutlinedButton(onClick={loginOpen=!loginOpen},modifier=Modifier.fillMaxWidth()){Text(if(loginOpen)"СКРЫТЬ ВХОД" else "ВОЙТИ В АККАУНТ",color=accent)}
                                    if(loginOpen) {
                                        OutlinedTextField(value=email,onValueChange={email=it},modifier=Modifier.fillMaxWidth(),singleLine=true,label={Text("Email")},keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Email))
                                        OutlinedTextField(value=password,onValueChange={password=it},modifier=Modifier.fillMaxWidth(),singleLine=true,label={Text("Пароль")},visualTransformation=PasswordVisualTransformation())
                                        Button(onClick={ { onLogin(email,password) } },enabled=true,modifier=Modifier.fillMaxWidth()){Text("ВОЙТИ") }
                                    }
                                } else OutlinedButton(onClick=onLogout,modifier=Modifier.fillMaxWidth()){Icon(Icons.Rounded.Logout,null);Spacer(Modifier.width(7.dp));Text("ВЫЙТИ ИЗ АККАУНТА")}
                                Spacer(Modifier.weight(1f)); Text("AlphaVPN • Android • Xray Core",color=CMuted,fontSize=10.sp)
                            }
                        }
                        else -> {
                            Text("ЦЕНТР УПРАВЛЕНИЯ",color=CMuted,fontSize=10.sp,letterSpacing=1.5.sp,fontWeight=FontWeight.Bold)
                            Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(9.dp)) {
                                ActionCard(Icons.Rounded.NetworkCheck,"Сетевая диагностика",networkLatency?.let{"Ответ API: "+it+" мс"} ?: if(checkingNetwork)"Проверяем…" else "Проверить соединение",accent){onCheckNetwork()}
                                ActionCard(Icons.Rounded.Sync,"Обновить конфигурацию",if(loadingAccess)"Загружаем…" else "Получить актуальные серверы",accent){onRefresh()}
                                ActionCard(Icons.Rounded.History,"История проверок",networkLatency?.let{"Последний результат: "+it+" мс"} ?: "Пока нет данных",accent){onCheckNetwork()}
                                ActionCard(Icons.Rounded.Palette,"Цветовой акцент",listOf("Cyan","Violet","Rose")[accentIndex],accent){accentIndex=(accentIndex+1)%3}
                                ActionCard(Icons.Rounded.Info,"О приложении","AlphaVPN Android • 2.0.6",accent){}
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
    Surface(onClick=onClick,modifier=modifier,color=CPanel,shape=RoundedCornerShape(15.dp),border=BorderStroke(1.dp,CEdge)) {
        Row(Modifier.padding(10.dp),verticalAlignment=Alignment.CenterVertically){Icon(icon,null,tint=tint,modifier=Modifier.size(20.dp));Spacer(Modifier.width(7.dp));Column(Modifier.weight(1f)){Text(title,color=CMuted,fontSize=8.sp,fontWeight=FontWeight.Bold,letterSpacing=1.sp);Text(value,color=CText,fontSize=11.sp,fontWeight=FontWeight.Bold,maxLines=1,overflow=TextOverflow.Ellipsis)}}
    }
}
@Composable
private fun ActionCard(icon:androidx.compose.ui.graphics.vector.ImageVector,title:String,subtitle:String,tint:Color,onClick:()->Unit) {
    Surface(onClick=onClick,modifier=Modifier.fillMaxWidth().height(62.dp),color=CPanel,shape=RoundedCornerShape(15.dp),border=BorderStroke(1.dp,CEdge)) {
        Row(Modifier.padding(horizontal=13.dp,vertical=8.dp),verticalAlignment=Alignment.CenterVertically){Icon(icon,null,tint=tint,modifier=Modifier.size(22.dp));Spacer(Modifier.width(11.dp));Column(Modifier.weight(1f)){Text(title,color=CText,fontSize=12.sp,fontWeight=FontWeight.Bold);Text(subtitle,color=CMuted,fontSize=10.sp,maxLines=1,overflow=TextOverflow.Ellipsis)};Icon(Icons.Rounded.ChevronRight,null,tint=CMuted)}
    }
}
