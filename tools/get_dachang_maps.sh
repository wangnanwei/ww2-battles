#!/bin/bash
# 下载第三场战役（大场）需要的老地图，存到 ~/Downloads/luodian-maps。
# 斯坦福大学图书馆，《二万五千分一空中寫眞測圖上海近傍》，1932年，公有领域。
# 馆方的清单没有写每个编号是哪一幅，所以先看页面标题里的 CENTRAL 号码，只下载需要的几幅。
want=" 3 9 10 16 17 "
to="$HOME/Downloads/luodian-maps"
ids="hr183bp8096 bc580ck1055 bg648wr9340 bj753bd8973 bk603sj4132 bn070zr2862 bp329rj2039 br376vd3153 bs254qx9868 by769rt3536 cn173vm1102 dh910yv0685 dk710fx3511 dm630vh6996 dn266sf9949 dy415by9656 dr654mn4558 fb311vn9398 fh156vf3275 fh987mr2999 fm783kc3914 fz618vy6416 gc939vc8232 gg288ny8171 gn617yy1927 gh491zk8204 gt329fr7251 jk685fn0352 jk874kw7821 jn005vr8667 jp019hy6052 jy520my7292 kc148sr8274 kp820qp5104 kt984pb2340 ks506mj1819 kw859px1396 md399yv4011 mm039wr9988 nc782qq7741 mp760kb1617 nh863pb8748 nq519zt9023 pf044rp2879 pg102kt5952 pc698ph9400 pp369qr9451 py090vv7897 pr500fk0560 qc684yn9074 qd221pd4110 qh670fc6860 qr521qy2149 qr777sp2868 qt543pz0285 qv309kq9886 qx068zf0175 qy585yf6457 rm192rf6805 rq185jt9990 rs931td8675 rr054yr8217 sh402rm1820 sg041wj8288 tb436cx0578 tt648vd0886 vb360rq0475 vm984ck5503 vn094rc0766 vr233fc3470 vr561sf1493 wg236tx9814 vx150rw8904 wm204gc4837 wn285sc9367 wp172nr5159 wy985fm9539 ws401pn9874 wz044sv5459 xn111tv8822 xs660zp1185 xz233sq9179 yc123jc6171 zb719kc5869 yr583yf5781 zg623xv5310 zk347qm6015 zp779vt6208 zq915jm3221 zt488qt8007 zy736jd0727"
mkdir -p "$to"
got=0
need=$(echo $want | wc -w | tr -d ' ')
echo "正在找图，大约要几分钟……"
for id in $ids; do
	n=$(curl -sL --max-time 40 "https://purl.stanford.edu/$id" | grep -o 'CENTRAL [0-9][0-9]*' | head -1 | cut -d' ' -f2)
	case "$want" in *" ${n:-x} "*) ;; *) continue ;; esac
	f="$to/central_$n.jpg"
	if [ -s "$f" ]; then
		echo "第 $n 幅已经有了"
		got=$((got + 1))
	else
		echo "找到第 $n 幅，正在下载……"
		if curl -L --fail --progress-bar --max-time 600 -o "$f.part" "https://stacks.stanford.edu/image/iiif/$id%2F${id}_00_0001/full/full/0/default.jpg"; then
			mv "$f.part" "$f"
			got=$((got + 1))
		else
			echo "第 $n 幅没有下载成功，可以再运行一次"
		fi
	fi
	[ "$got" -ge "$need" ] && break
done
echo "完成：$need 幅里有 $got 幅。"
