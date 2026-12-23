# NOVA Harita

NOVA'nın harita oyunu denemesi. Ekranın tamamı dünya haritası: 167 ülkeden birini seçersin, komşularına saldırıp toprak alırsın, haritanın renkleri değişir. Para her zaman kendi ülkenin parasıyla görünür.

Eski NOVA (`Yeni-ufuklar`) olduğu gibi duruyor; bu ayrı bir uygulama.

## Nasıl oynanır

- **Bütçe:** ekonomiye verdiğin pay kasada birikir ve ülkeyi büyütür, orduya verdiğin pay her gün asker olur.
- **Asker topla:** kasadaki paranın dörtte biriyle hemen asker alırsın.
- **Saldır:** haritadan bir komşu seç. Panel kazanma şansını, süreyi ve kaybını gösterir. Cephe çizgisi her gün ilerler.
- **Barış / İttifak:** savaştığın ülkeye barış teklif edersin, diğerleriyle ittifak kurarsın.
- Yapay zekâ ülkeleri de birbirine saldırır; harita sürekli değişir.

## İndirme

Her derleme GitHub Actions'da yapılır. **Actions → Build → son çalışma → Artifacts** altında:
- `NOVA-Harita-Windows` (Windows .exe)
- `NOVA-Harita-Android` (Android .apk, deneme imzalı)
- `ekran-goruntuleri`

## Geliştirme

- Motor: Godot 4.5 (GDScript, Compatibility görüntüleyici).
- `tools/build-data.mjs`: 167 ülke verisini eski NOVA'dan, sınırları Natural Earth'ten (world-atlas) alır; `data/` ve `flags/` dosyalarını üretir.
- `tools/fetch-fx.mjs`: döviz kurları (Avrupa Merkez Bankası + Dünya Bankası) → `data/fx.json`.
- Testler: `godot --headless --path . res://tests/test_runner.tscn`

Kaynaklar: Natural Earth (world-atlas), mledoze/countries (world-countries), flag-icons (MIT), Inter ve Space Grotesk yazı tipleri (OFL).
