package io.github.yukiykchen.dsh.ui

import com.tencent.kuikly.core.base.Color
import com.tencent.kuikly.core.reactive.handler.observable

object DshTheme {
    var dark by observable(false)

    private fun color(light: Long, darkValue: Long) = Color(if (dark) darkValue else light)

    val canvasValue get() = if (dark) 0xFF17191E else 0xFFF6F7F9
    val canvas get() = Color(canvasValue)
    val surface get() = color(0xFFFFFFFF, 0xFF24272F)
    val primary get() = color(0xFF111827, 0xFFF3F4F6)
    val secondary get() = color(0xFF606B7C, 0xFFADBACB)
    val fieldText get() = primary
    val detail get() = color(0xFF4F565C, 0xFFCED4DF)
    val placeholder get() = color(0xFF677484, 0xFF9FAABD)
    val divider get() = color(0xFFE5E7EB, 0xFF383D4A)
    val fieldBorder get() = color(0xFFD9DEE3, 0xFF424A5A)
    val fieldBackground get() = color(0xFFF9FAFB, 0xFF24272F)
    val segmentedTrack get() = color(0xFFE9EDF1, 0xFF35405A)
    val neutralSurface get() = color(0xFFF1F3F7, 0xFF2E3440)
    val action get() = color(0xFF2B5CE6, 0xFF416DDC)
    val accentSurface get() = color(0xFFEDF2FF, 0xFF293754)
    val strongAccent get() = color(0xFF234BBE, 0xFFAFC6FF)
    val disabledAction get() = color(0xFFB7C8FE, 0xFF4C5875)
    val error get() = color(0xFFBF3535, 0xFFFFA4A7)
    val errorSurface get() = color(0xFFFFEEEE, 0xFF39252D)
    val warningSurface get() = color(0xFFFFF7E6, 0xFF3B2F1F)
    val warningText get() = color(0xFF7A5B16, 0xFFF7D58B)
    val scrim = Color(0x66000000)
    val drawerScrim = Color(0x55000000)
    val transparent = Color(0x00000000)
    val inputSurface get() = color(0xFFF7F9FB, 0xFF222630)
    val inputBorder get() = color(0xFFE1E5EE, 0xFF363D4E)
    val inputText get() = primary
    val inputPlaceholder get() = placeholder
    val attachmentSurface get() = neutralSurface
    val attachmentText get() = detail
    val attachmentDetail get() = secondary
    val attachmentBorder get() = fieldBorder
    val success get() = color(0xFF2F6F4F, 0xFF84C9A3)
    val neutral get() = secondary
    val promptText get() = primary
}
