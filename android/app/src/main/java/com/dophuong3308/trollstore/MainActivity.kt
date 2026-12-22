package com.dophuong3308.trollstore

import android.annotation.SuppressLint
import android.net.Uri
import android.os.Bundle
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView

private val Ink = Color(0xFF090514)
private val Panel = Color(0xFF1B1034)
private val Violet = Color(0xFF9B45FF)
private val Gold = Color(0xFFFFC928)
private const val PREFS = "troll_store_library"
private const val FILE_URIS = "file_uris"

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { TrollStoreApp() }
    }
}

@Composable
private fun TrollStoreApp() {
    val tabs = listOf("Sảnh", "Thư viện", "BETA", "VIP Admin", "Cloud", "Project", "YouTube")
    val icons = listOf(
        Icons.Default.Home, Icons.Default.Folder, Icons.Default.Star,
        Icons.Default.Shield, Icons.Default.Cloud, Icons.Default.Build, Icons.Default.PlayCircle
    )
    var selected by remember { mutableIntStateOf(0) }
    var refresh by remember { mutableIntStateOf(0) }
    val context = androidx.compose.ui.platform.LocalContext.current
    val files = remember {
        mutableStateListOf<Uri>().apply {
            val saved = context.getSharedPreferences(PREFS, 0)
                .getStringSet(FILE_URIS, emptySet()).orEmpty()
            saved.forEach { value -> runCatching { add(Uri.parse(value)) } }
        }
    }
    fun persistFiles() {
        context.getSharedPreferences(PREFS, 0).edit()
            .putStringSet(FILE_URIS, files.map { it.toString() }.toSet()).apply()
    }
    val picker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenMultipleDocuments()
    ) { selectedUris ->
        selectedUris.forEach { uri ->
            runCatching {
                context.contentResolver.takePersistableUriPermission(
                    uri, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            }
            if (uri !in files) files.add(uri)
        }
        persistFiles()
    }

    MaterialTheme(colorScheme = darkColorScheme(
        primary = Violet, secondary = Gold, background = Ink, surface = Panel
    )) {
        Scaffold(
            containerColor = Ink,
            topBar = {
                Row(
                    Modifier.fillMaxWidth().background(Panel)
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text("Troll Store VIP", fontWeight = FontWeight.Bold,
                            fontSize = 19.sp, color = Color.White)
                        Text("IPA · TIPA · TAR · ZIP · ANDROID",
                            color = Color.LightGray, fontSize = 11.sp)
                    }
                    TextButton(onClick = { refresh++ }) {
                        Text("↻ Làm mới", color = Color.White)
                    }
                }
            },
            bottomBar = {
                NavigationBar(containerColor = Panel) {
                    tabs.forEachIndexed { index, title ->
                        NavigationBarItem(
                            selected = selected == index,
                            onClick = { selected = index },
                            icon = { Icon(icons[index], contentDescription = title) },
                            label = { Text(title, fontSize = 9.sp) }
                        )
                    }
                }
            }
        ) { padding ->
            Column(
                Modifier.fillMaxSize().padding(padding)
                    .background(Brush.verticalGradient(listOf(Color(0xFF1A0B36), Ink)))
                    .padding(16.dp)
            ) {
                when (selected) {
                    0 -> HomeScreen(onOpen = { selected = it })
                    1 -> LibraryScreen(
                        files = files,
                        onImport = { picker.launch(arrayOf("*/*")) },
                        onRemove = { uri ->
                            files.remove(uri)
                            runCatching {
                                context.contentResolver.releasePersistableUriPermission(
                                    uri, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION
                                )
                            }
                            persistFiles()
                        },
                        refresh = refresh
                    )
                    2 -> InfoScreen("👑 BETA", "Khu vực BETA",
                        "Bản Android đang được xây dựng. Chức năng kích hoạt chưa được kết nối API.")
                    3 -> InfoScreen("🛡 VIP Admin", "Quản trị VIP",
                        "Giao diện đã có. Đăng nhập quản trị và cấp mã chưa được tích hợp trên Android.")
                    4 -> InfoScreen("☁ Cloud", "Lưu trữ đám mây",
                        "API và kho lưu trữ chưa được cấu hình. Dung lượng 100 GiB chưa phải dung lượng đã cấp.")
                    5 -> InfoScreen("🚀 Project", "Dự án",
                        "Troll Store Android · Phiên bản 1.0.4")
                    6 -> YouTubeScreen()
                }
            }
        }
    }
}

@Composable
private fun HomeScreen(onOpen: (Int) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Card(colors = CardDefaults.cardColors(containerColor = Panel),
            shape = RoundedCornerShape(24.dp)) {
            Column(Modifier.fillMaxWidth().padding(20.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Text("🤡 👑", fontSize = 54.sp)
                Text("Troll Store VIP", color = Color.White,
                    fontSize = 27.sp, fontWeight = FontWeight.Black)
                Text("Bản Android song song với iOS", color = Color.LightGray)
                Spacer(Modifier.height(12.dp))
                Button(onClick = { onOpen(1) }, modifier = Modifier.fillMaxWidth()) {
                    Icon(Icons.Default.FolderOpen, null)
                    Spacer(Modifier.width(8.dp))
                    Text("Mở Thư viện")
                }
                OutlinedButton(onClick = { onOpen(6) }, modifier = Modifier.fillMaxWidth()) {
                    Icon(Icons.Default.PlayCircle, null)
                    Spacer(Modifier.width(8.dp))
                    Text("Mở YouTube trong ứng dụng")
                }
            }
        }
        listOf(
            Triple("📁", "Thư viện", 1),
            Triple("👑", "BETA", 2),
            Triple("🛡", "VIP Admin", 3),
            Triple("☁", "Cloud", 4),
            Triple("🚀", "Project", 5),
            Triple("▶️", "YouTube", 6)
        ).forEach { (emoji, name, tab) ->
            Card(onClick = { onOpen(tab) },
                colors = CardDefaults.cardColors(containerColor = Panel),
                modifier = Modifier.fillMaxWidth()) {
                Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(emoji, fontSize = 25.sp)
                    Spacer(Modifier.width(14.dp))
                    Text(name, color = Color.White, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    Icon(Icons.Default.ChevronRight, null, tint = Violet)
                }
            }
        }
    }
}

@Composable
private fun LibraryScreen(
    files: List<Uri>,
    onImport: () -> Unit,
    onRemove: (Uri) -> Unit,
    refresh: Int
) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val resolver = context.contentResolver
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("Thư viện", color = Color.White, fontSize = 25.sp,
            fontWeight = FontWeight.Bold)
        Text("Nhập và quản lý danh sách tệp trên thiết bị Android.",
            color = Color.LightGray)
        Button(onClick = onImport) {
            Icon(Icons.Default.FileOpen, null)
            Spacer(Modifier.width(8.dp))
            Text("Nhập tệp")
        }
        Text("Đã chọn: ${files.size} tệp · Lần làm mới: $refresh", color = Color.White)
        if (files.isEmpty()) {
            Text("Chưa có tệp. Chọn “Nhập tệp” để thêm vào thư viện.",
                color = Color.LightGray)
        } else {
            LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(files, key = { it.toString() }) { uri ->
                    val name = remember(uri, refresh) {
                        runCatching {
                            resolver.query(uri,
                                arrayOf(android.provider.OpenableColumns.DISPLAY_NAME),
                                null, null, null)?.use { cursor ->
                                if (cursor.moveToFirst()) cursor.getString(0) else null
                            }
                        }.getOrNull() ?: uri.lastPathSegment ?: "Tệp không tên"
                    }
                    Card(colors = CardDefaults.cardColors(containerColor = Panel)) {
                        Row(Modifier.fillMaxWidth().padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Default.InsertDriveFile, null, tint = Violet)
                            Spacer(Modifier.width(10.dp))
                            Text(name, color = Color.White, modifier = Modifier.weight(1f))
                            IconButton(onClick = {
                                val mime = resolver.getType(uri) ?: "*/*"
                                runCatching {
                                    val intent = android.content.Intent(
                                        android.content.Intent.ACTION_VIEW
                                    ).setDataAndType(uri, mime)
                                        .addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    context.startActivity(intent)
                                }
                            }) {
                                Icon(Icons.Default.OpenInNew, "Mở tệp", tint = Color.LightGray)
                            }
                            IconButton(onClick = {
                                val mime = resolver.getType(uri) ?: "*/*"
                                val intent = android.content.Intent(
                                    android.content.Intent.ACTION_SEND
                                ).setType(mime).putExtra(android.content.Intent.EXTRA_STREAM, uri)
                                    .addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                runCatching {
                                    context.startActivity(android.content.Intent.createChooser(
                                        intent, "Chia sẻ tệp"
                                    ))
                                }
                            }) {
                                Icon(Icons.Default.Share, "Chia sẻ tệp", tint = Color.LightGray)
                            }
                            IconButton(onClick = { onRemove(uri) }) {
                                Icon(Icons.Default.Delete, "Xóa khỏi thư viện",
                                    tint = Color.LightGray)
                            }
                        }
                    }
                }
            }
        }
    }
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
private fun YouTubeScreen() {
    val context = androidx.compose.ui.platform.LocalContext.current
    val webView = remember(context) {
        WebView(context).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.loadsImagesAutomatically = true
            settings.mediaPlaybackRequiresUserGesture = true
            settings.cacheMode = WebSettings.LOAD_DEFAULT
            settings.setSupportZoom(true)
            settings.builtInZoomControls = true
            settings.displayZoomControls = false
            isVerticalScrollBarEnabled = true
            isHorizontalScrollBarEnabled = false
            webChromeClient = WebChromeClient()
            webViewClient = WebViewClient()
            loadUrl("https://m.youtube.com/")
        }
    }
    var pageTitle by remember { mutableStateOf("YouTube") }
    BackHandler(enabled = webView.canGoBack()) { webView.goBack() }

    DisposableEffect(webView) {
        onDispose { webView.stopLoading() }
    }
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(pageTitle, color = Color.White, fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f), maxLines = 1)
            IconButton(onClick = { if (webView.canGoBack()) webView.goBack() }) {
                Icon(Icons.Default.ArrowBack, "Quay lại", tint = Color.White)
            }
            IconButton(onClick = { webView.reload() }) {
                Icon(Icons.Default.Refresh, "Tải lại YouTube", tint = Color.White)
            }
            IconButton(onClick = { webView.loadUrl("https://m.youtube.com/") }) {
                Icon(Icons.Default.Home, "Trang chủ YouTube", tint = Color.White)
            }
        }
        AndroidView(
            factory = { webView },
            modifier = Modifier.fillMaxSize(),
            update = { view ->
                view.webChromeClient = object : WebChromeClient() {
                    override fun onReceivedTitle(view: WebView?, title: String?) {
                        if (!title.isNullOrBlank()) pageTitle = title
                    }
                }
            }
        )
    }
}

@Composable
private fun InfoScreen(emoji: String, title: String, description: String) {
    Card(colors = CardDefaults.cardColors(containerColor = Panel),
        shape = RoundedCornerShape(22.dp)) {
        Column(Modifier.fillMaxWidth().padding(22.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(emoji, fontSize = 34.sp)
            Text(title, color = Color.White, fontSize = 25.sp,
                fontWeight = FontWeight.Bold)
            Text(description, color = Color.LightGray, lineHeight = 21.sp)
            Text("Troll Store VIP · Android", color = Gold,
                fontWeight = FontWeight.SemiBold)
        }
    }
}
