# Android sürümünü kendi imzanla imzalamak

GitHub'daki derleme şimdilik Android uygulamasını **deneme imzasıyla** imzalıyor. Bu imzayla uygulama telefona kurulabilir ama Google Play'e yüklenemez. Kendi imzanı eklersen derleme her seferinde senin imzanla imzalanır.

İmza anahtarı sana aittir. Kaybedersen aynı uygulamayı bir daha güncelleyemezsin, bu yüzden dosyayı ve şifreyi güvenli bir yerde sakla ve kimseyle paylaşma.

## 1. Anahtarı oluştur (bir kez)

Bilgisayarında Java kuruluysa:

```
keytool -genkeypair -v -keystore nova-harita.keystore -alias novaharita -keyalg RSA -keysize 2048 -validity 10000
```

Komut senden bir şifre ve birkaç bilgi ister.

## 2. GitHub'a gizli değer olarak ekle

Depoda **Settings → Secrets and variables → Actions → New repository secret** ile üç değer ekle:

| Ad | Değer |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `base64 -w0 nova-harita.keystore` komutunun çıktısı (Windows'ta: `certutil -encode` ile oluşan dosyanın içi, başlık satırları olmadan) |
| `ANDROID_KEYSTORE_ALIAS` | `novaharita` |
| `ANDROID_KEYSTORE_PASSWORD` | Anahtarın şifresi |

## 3. Sonuç

Bir sonraki derlemede Android işi bu üç değeri görür ve `NOVA-Harita-Android.apk` dosyasını senin imzanla imzalar. Değerler yoksa deneme imzası kullanılmaya devam eder.

Google Play için ayrıca `.aab` paketi gerekir. Bu, Godot'nun Gradle ile derleme seçeneğini ister ve henüz kurulu değildir.
