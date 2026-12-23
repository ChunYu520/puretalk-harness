$ErrorActionPreference='Stop'
$cache="$env:USERPROFILE/.gradle/caches/modules-2/files-2.1"
$libs=foreach($item in 'org.jetbrains.kotlin/kotlin-compiler-embeddable/1.9.22','org.jetbrains.kotlin/kotlin-stdlib/1.9.22','org.jetbrains.kotlin/kotlin-script-runtime/1.9.22','org.jetbrains.kotlin/kotlin-reflect','org.jetbrains.intellij.deps/trove4j','org.jetbrains/annotations','org.jetbrains.kotlinx/kotlinx-serialization-core-jvm/1.6.3','org.jetbrains.kotlinx/kotlinx-serialization-json-jvm/1.6.3'){
  if(Test-Path "$cache/$item"){(Get-ChildItem "$cache/$item" -Recurse -Filter *.jar | Select-Object -First 1).FullName}
}
$cp=$libs -join ';'
$java='C:/Program Files/Java/jdk-17/bin/java.exe'
$model='shared/src/commonMain/kotlin/io/github/yukiykchen/dsh/model'
& $java -cp $cp org.jetbrains.kotlin.cli.jvm.K2JVMCompiler -no-stdlib -no-reflect -cp $cp "$model/DshInlineComponents.kt" "$model/DshStudyComponents.kt" "$model/RunTable.kt" scripts/local-python/CheckCards.kt -d .hvigor/cards104.jar
if($LASTEXITCODE){exit $LASTEXITCODE}
& $java -cp ".hvigor/cards104.jar;$cp" io.github.yukiykchen.dsh.model.CheckCardsKt
exit $LASTEXITCODE
