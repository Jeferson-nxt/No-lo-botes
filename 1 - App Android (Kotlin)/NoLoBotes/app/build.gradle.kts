import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.google.devtools.ksp")
}
// La clave de Google Maps no va en el repositorio: se lee de local.properties o de la variable MAPS_API_KEY.
val mapsApiKey: String = run {
    val file = rootProject.file("local.properties")
    val fromFile = if (file.exists()) Properties().apply { file.inputStream().use { load(it) } }.getProperty("MAPS_API_KEY") else null
    (fromFile ?: System.getenv("MAPS_API_KEY") ?: "").trim()
}

android {
    namespace = "com.nolobotes"
    compileSdk = 35
    defaultConfig {
        applicationId = "com.nolobotes"
        minSdk = 26
        targetSdk = 35
        versionCode = 6
        versionName = "0.6.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // API pública de recetas (GET, JSON). Clave de prueba "1" permitida para uso educativo.
        buildConfigField("String", "RECIPES_BASE_URL", "\"https://www.themealdb.com/api/json/v1/1/\"")
        // Servidor propio (NoLoBotes_Servidor). 10.0.2.2 es la PC vista desde el emulador.
        // Otro destino: .\gradlew.bat assembleDebug -Pnolobotes.servidor=http://localhost:3000/api/
        val servidor = (project.findProperty("nolobotes.servidor") as String?) ?: "http://10.0.2.2:3000/api/"
        buildConfigField("String", "SERVER_BASE_URL", "\"$servidor\"")
        // Firebase Authentication, proyecto nolobotes-4026a (el mismo que FIREBASE_PROJECT_ID en el .env del servidor).
        // El apiKey de Firebase no es un secreto: viaja en cada APK e identifica al proyecto, no autoriza nada.
        buildConfigField("String", "FIREBASE_API_KEY", "\"AIzaSyCt-EimoTVtiaWgL4dN496WFPnhJebjyns\"")
        buildConfigField("String", "FIREBASE_APP_ID", "\"1:786617104856:android:26a6c9bf47995418a41aad\"")
        buildConfigField("String", "FIREBASE_PROJECT_ID", "\"nolobotes-4026a\"")
        buildConfigField("String", "FIREBASE_SENDER_ID", "\"786617104856\"")
        // El mapa necesita la clave en el manifiesto; la bandera deja que la pantalla avise si falta.
        manifestPlaceholders["MAPS_API_KEY"] = mapsApiKey
        buildConfigField("boolean", "MAPS_KEY_SET", mapsApiKey.isNotBlank().toString())
    }
    buildFeatures { compose = true; buildConfig = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    packaging { resources.excludes += "/META-INF/{AL2.0,LGPL2.1}" }
    // MigrationTestHelper lee los esquemas exportados por Room.
    sourceSets { getByName("androidTest").assets.srcDir("$projectDir/schemas") }
}
ksp { arg("room.schemaLocation", "$projectDir/schemas") }
dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.04.01"))
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    debugImplementation("androidx.compose.ui:ui-tooling")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.0")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.9.0")
    implementation("androidx.lifecycle:lifecycle-viewmodel-ktx:2.9.0")
    implementation("androidx.lifecycle:lifecycle-viewmodel-savedstate:2.9.0")
    implementation("androidx.navigation:navigation-compose:2.8.9")
    implementation("androidx.room:room-runtime:2.7.1")
    implementation("androidx.room:room-ktx:2.7.1")
    ksp("androidx.room:room-compiler:2.7.1")
    implementation("androidx.datastore:datastore-preferences:1.1.4")
    implementation("androidx.work:work-runtime-ktx:2.10.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("com.squareup.retrofit2:retrofit:2.11.0")
    implementation("com.squareup.retrofit2:converter-gson:2.11.0")
    implementation("com.squareup.okhttp3:logging-interceptor:4.12.0")
    implementation("io.coil-kt:coil-compose:2.7.0")
    // Geolocalización (sprint 0.4.0): mapa en Compose y proveedor fusionado de ubicación.
    implementation("com.google.maps.android:maps-compose:6.6.0")
    implementation("com.google.android.gms:play-services-maps:19.2.0")
    // Mapa sin clave (OpenStreetMap) cuando no hay MAPS_API_KEY.
    implementation("org.osmdroid:osmdroid-android:6.1.20")
    implementation("com.google.android.gms:play-services-location:21.3.0")
    // Ingreso con Firebase Authentication (RF-23).
    implementation(platform("com.google.firebase:firebase-bom:33.13.0"))
    implementation("com.google.firebase:firebase-auth")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.10.2")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.10.2")
    testImplementation("com.squareup.okhttp3:mockwebserver:4.12.0")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test:rules:1.6.1")
    androidTestImplementation("androidx.test:core-ktx:1.6.1")
    androidTestImplementation("androidx.room:room-testing:2.7.1")
    androidTestImplementation("com.squareup.okhttp3:mockwebserver:4.12.0")
    androidTestImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.10.2")
}
