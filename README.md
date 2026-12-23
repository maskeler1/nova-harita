# NOVA Harita

NOVA'nın harita oyunu denemesi. Ekranın tamamı dünya haritası: 167 ülkeden birini seçersin, komşularına saldırıp toprak alırsın, haritanın renkleri değişir. Para her zaman kendi ülkenin parasıyla görünür.

Eski NOVA (`Yeni-ufuklar`) olduğu gibi duruyor; bu ayrı bir uygulama.

## Nasıl oynanır

- **Bütçe:** ekonomiye verdiğin pay kasada birikir ve ülkeyi büyütür, orduya verdiğin pay her gün asker olur.
- **Asker topla:** kasadaki paranın dörtte biriyle hemen asker alırsın.
- **Saldır:** haritadan bir komşu seç. Panel kazanma şansını, süreyi ve kaybını gösterir. Cephe çizgisi her gün ilerler.
- **Barış / İttifak:** barışta yarısından fazlasını aldığın yer sende kalır, kaybeden tazminat öder. Müttefikler saldırıya uğrayana yardım eder.
- **Geliştir:** kasadaki parayla ordu, ekonomi ve kale seviyesi alırsın.
- **Hedef:** dünya ekonomisinin yarısı. Zorluk: Kolay, Normal, Zor.
- Yapay zekâ ülkeleri de birbirine saldırır; harita sürekli değişir.

## İndirme

Ana daldaki son derleme **Releases → son-surum** sayfasındadır:
- `NOVA-Harita-Windows.zip`: açıp `NOVA-Harita.exe`'yi çalıştır.
- `NOVA-Harita-Android.apk`: telefona indirip kur. Kendi imzanla imzalamak için `docs/ANDROID-IMZA.md`.

## Geliştirme

- Motor: Godot 4.5 (GDScript, Compatibility görüntüleyici).
- `tools/build-data.mjs`: 167 ülke verisini eski NOVA'dan, sınırları Natural Earth'ten (world-atlas) alır; `data/` ve `flags/` dosyalarını üretir.
- `tools/fetch-fx.mjs`: döviz kurları (Avrupa Merkez Bankası + Dünya Bankası) → `data/fx.json`.
- Testler: `godot --headless --path . res://tests/test_runner.tscn`

Kullanılan kaynaklar ve lisansları: `THIRD_PARTY.md` ve `licenses/`.
