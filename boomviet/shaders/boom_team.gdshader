// Tô màu đội cho lớp Adjust, chép đúng thuật toán của Survivor Boom.exe (hàm ở 0x676600):
//   RGB -> HSL, xoay sắc độ, nhân độ bão hoà, đổi về RGB, rồi làm sáng/tối từng kênh.
// Game gốc chạy việc này trên CPU và lưu riêng một ảnh cho mỗi màu; ở đây làm trên GPU lúc vẽ,
// nên chỉ cần một bản ảnh và đổi được sang màu bất kỳ.
//
// Tham số truyền qua màu đỉnh (modulate của lệnh vẽ) để mọi nhân vật dùng chung 1 material
// (gộp được lô vẽ). Xem BoomTeam.encode():
//   r,g,b >= 0.995 -> mảnh thường (Static), vẽ nguyên màu
//   ngược lại      -> mảnh màu đội: r = xoay sắc độ, g = bão hoà, b = độ sáng (đã mã hoá)
//   a              -> độ trong suốt
shader_type canvas_item;

varying vec4 v_mod;

void vertex() {
	v_mod = COLOR;
}

vec3 rgb_to_hsl(vec3 c) {
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float l = (mx + mn) * 0.5;
	float d = mx - mn;
	if (d <= 1e-6) {
		return vec3(0.0, 0.0, l);
	}
	float s = l > 0.5 ? d / (2.0 - mx - mn) : d / (mx + mn);
	float h;
	if (mx == c.r) {
		h = (c.g - c.b) / d + (c.g < c.b ? 6.0 : 0.0);
	} else if (mx == c.g) {
		h = (c.b - c.r) / d + 2.0;
	} else {
		h = (c.r - c.g) / d + 4.0;
	}
	return vec3(h / 6.0, s, l);
}

float hue_to_rgb(float p, float q, float t) {
	if (t < 0.0) t += 1.0;
	if (t > 1.0) t -= 1.0;
	if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
	if (t < 0.5) return q;
	if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
	return p;
}

vec3 hsl_to_rgb(vec3 hsl) {
	if (hsl.y <= 0.0) {
		return vec3(hsl.z);
	}
	float q = hsl.z < 0.5 ? hsl.z * (1.0 + hsl.y) : hsl.z + hsl.y - hsl.z * hsl.y;
	float p = 2.0 * hsl.z - q;
	return vec3(hue_to_rgb(p, q, hsl.x + 1.0 / 3.0),
				hue_to_rgb(p, q, hsl.x),
				hue_to_rgb(p, q, hsl.x - 1.0 / 3.0));
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 rgb = tex.rgb;
	if (min(v_mod.r, min(v_mod.g, v_mod.b)) < 0.995) {
		// giải mã tham số (khớp BoomTeam.encode)
		float hue_deg = v_mod.r / 0.98 * 720.0 - 360.0;
		float sat_pct = v_mod.g / 0.98 * 200.0 - 100.0;
		float light_pct = v_mod.b / 0.98 * 200.0 - 100.0;
		vec3 hsl = rgb_to_hsl(rgb);
		hsl.x = fract(hsl.x + hue_deg / 360.0);
		hsl.y = min(hsl.y * (1.0 + sat_pct / 100.0), 1.0);
		rgb = hsl_to_rgb(hsl);
		if (light_pct >= 0.0) {
			rgb = rgb + (vec3(1.0) - rgb) * (light_pct / 100.0);
		} else {
			rgb = rgb * (1.0 + light_pct / 100.0);
		}
		rgb = clamp(rgb, 0.0, 1.0);
	}
	COLOR = vec4(rgb, tex.a * v_mod.a);
}
