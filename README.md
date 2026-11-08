# SMART BMS Patch

Patch non officiel de l'application Android **SMART BMS 4.0.52** (`com.inuker.bluetooth.daliy`) pour pouvoir l'utiliser **en Bluetooth, sans connexion internet**.

> ⚠️ Projet non affilié à l'éditeur de l'application. Utilisation à vos risques : l'appli pilote un BMS de batterie, vérifiez ce que vous modifiez.

## Pourquoi

L'appli d'origine ne fonctionne pas hors ligne, alors que le mode « Suivi local » passe uniquement par Bluetooth :

- **Écran blanc sans internet** : au démarrage, l'appli attend une réponse de son serveur avant d'afficher le menu. Sans réseau, cette réponse n'arrive jamais et l'appli reste bloquée.
- **Fenêtre « nouvelle version »** qui renvoie vers le Play Store.
- **GPS et localisation obligatoires** pour scanner en Bluetooth, même sur Android 12 et plus, où ce n'est plus nécessaire.

## Ce que fait le patch

| Changement | Où |
|---|---|
| Démarrage direct sur le menu, sans appel au serveur | `FirstActivity.onResume()` |
| Vérification de version désactivée | `SelectControlModeActivity.chackapptohttp()` |
| Android 12+ : plus de GPS obligatoire | `WelcomeActivity.isOpenGPSServer()`, `SelectControlModeActivity.isOpenGPSServer()` |
| Android 12+ : seules les permissions Bluetooth sont demandées | `SelectControlModeActivity.onCreate()` + `neverForLocation` sur `BLUETOOTH_SCAN` |
| Nouveau package `com.inuker.bluetooth.daliy.patch`, nommé « SMART BMS Patch » | `AndroidManifest.xml` |

Grâce au nouveau package, **l'appli patchée s'installe à côté de l'officielle** sans la remplacer.

## Limites

- **Mode « Surveillance à distance » (cloud)** : non testé. Le serveur peut refuser une appli dont la signature ou le package diffère. Gardez l'appli officielle pour ce mode.
- **Android 11 et plus ancien** : la localisation reste obligatoire. C'est le système qui l'impose pour le Bluetooth Low Energy.
- **ARM 64 bits uniquement** : seules les bibliothèques natives `arm64-v8a` sont incluses, comme dans l'XAPK d'origine.
- Le patch est écrit pour la version **4.0.52**. Sur une autre version, le diff smali ne s'appliquera probablement pas.

## Installation

1. Récupérez l'APK dans les [Releases](../../releases), ou construisez-le vous-même (voir plus bas).
2. Installez-le : ouvrez le fichier sur le téléphone, ou utilisez `adb install SMART-BMS-Patch-4.0.52.apk`.
3. Sur Android 12+, vous pouvez laisser le GPS éteint et refuser la permission de localisation.

## Construire l'APK

### Prérequis

- Windows avec PowerShell 5.1 ou plus récent
- Java dans le `PATH` (testé avec Java 27)
- Git dans le `PATH` (pour `git apply`)
- L'XAPK **SMART BMS 4.0.52**, à récupérer vous-même (par exemple sur APKPure). Il n'est pas fourni ici.

### Build

```powershell
.\build.ps1 -Xapk "C:\chemin\SMART+BMS_4.0.52_APKPure.xapk"
```

`-Xapk` accepte aussi un dossier contenant les split APK déjà extraits (`com.inuker.bluetooth.daliy.apk`, `config.*.apk`).

Le résultat est dans `out\SMART-BMS-Patch-4.0.52.apk`.

Au premier lancement, le script télécharge ces outils dans `tools\` :
[Apktool](https://github.com/iBotPeaches/Apktool) 3.0.3,
[APKEditor](https://github.com/REAndroid/APKEditor) 1.4.9,
[uber-apk-signer](https://github.com/patrickfav/uber-apk-signer) 1.3.0.

### Étapes du script

1. Extraction des split APK de l'XAPK
2. Fusion en un seul APK (APKEditor)
3. Décompilation (apktool)
4. Application de `patches/smali.diff`
5. Modification du manifest (package, authorities, nom, `neverForLocation`)
6. Reconstruction (apktool), zipalign et signature (uber-apk-signer)

### Signature

Par défaut, l'APK est signé avec la **clé debug publique** fournie avec uber-apk-signer. C'est pratique, mais n'importe qui peut signer avec cette clé. Pour distribuer l'APK, utilisez votre propre keystore :

```powershell
keytool -genkeypair -v -keystore moi.jks -alias moi -keyalg RSA -keysize 2048 -validity 10000
.\build.ps1 -Xapk ... -Keystore .\moi.jks -KsAlias moi -KsPass <motdepasse>
```

Android refuse de mettre à jour une appli signée avec une autre clé. Si vous changez de clé, il faut désinstaller l'ancienne version, ce qui efface ses données.

## Contenu du dépôt

```
build.ps1            script de build
patches/smali.diff   modifications du code (smali)
```

Ce dépôt ne contient **ni code ni binaire** de l'application d'origine, seulement les différences à appliquer.
