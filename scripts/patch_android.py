#!/usr/bin/env python3
"""Modifica i file Android generati da `flutter create`.

Riporta qui tutte le modifiche che prima faceva codemagic.yaml:
nome dell'app, permessi, servizio notifiche, icona notifica, Wear OS,
compileSdk 36 per le librerie, desugaring, Java 17, firma fissa, lint.

Uso: python3 scripts/patch_android.py telefono|orologio
"""
import re
import sys
from pathlib import Path

VARIANTE = sys.argv[1] if len(sys.argv) > 1 else "telefono"
if VARIANTE not in ("telefono", "orologio"):
    sys.exit(f"Variante sconosciuta: {VARIANTE}")

ANDROID = Path("android")
MANIFEST = ANDROID / "app/src/main/AndroidManifest.xml"
RES = ANDROID / "app/src/main/res"


def leggi(p: Path) -> str:
    return p.read_text(encoding="utf-8")


def scrivi(p: Path, testo: str) -> None:
    p.write_text(testo, encoding="utf-8")


def primo_esistente(*percorsi: str) -> Path:
    for p in percorsi:
        if Path(p).exists():
            return Path(p)
    sys.exit(f"Nessuno di questi file esiste: {percorsi}")


def sostituisci_uno(testo: str, schema: str, nuovo: str, cosa: str, flags=0) -> str:
    risultato, n = re.subn(schema, nuovo, testo, count=1, flags=flags)
    if n == 0:
        sys.exit(f"ERRORE patch: non trovato '{cosa}'")
    return risultato


# ---------------------------------------------------------------------------
# 1) build.gradle di progetto: compileSdk 36 per tutte le librerie
# ---------------------------------------------------------------------------
radice = primo_esistente("android/build.gradle.kts", "android/build.gradle")
testo = leggi(radice)
if "alzaCompileSdk" not in testo and "compileSdkVersion 36" not in testo:
    if radice.suffix == ".kts":
        testo += '''

// Alcuni pacchetti (file_picker, share_plus...) sono compilati con un Android
// più vecchio di quello richiesto dalle librerie nuove: si alza per tutti.
subprojects {
    fun alzaCompileSdk() {
        try {
            val android = extensions.findByName("android")
            if (android != null && plugins.hasPlugin("com.android.library")) {
                android.javaClass.getMethod("compileSdkVersion", Int::class.java).invoke(android, 36)
            }
        } catch (e: Exception) {
            println("compileSdk non modificato per " + name + ": " + e)
        }
    }
    if (state.executed) alzaCompileSdk() else afterEvaluate { alzaCompileSdk() }
}
'''
    else:
        testo += '''

subprojects {
    afterEvaluate { project ->
        if (project.plugins.hasPlugin("com.android.library")) {
            project.android { compileSdkVersion 36 }
        }
    }
}
'''
    scrivi(radice, testo)
print(f"OK compileSdk 36 librerie ({radice})")

# ---------------------------------------------------------------------------
# 2) build.gradle dell'app: firma, desugaring, Java 17, lint
# ---------------------------------------------------------------------------
app = primo_esistente("android/app/build.gradle.kts", "android/app/build.gradle")
testo = leggi(app)
kts = app.suffix == ".kts"

if kts:
    # Lettura di key.properties (scritto dal workflow) prima del blocco android
    testo = sostituisci_uno(
        testo,
        r"^android \{",
        '''// key.properties (scritto dal workflow) letto riga per riga, senza import:
// nel DSL Kotlin "java." punta all'estensione Gradle e non al pacchetto Java.
val keyProps: Map<String, String> = rootProject.file("key.properties").let { f ->
    if (f.exists()) {
        f.readLines()
            .filter { it.contains("=") }
            .associate { it.substringBefore("=").trim() to it.substringAfter("=").trim() }
    } else {
        emptyMap()
    }
}

android {
    signingConfigs {
        create("release") {
            storeFile = file(keyProps["storeFile"] ?: "upload-keystore.jks")
            storePassword = keyProps["storePassword"]
            keyAlias = keyProps["keyAlias"]
            keyPassword = keyProps["keyPassword"]
        }
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
''',
        "android { (app kts)",
        flags=re.M,
    )
    testo = testo.replace('signingConfigs.getByName("debug")', 'signingConfigs.getByName("release")')
    testo = sostituisci_uno(
        testo,
        r"compileOptions \{",
        "compileOptions {\n        isCoreLibraryDesugaringEnabled = true",
        "compileOptions (kts)",
    )
    testo += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
else:
    testo = sostituisci_uno(
        testo,
        r"^android \{",
        '''def keyProps = new Properties()
def keyPropsFile = rootProject.file("key.properties")
if (keyPropsFile.exists()) {
    keyPropsFile.withInputStream { keyProps.load(it) }
}

android {
    signingConfigs {
        release {
            storeFile file(keyProps["storeFile"] ?: "upload-keystore.jks")
            storePassword keyProps["storePassword"]
            keyAlias keyProps["keyAlias"]
            keyPassword keyProps["keyPassword"]
        }
    }

    lintOptions {
        checkReleaseBuilds false
        abortOnError false
    }
''',
        "android { (app groovy)",
        flags=re.M,
    )
    testo = re.sub(r"signingConfig\s*=?\s*signingConfigs\.debug", "signingConfig signingConfigs.release", testo)
    testo = sostituisci_uno(
        testo,
        r"compileOptions \{",
        "compileOptions {\n        coreLibraryDesugaringEnabled true",
        "compileOptions (groovy)",
    )
    testo += '\ndependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.1.4"\n}\n'

# Health Connect richiede almeno Android 8 (API 26).
testo, n_min = re.subn(r"minSdk\s*=\s*[^\n]+", "minSdk = 26", testo, count=1)
if n_min == 0:
    testo, n_min = re.subn(r"minSdkVersion\s+[^\n]+", "minSdkVersion 26", testo, count=1)
print(f"OK minSdk 26 ({n_min})")

testo = testo.replace("VERSION_1_8", "VERSION_17").replace("VERSION_11", "VERSION_17")
testo = re.sub(r"(jvmTarget\s*=\s*)[\"'][0-9.]+[\"']", r'\1"17"', testo)
testo = testo.replace("JvmTarget.JVM_11", "JvmTarget.JVM_17")
scrivi(app, testo)

if 'getByName("release")' not in testo and "signingConfigs.release" not in testo:
    sys.exit("ERRORE patch: la build release non usa la firma release")
print(f"OK firma fissa, desugaring, Java 17, lint ({app})")

# ---------------------------------------------------------------------------
# 3) AndroidManifest
# ---------------------------------------------------------------------------
m = leggi(MANIFEST)

etichetta = "Gymapp Orologio" if VARIANTE == "orologio" else "Gymapp"
m = re.sub(r'android:label="[^"]*"', f'android:label="{etichetta}"', m, count=1)


def aggiungi_permesso(manifest: str, nome: str) -> str:
    if f'android:name="{nome}"' in manifest:
        return manifest
    return manifest.replace(
        "<application", f'<uses-permission android:name="{nome}"/>\n    <application', 1
    )


if VARIANTE == "telefono":
    for perm in (
        "android.permission.INTERNET",
        "android.permission.CAMERA",
        "android.permission.FOREGROUND_SERVICE",
        "android.permission.FOREGROUND_SERVICE_SPECIAL_USE",
        "android.permission.POST_NOTIFICATIONS",
        "android.permission.RECEIVE_BOOT_COMPLETED",
        # Health Connect: passi, peso, allenamenti (WORKOUT porta con sé distanza e calorie).
        "android.permission.health.READ_STEPS",
        "android.permission.health.READ_WEIGHT",
        "android.permission.health.READ_EXERCISE",
        "android.permission.health.WRITE_EXERCISE",
        "android.permission.health.READ_DISTANCE",
        "android.permission.health.WRITE_DISTANCE",
        "android.permission.health.READ_TOTAL_CALORIES_BURNED",
        "android.permission.health.WRITE_TOTAL_CALORIES_BURNED",
        "android.permission.health.READ_ACTIVE_CALORIES_BURNED",
        "android.permission.health.WRITE_ACTIVE_CALORIES_BURNED",
    ):
        m = aggiungi_permesso(m, perm)

    # Health Connect: l'app deve saper mostrare il perché dei permessi,
    # altrimenti la finestra dei permessi non si apre.
    if "ACTION_SHOW_PERMISSIONS_RATIONALE" not in m:
        m = m.replace(
            "</activity>",
            '''    <intent-filter>
                <action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"/>
            </intent-filter>
        </activity>
        <activity-alias
            android:name="ViewPermissionUsageActivity"
            android:exported="true"
            android:targetActivity=".MainActivity"
            android:permission="android.permission.START_VIEW_PERMISSION_USAGE">
            <intent-filter>
                <action android:name="android.intent.action.VIEW_PERMISSION_USAGE"/>
                <category android:name="android.intent.category.HEALTH_PERMISSIONS"/>
            </intent-filter>
        </activity-alias>''',
            1,
        )
    if "com.google.android.apps.healthdata" not in m:
        m = m.replace(
            "<application",
            '<queries>\n        <package android:name="com.google.android.apps.healthdata"/>\n    </queries>\n    <application',
            1,
        )

    if "flutterlocalnotifications.ForegroundService" not in m:
        m = m.replace(
            "</application>",
            '''    <service android:name="com.dexterous.flutterlocalnotifications.ForegroundService" android:exported="false" android:stopWithTask="true" android:foregroundServiceType="specialUse">
            <property android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE" android:value="Cronometro di allenamento"/>
        </service>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
    </application>''',
            1,
        )
else:
    if "android.hardware.type.watch" not in m:
        m = m.replace(
            "<application",
            '<uses-feature android:name="android.hardware.type.watch"/>\n    <application',
            1,
        )
    if "wearable.standalone" not in m:
        m = re.sub(
            r"(<application[^>]*>)",
            r'''\1
        <uses-library android:name="com.google.android.wearable" android:required="false"/>
        <meta-data android:name="com.google.android.wearable.standalone" android:value="false"/>''',
            m,
            count=1,
        )

scrivi(MANIFEST, m)
print(f"OK manifest ({VARIANTE}, etichetta '{etichetta}')")

# ---------------------------------------------------------------------------
# 4) Icona e risorse della notifica (solo telefono)
# ---------------------------------------------------------------------------
if VARIANTE == "telefono":
    (RES / "drawable").mkdir(parents=True, exist_ok=True)
    (RES / "raw").mkdir(parents=True, exist_ok=True)
    scrivi(
        RES / "drawable/ic_stat_gym.xml",
        '''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M20.57,14.86L22,13.43L20.57,12L17,15.57L8.43,7L12,3.43L10.57,2L9.14,3.43L7.71,2L5.57,4.14L4.14,2.71L2.71,4.14l1.43,1.43L2,7.71l1.43,1.43L2,10.57L3.43,12L7,8.43L15.57,17L12,20.57L13.43,22l1.43,-1.43L16.29,22l2.14,-2.14l1.43,1.43l1.43,-1.43l-1.43,-1.43L22,16.29z"/>
</vector>
''',
    )
    scrivi(
        RES / "raw/keep.xml",
        '''<?xml version="1.0" encoding="utf-8"?>
<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/ic_stat_gym,@mipmap/ic_launcher" />
''',
    )
    print("OK icona notifica")

# ---------------------------------------------------------------------------
# 5) MainActivity come FlutterFragmentActivity (serve a Health Connect)
# ---------------------------------------------------------------------------
if VARIANTE == "telefono":
    for att in (ANDROID / "app/src/main").rglob("MainActivity.*"):
        t = leggi(att)
        t2 = t.replace("io.flutter.embedding.android.FlutterActivity", "io.flutter.embedding.android.FlutterFragmentActivity")
        t2 = re.sub(r"\bFlutterActivity\(\)", "FlutterFragmentActivity()", t2)
        t2 = re.sub(r"extends FlutterActivity\b", "extends FlutterFragmentActivity", t2)
        if t2 != t:
            scrivi(att, t2)
            print(f"OK {att.name} -> FlutterFragmentActivity")

# ---------------------------------------------------------------------------
# 6) Widget "Passi" per la schermata Home (solo telefono, plugin home_widget)
# ---------------------------------------------------------------------------
if VARIANTE == "telefono":
    attivita = next((a for a in (ANDROID / "app/src/main").rglob("MainActivity.kt")), None)
    if attivita is None:
        sys.exit("MainActivity.kt non trovata: serve per il widget dei passi")
    pacchetto = re.search(r"^package\s+([\w.]+)", leggi(attivita), re.M).group(1)
    scrivi(
        attivita.parent / "PassiWidget.kt",
        f"""package {pacchetto}

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.ColorStateList
import android.graphics.Color
import android.os.Build
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Passi di oggi: i dati li scrive l'app ogni volta che legge Health Connect. */
class PassiWidget : HomeWidgetProvider() {{
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {{
        val accento = try {{
            Color.parseColor(widgetData.getString("accento", "#A6E83A"))
        }} catch (e: Exception) {{
            Color.parseColor("#A6E83A")
        }}
        val perc = widgetData.getString("passi_perc", "0")?.toIntOrNull() ?: 0
        for (id in appWidgetIds) {{
            val v = RemoteViews(context.packageName, R.layout.passi_widget)
            v.setTextViewText(R.id.passi_numero, widgetData.getString("passi_testo", "—"))
            v.setTextViewText(R.id.passi_sotto, widgetData.getString("passi_sotto", "Apri GymApp per aggiornare"))
            v.setTextViewText(R.id.passi_ora, widgetData.getString("passi_ora", ""))
            v.setTextColor(R.id.passi_titolo, accento)
            v.setProgressBar(R.id.passi_barra, 100, perc, false)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {{
                v.setColorStateList(R.id.passi_barra, "setProgressTintList", ColorStateList.valueOf(accento))
            }}
            v.setOnClickPendingIntent(R.id.passi_radice, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java))
            appWidgetManager.updateAppWidget(id, v)
        }}
    }}
}}
""",
    )
    for cartella in ("layout", "xml", "drawable"):
        (RES / cartella).mkdir(parents=True, exist_ok=True)
    scrivi(
        RES / "drawable/passi_widget_sfondo.xml",
        """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#F2141719"/>
    <corners android:radius="22dp"/>
    <stroke android:width="1dp" android:color="#2A2F33"/>
</shape>
""",
    )
    scrivi(
        RES / "layout/passi_widget.xml",
        """<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/passi_radice"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:orientation="vertical"
    android:gravity="center_vertical"
    android:padding="14dp"
    android:background="@drawable/passi_widget_sfondo">
    <TextView
        android:id="@+id/passi_titolo"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:text="PASSI OGGI"
        android:textColor="#A6E83A"
        android:textSize="11sp"
        android:textStyle="bold"
        android:letterSpacing="0.12"/>
    <TextView
        android:id="@+id/passi_numero"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:text="—"
        android:textColor="#F4F5F6"
        android:textSize="30sp"
        android:textStyle="bold"
        android:maxLines="1"/>
    <ProgressBar
        android:id="@+id/passi_barra"
        style="@android:style/Widget.ProgressBar.Horizontal"
        android:layout_width="match_parent"
        android:layout_height="6dp"
        android:layout_marginTop="6dp"
        android:max="100"
        android:progress="0"
        android:progressTint="#A6E83A"
        android:progressBackgroundTint="#33FFFFFF"/>
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="6dp"
        android:orientation="horizontal">
        <TextView
            android:id="@+id/passi_sotto"
            android:layout_width="0dp"
            android:layout_weight="1"
            android:layout_height="wrap_content"
            android:text="Apri GymApp per aggiornare"
            android:textColor="#9AA0A6"
            android:textSize="11sp"
            android:maxLines="1"
            android:ellipsize="end"/>
        <TextView
            android:id="@+id/passi_ora"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:text=""
            android:textColor="#6B7177"
            android:textSize="10sp"/>
    </LinearLayout>
</LinearLayout>
""",
    )
    scrivi(
        RES / "xml/passi_widget_info.xml",
        """<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="160dp"
    android:minHeight="90dp"
    android:targetCellWidth="2"
    android:targetCellHeight="1"
    android:minResizeWidth="110dp"
    android:minResizeHeight="70dp"
    android:resizeMode="horizontal|vertical"
    android:updatePeriodMillis="0"
    android:initialLayout="@layout/passi_widget"
    android:previewLayout="@layout/passi_widget"
    android:widgetCategory="home_screen"/>
""",
    )
    m = leggi(MANIFEST)
    if ".PassiWidget" not in m:
        m = m.replace(
            "</application>",
            """    <receiver android:name=".PassiWidget" android:exported="true" android:label="Passi GymApp">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/passi_widget_info"/>
        </receiver>
    </application>""",
            1,
        )
        scrivi(MANIFEST, m)
    print(f"OK widget passi ({pacchetto})")

print("=== Patch Android completate ===")
