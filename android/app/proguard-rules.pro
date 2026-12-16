# Keep NYRO Android MediaStore bridge & MainActivity entrypoints
-keep class dev.nyro.musicplayer.MainActivity { *; }
-keep class dev.nyro.musicplayer.NyroMediaPlugin { *; }

# Keep audio_service manifest-declared service and media button receiver
-keep class com.ryanheise.audioservice.** { *; }

# Flutter embedding references optional Play Core deferred-component classes not used by NYRO
-dontwarn com.google.android.play.core.**
