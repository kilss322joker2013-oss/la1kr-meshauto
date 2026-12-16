package ru.mesh.nothing

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import ru.mesh.nothing.ai.CdzAiEngine
import ru.mesh.nothing.data.MeshAndCdzRepository
import ru.mesh.nothing.feature.analytics.AnalyticsAndExtrasScreen
import ru.mesh.nothing.feature.cdz.CdzPlayerScreen
import ru.mesh.nothing.feature.prompter.PrompterAndAntiSpyScreen
import ru.mesh.nothing.theme.*

enum class RootTab(val label: String) {
    CDZ("ЦДЗ + ИИ"),
    ANALYTICS("ОЦЕНКИ И РАДАР"),
    PROMPTER("СУФЛЁР")
}

@Composable
fun App() {
    NothingExpressiveTheme {
        val repo = remember { MeshAndCdzRepository() }
        val aiEngine = remember { CdzAiEngine() }
        val assignment = remember { repo.fetchActiveCdz() }
        val meshExtras = remember { repo.fetchMeshExtras() }

        var activeTab by remember { mutableStateOf(RootTab.CDZ) }
        var secondsToBell by remember { mutableStateOf(16 * 60 + 42) }
        var glyphOn by remember { mutableStateOf(false) }

        LaunchedEffect(Unit) {
            repo.bootstrapSession("mesh_oauth_bearer_token")
            while (secondsToBell > 0) {
                delay(1000)
                secondsToBell--
                val progress = 1f - (secondsToBell / (45f * 60f))
                PlatformBridge.onUpdateLiveActivity("Физика", "каб. 211", secondsToBell, progress)
            }
        }

        DotMatrixBackground(modifier = Modifier.fillMaxSize()) {
            Column(modifier = Modifier.fillMaxSize()) {
                // Верхний Live-таймер «До звонка» + кнопка Glyph-фонарика
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        val mm = (secondsToBell / 60).toString().padStart(2, '0')
                        val ss = (secondsToBell % 60).toString().padStart(2, '0')
                        Text(
                            text = "ДО ЗВОНКА • $mm:$ss",
                            style = NothingTypography.titleMedium,
                            color = NothingPalette.NothingRed
                        )
                        Spacer(Modifier.height(4.dp))
                        DotProgressBar(
                            progress = 1f - (secondsToBell / (45f * 60f)),
                            totalDots = 18
                        )
                    }

                    Spacer(Modifier.width(12.dp))
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(if (glyphOn) NothingPalette.NothingRed else NothingPalette.SurfaceElevated)
                            .border(1.dp, NothingPalette.BorderHairline, CircleShape)
                            .clickable {
                                glyphOn = !glyphOn
                                PlatformBridge.pulseGlyph(if (glyphOn) 4 else 1)
                            }
                            .padding(horizontal = 12.dp, vertical = 8.dp)
                    ) {
                        Text(
                            text = if (glyphOn) "🔦 GLYPH ON" else "🔦 GLYPH",
                            style = NothingTypography.labelSmall.copy(color = NothingPalette.TextPrimary)
                        )
                    }
                }

                Box(modifier = Modifier.weight(1f)) {
                    when (activeTab) {
                        RootTab.CDZ -> CdzPlayerScreen(assignment, repo, aiEngine)
                        RootTab.ANALYTICS -> AnalyticsAndExtrasScreen(meshExtras)
                        RootTab.PROMPTER -> PrompterAndAntiSpyScreen()
                    }
                }

                // Нижний док навигации Nothing OS
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(NothingPalette.SurfaceDark)
                        .border(1.dp, NothingPalette.BorderHairline)
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                    horizontalArrangement = Arrangement.SpaceEvenly
                ) {
                    RootTab.entries.forEach { tab ->
                        val selected = activeTab == tab
                        Box(
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(if (selected) NothingPalette.NothingRed else NothingPalette.Black)
                                .clickable {
                                    PlatformBridge.playClick()
                                    activeTab = tab
                                }
                                .padding(horizontal = 14.dp, vertical = 8.dp)
                        ) {
                            Text(
                                text = tab.label,
                                style = NothingTypography.labelSmall.copy(
                                    color = NothingPalette.TextPrimary,
                                    fontWeight = FontWeight.Bold
                                )
                            )
                        }
                    }
                }
            }
        }
    }
}
