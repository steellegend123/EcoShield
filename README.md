# EcoShield AI
EcoShield AI is an Agricultural Land Information System.

Built with **Godot 4.7**, EcoShield AI analyzes grassland photos and reports ecological health, soil moisture, fire risk, and seed vitality.

## Features
* Analyze a photo selected from the gallery or captured with the camera on Android.
* Analyze a photo selected from disk on Windows.
* Keep the SambaNova API key in the app's local user configuration instead of embedding it in the exported app.

## Build for Android
The **Build Android APK** GitHub Actions workflow runs on pushes to `main` or can be started manually from the repository's **Actions** tab. It uses Godot's release export template, compresses native libraries in the APK, and signs it with a temporary test key before uploading the `EcoShieldAI-Android-APK` workflow artifact for 90 days. Download it from the completed workflow run. The APK is stored as a workflow artifact, not committed to the Git repository. This build is for testing and sideloading, not Play Store distribution; the temporary signing key means each build cannot update an APK installed from a previous run.
The **Build Android APK** GitHub Actions workflow runs on pushes to `main` or can be started manually from the repository's **Actions** tab. It uses Godot's release export template, compresses native libraries in the APK, and signs it with a temporary test key before uploading the `EcoShieldAI-Android-APK` workflow artifact for 90 days. The optimized APK is also checked in at `execut/phn/EcoShieldAI.apk`. This build is for testing and sideloading, not Play Store distribution; the temporary signing key means a newly generated APK cannot update an installation from a previous run.

To export locally, open the project in Godot 4.7, install its Android export templates, configure Android SDK platform 36 and build-tools 36.1.0, then export the **Android** preset to `execut/phn/EcoShieldAI.apk`. The preset exports unsigned; sign it with your own key for distribution or use.

The Android package ID is `com.steellegend123.ecoshieldai`. On first scan, enter a SambaNova API key; it is saved in the app's private `user://config.cfg` file on that device.
