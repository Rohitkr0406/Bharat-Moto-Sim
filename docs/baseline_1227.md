# Baseline Measurements (2026-12-27, T0)

- **Renderer**: `mobile` (`llvmpipe (LLVM 20.1.2, 256 bits)`), `xvfb-run -a`, `960x540`
- **Build time (`_start_session` DaldaliGali free roam)**: `13649.0 ms`
- **Total scene nodes**: `19148`
- **Rider-view avg / max draw calls**: `332` / `617` (budget `< 500`)
- **Rider-view avg / max triangles**: `371195` / `606266` (budget `< 350,000`)
- **Phone FPS**: not verified (VM uses software Vulkan Lavapipe)

| Spot | View | Draw Calls | Triangles | Note |
|------|------|-----------:|----------:|------|
| `S01_gali_entrance` | rider | 257 | 338692 | Kabiraj D N Roy Rd entrance from Daldali |
| `S02_shop_street` | rider | 240 | 471556 | Kabiraj D N Roy Rd mid shop stretch |
| `S03_daldali_slice` | rider | 520 | 551958 | Daldali Rd hero slice reference |
| `S04_kabiraj_park` | rider | 417 | 447990 | Kabiraj Rd by Samaddar Park |
| `S05_jp_golambar` | rider | 125 | 107708 | JP Golambar roundabout |
| `S06_bakarganj_void` | rider | 108 | 268830 | Bakarganj Rd facing north off-road area |
| `S07_gali_reverse` | rider | 617 | 500269 | Gali facing close wall / reverse cam test |
| `S08_samaddar_wall` | rider | 268 | 435038 | Samaddar Park boundary wall |
| `S09_ex_ambedkar_jn` | rider | 417 | 327572 | Exhibition x Ambedkar Link junction |
| `S10_top_subhash` | top | 347 | 10294 | Top view A2 Subhash Park / Gandhi Maidan |
| `S11_top_bakarganj` | top | 190 | 6786 | Top view A4 Bakarganj / Bari Path / Dariyapur |
| `S12_top_ayurvedic` | top | 59 | 3982 | Top view C3 Ayurvedic Campus / Lohanipur |
| `S13_top_golambar` | top | 129 | 5516 | Top view A1 JP Golambar |
| `E01_ex_south_rb` | rider | 282 | 137170 | Exhibition Rd Chouraha roundabout |
| `E02_kadamkuan_jn` | rider | 197 | 329168 | Kadamkuan Chauraha |
| `E03_thakurbari_jn` | rider | 297 | 455504 | Thakurbari x Park Rd junction |
| `E04_chudi_gali` | rider | 283 | 606266 | Chudi Gali tight lane |
| `E05_kabari_end` | rider | 379 | 267198 | Kabari Gali dead-end spur |
| `E06_gali3_jn` | rider | 568 | 323012 | Gali No 3 / 1 chauraha |
