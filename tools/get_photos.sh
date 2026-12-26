#!/bin/sh
# 下载 battles/photos.json 里列的1937年老照片，放进 assets/photos/。用法：在项目文件夹里运行 sh tools/get_photos.sh
# 先按 docs/老照片下载.md 在每张照片的页面上核对授权；不想要哪一张，下载后把那个文件删掉就行。
# 已经有的文件不重新下载。地址是维基共享资源的“原始文件”跳转地址（Special:FilePath）。
cd "$(dirname "$0")/.." || exit 1
mkdir -p assets/photos
get() {
  if [ -f "assets/photos/$1" ]; then echo "已经有了：$1"; return; fi
  if curl -fL --retry 2 -A "ww2-battles-game/1.0 (personal, non-commercial)" -o "assets/photos/$1" "$2"; then echo "下载好了：$1"; else rm -f "assets/photos/$1"; echo "没下载成功：$1（可以按说明手动下载）"; fi
}
get "shanghai_mg_nest.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/Shanghai1937KMT_machine_gun_nest.jpg"
get "shanghai_izumo.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/Japanese_cruiser_Izumo_in_Shanghai.jpg"
get "shanghai_snlf.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/Japanese_Special_Naval_Landing_Forces_in_Battle_of_Shanghai_1937.jpg"
get "luodian_landing.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/Shanghai1937IJA_landing.jpg"
get "luodian_cn.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/Shanghai1937KMT_luodian.jpg"
get "baoshan.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/%E6%97%A5%E5%86%9B%E8%BF%9B%E6%94%BB%E5%AE%9D%E5%B1%B1%E5%9F%8E.jpg"
get "cn_trench.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/Shanghai1937KMT_trench.jpg"
get "zhabei_fire.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/Shanghai1937city_zhabei_fire.jpg"
get "sihang_fire.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/Sihang_warehouse_under_fire.jpg"
get "hangzhou_landing.jpg" "https://commons.wikimedia.org/wiki/Special:FilePath/Shanghai1937IJA_hangzhou_bay.jpg"
