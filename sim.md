# Simülasyon raporu (v0.1.0)

## 1. Oyuncu hiçbir şey yapmazsa dünya (5 tohum × 3 yıl, oyuncu Türkiye)

| tohum | yıl | yaşayan ülke | el değiştiren (toplam) | en büyük imparatorluk | açık cephe | Türkiye toprağı | Türkiye'ye saldırı |
|---|---|---|---|---|---|---|---|
| 1 | 1 | 117 | 51 | ABD (5 ülke) | 1 | 1 | 0 |
| 1 | 2 | 93 | 80 | İtalya (8 ülke) | 0 | 1 | 0 |
| 1 | 3 | 74 | 108 | Almanya (8 ülke) | 3 | 1 | 0 |
| 2 | 1 | 130 | 37 | Rusya (5 ülke) | 3 | 1 | 0 |
| 2 | 2 | 96 | 81 | Rusya (9 ülke) | 2 | 1 | 0 |
| 2 | 3 | 76 | 112 | Hindistan (9 ülke) | 0 | 1 | 0 |
| 3 | 1 | 132 | 37 | Almanya (4 ülke) | 1 | 1 | 0 |
| 3 | 2 | 108 | 67 | Almanya (6 ülke) | 1 | 1 | 0 |
| 3 | 3 | 88 | 93 | Hindistan (8 ülke) | 1 | 1 | 0 |
| 4 | 1 | 136 | 34 | Hindistan (4 ülke) | 1 | 1 | 0 |
| 4 | 2 | 103 | 75 | Çin (5 ülke) | 1 | 1 | 0 |
| 4 | 3 | 85 | 104 | Hindistan (8 ülke) | 3 | 1 | 0 |
| 5 | 1 | 120 | 51 | Almanya (5 ülke) | 2 | 1 | 0 |
| 5 | 2 | 100 | 81 | Almanya (7 ülke) | 1 | 1 | 0 |
| 5 | 3 | 82 | 104 | ABD (7 ülke) | 1 | 1 | 0 |

## 2. Başlangıç ekonomisi (bütçe %60 ekonomi)

| ülke | günlük gelir ($) | kasaya net/gün ($) | asker | asker maliyeti ($) | 1. yıl sonunda asker | 1. yıl sonunda kasa ($) |
|---|---|---|---|---|---|---|
| ABD | 4,2 Mr | 2,4 Mr | 1,3 Mn | 37,5 B | 17,7 Mn | 723 Mr |
| Çin | 2,7 Mr | 1,5 Mr | 2 Mn | 10,9 B | 38 Mn | 467 Mr |
| Hindistan | 542 Mn | 300 Mn | 1,5 Mn | 6,9 B | 12,9 Mn | 89,5 Mr |
| Almanya | 692 Mn | 403 Mn | 184 B | 27,4 B | 3,9 Mn | 121 Mr |
| Türkiye | 219 Mn | 120 Mn | 355 B | 12,5 B | 2,9 Mn | 35,8 Mr |
| Brezilya | 312 Mn | 179 Mn | 360 B | 9,7 B | 5 Mn | 53,7 Mr |
| Nijerya | 39,8 Mn | 21,7 Mn | 135 B | 6,4 B | 1 Mn | 6,5 Mr |
| Gürcistan | 5,2 Mn | 2,7 Mn | 20 B | 9,5 B | 100 B | 778 Mn |
| İzlanda | 5,3 Mn | 3 Mn | 1,5 B | 40,4 B | 20,6 B | 908 Mn |
| Arjantin | 93,6 Mn | 53,1 Mn | 108 B | 11,2 B | 1,3 Mn | 15,9 Mr |
| Mısır | 50 Mn | 22,3 Mn | 439 B | 7,1 B | 1,5 Mn | 6,3 Mr |
| Japonya | 608 Mn | 353 Mn | 247 B | 18,6 B | 5 Mn | 107 Mr |

## 3. Saldırgan bot oyuncu (her 7 günde karar, %65 üstü şansla saldırır, kasa 60 günlük geliri aşınca asker toplar)

| ülke | 1. yıl toprak | 2. yıl | 3. yıl | 3. yıl asker | 3. yıl kasa ($) | 3. yıl gelir/gün ($) | bota saldırı | kaybettiği yer | barış teklifi | sonuç |
|---|---|---|---|---|---|---|---|---|---|---|
| Türkiye | 10 | 13 | 17 | 12 Mn | 48,6 Mr | 961 Mn | 1 | 1 | 16 | devam |
| ABD | 1 | 4 | 12 | 34,5 Mn | 331 Mr | 6,7 Mr | 0 | 0 | 13 | devam |
| Çin | 5 | 12 | 18 | 189 Mn | 657 Mr | 12,4 Mr | 0 | 0 | 11 | devam |
| Hindistan | 5 | 9 | 10 | 28,6 Mn | 62,1 Mr | 1,1 Mr | 0 | 0 | 11 | devam |
| Brezilya | 1 | 4 | 9 | 12 Mn | 25,2 Mr | 490 Mn | 0 | 0 | 18 | devam |
| Nijerya | 3 | 6 | 9 | 3 Mn | 5,7 Mr | 110 Mn | 0 | 0 | 15 | devam |
| Almanya | 6 | 12 | 12 | 9,2 Mn | 98,5 Mr | 1,6 Mr | 4 | 4 | 6 | devam |
| Japonya | 2 | 2 | 2 | 8,7 Mn | 641 B | 678 Mn | 0 | 0 | 5 | devam |
| Gürcistan | 1 | 1 | 1 | 147 B | 8,7 B | 5,8 Mn | 0 | 0 | 0 | devam |
| İzlanda | 0 | 0 | 0 | 0 | 117 Mn | 0 | 1 | 1 | 0 | yok oldu (gün 25) |
| Mısır | 5 | 6 | 7 | 2,3 Mn | 5,1 Mr | 106 Mn | 4 | 4 | 13 | devam |
| Arjantin | 2 | 3 | 3 | 2,4 Mn | 27,9 B | 112 Mn | 0 | 0 | 6 | devam |

## 4. Paneldeki kazanma şansı doğru mu (botun bütün saldırıları)

| gösterilen şans | saldırı | kazanılan | gerçek oran |
|---|---|---|---|
| %60–70 | 7 | 1 | %14 |
| %70–80 | 24 | 7 | %29 |
| %80–90 | 13 | 6 | %46 |
| %90–100 | 177 | 84 | %47 |

Cephelerin bitiş sebebi (barışı kabul eden bot): { "barış": 114, "alındı": 98, "saldırı tükendi": 9 }

## 4b. Aynı botlar, AI barış tekliflerini reddederse

## 3. Saldırgan bot oyuncu (her 7 günde karar, %65 üstü şansla saldırır, kasa 60 günlük geliri aşınca asker toplar)

| ülke | 1. yıl toprak | 2. yıl | 3. yıl | 3. yıl asker | 3. yıl kasa ($) | 3. yıl gelir/gün ($) | bota saldırı | kaybettiği yer | barış teklifi | sonuç |
|---|---|---|---|---|---|---|---|---|---|---|
| Türkiye | 11 | 15 | 22 | 42,4 Mn | 200 Mr | 3,7 Mr | 0 | 0 | 11 | devam |
| ABD | 4 | 12 | 24 | 63,4 Mn | 510 Mr | 10,9 Mr | 0 | 0 | 12 | devam |
| Çin | 7 | 15 | 30 | 388 Mn | 729 Mr | 15 Mr | 0 | 0 | 8 | devam |
| Hindistan | 3 | 11 | 22 | 80,6 Mn | 263 Mr | 4,6 Mr | 0 | 0 | 13 | devam |
| Brezilya | 5 | 15 | 23 | 68,6 Mn | 271 Mr | 5,2 Mr | 0 | 0 | 12 | devam |
| Nijerya | 6 | 12 | 15 | 4,2 Mn | 9,1 Mr | 172 Mn | 2 | 2 | 10 | devam |
| Almanya | 9 | 15 | 19 | 18 Mn | 204 Mr | 3,4 Mr | 0 | 0 | 10 | devam |
| Japonya | 5 | 11 | 10 | 16,2 Mn | 37,6 Mr | 1 Mr | 1 | 1 | 10 | devam |
| Gürcistan | 1 | 1 | 1 | 147 B | 8,7 B | 5,8 Mn | 0 | 0 | 0 | devam |
| İzlanda | 0 | 0 | 0 | 0 | 117 Mn | 0 | 1 | 1 | 0 | yok oldu (gün 25) |
| Mısır | 8 | 11 | 15 | 3,8 Mn | 8,5 Mr | 159 Mn | 6 | 6 | 12 | devam |
| Arjantin | 5 | 5 | 4 | 2,6 Mn | 201 B | 122 Mn | 1 | 1 | 2 | devam |

## 4. Paneldeki kazanma şansı doğru mu (botun bütün saldırıları)

| gösterilen şans | saldırı | kazanılan | gerçek oran |
|---|---|---|---|
| %60–70 | 14 | 11 | %78 |
| %70–80 | 18 | 13 | %72 |
| %80–90 | 10 | 10 | %100 |
| %90–100 | 155 | 150 | %96 |

Cephelerin bitiş sebebi (barışı reddeden bot): { "alındı": 184, "saldırı tükendi": 13 }

## 5. İttifak teklifleri (Türkiye, her komşuya bir kez)

15 komşudan 6 tanesi kabul etti.

## 6. Hız

3 yıl (1095 gün) 389 ms sürdü, gün başına 0.36 ms.
200 rastgele tıklama 21 ms.