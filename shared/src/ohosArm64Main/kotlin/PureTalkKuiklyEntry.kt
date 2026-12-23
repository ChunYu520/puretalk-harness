import kotlin.experimental.ExperimentalNativeApi
import kotlin.native.CName

// Keep the native app independent of the generated Kotlin export table layout.
@OptIn(ExperimentalNativeApi::class)
@CName("puretalk_init_kuikly")
fun pureTalkInitKuikly(): Int = initKuikly()
