package com.dophuong3308.trollstore

import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private val Ink = Color(0xFF090514)
private val Panel = Color(0xFF1B1034)
private val Violet = Color(0xFF9B45FF)
private val Gold = Color(0xFFFFC928)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { TrollStoreApp() }
    }
}

@Composable
private fun TrollStoreApp() {
    val tabs = listOf("Sảnh", "Thư viện", "BETA", "VIP Admin", "Cloud", "Project")
    val icons = listOf(Icons.Default.Home, Icons.Default.Folder, Icons.Default.Star,
        Icons.Default.Shield, Icons.Default.Cloud, Icons.Default.Build)
    var selected by remember { mutableIntStateOf(0) }
    var refresh by remember { mutableIntStateOf(0) }
    val files = remember { mutableStateListOf<Uri>() }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) {
        files.addAll(it)
    }

    MaterialTheme(colorScheme = darkColorScheme(
        primary = Violet, secondary = Gold, background = Ink, surface = Panel
    )) {
        Scaffold(
            containerColor = Ink,
            topBar = {
                Row(
                    Modifier.fillMaxWidth().background(Panel).padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text("Troll Store VIP", fontWeight = FontWeight.Bold, fontSize = 19.sp, color = Color.White)
                        Text("IPA · TIPA · TAR · ZIP · ANDROID", color = Color.LightGray, fontSize = 11.sp)
                    }
                    TextButton(onClick = { refresh++ }) { Text("↻ Làm mới", color = Color.White) }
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
                    1 -> LibraryScreen(files, onImport = { picker.launch(arrayOf("*/*")) }, refresh)
                    2 -> InfoScreen("👑 BETA", "Khu vực BETA", "Bản Android đang được xây dựng. Chức năng kích hoạt sẽ kết nối API sau khi cấu hình máy chủ.")
                    3 -> InfoScreen("🛡 VIP Admin", "Quản trị VIP", "Màn hình Android đã được tạo. Đăng nhập quản trị và cấp mã chỉ hoạt động khi kết nối backend đã triển khai.")
                    4 -> InfoScreen("☁ Cloud", "Lưu trữ đám mây", "Kết nối API và kho S3 riêng chưa được cấu hình trong bản Android này. Không hiển thị dung lượng giả.")
                    else -> InfoScreen("🚀 Project", "Dự án", "Troll Store Android · Phiên bản khởi tạo 1.0.0")
                }
            }
        }
    }
}

@Composable
private fun HomeScreen(onOpen: (Int) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(24.dp)) {
            Column(Modifier.fillMaxWidth().padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text("🤡 👑", fontSize = 54.sp)
                Text("Troll Store VIP", color = Color.White, fontSize = 27.sp, fontWeight = FontWeight.Black)
                Text("Bản Android song song với iOS", color = Color.LightGray)
                Spacer(Modifier.height(12.dp))
                Button(onClick = { onOpen(1) }, modifier = Modifier.fillMaxWidth()) {
                    Icon(Icons.Default.FolderOpen, null)
                    Spacer(Modifier.width(8.dp))
                    Text("Mở Thư viện")
                }
            }
        }
        listOf(
            Triple("📁", "Thư viện", 1),
            Triple("👑", "BETA", 2),
            Triple("🛡", "VIP Admin", 3),
            Triple("☁", "Cloud", 4),
            Triple("🚀", "Project", 5)
        ).forEach { (emoji, name, tab) ->
            Card(
                onClick = { onOpen(tab) },
                colors = CardDefaults.cardColors(containerColor = Panel),
                modifier = Modifier.fillMaxWidth()
            ) {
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
private fun LibraryScreen(files: List<Uri>, onImport: () -> Unit, refresh: Int) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("Thư viện", color = Color.White, fontSize = 25.sp, fontWeight = FontWeight.Bold)
        Text("Nhập và quản lý tệp trên thiết bị Android.", color = Color.LightGray)
        Button(onClick = onImport) { Icon(Icons.Default.FileOpen, null); Spacer(Modifier.width(8.dp)); Text("Nhập tệp") }
        Text("Đã chọn: ${files.size} tệp", color = Color.White)
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(files) { uri ->
                Card(colors = CardDefaults.cardColors(containerColor = Panel)) {
                    Text(uri.lastPathSegment ?: uri.toString(), color = Color.White, modifier = Modifier.padding(14.dp))
                }
            }
        }
    }
}

@Composable
private fun InfoScreen(emoji: String, title: String, description: String) {
    Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(22.dp)) {
        Column(Modifier.fillMaxWidth().padding(22.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(emoji, fontSize = 34.sp)
            Text(title, color = Color.White, fontSize = 25.sp, fontWeight = FontWeight.Bold)
            Text(description, color = Color.LightGray, lineHeight = 21.sp)
            Text("Troll Store VIP · Android", color = Gold, fontWeight = FontWeight.SemiBold)
        }
    }
}
