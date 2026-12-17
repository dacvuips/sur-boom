// ===== Dữ liệu (nhân vật lấy từ scripts/chars.gd của source Godot) =====
const CHARS = [
  {id:"bazzi",   name:"Khò Khò",    desc:"Vua né góc",            s:{bombs:[1,6],power:[1,7],speed:[5,9]}},
  {id:"dao",     name:"Nhanh Nhẩu", desc:"Vua trải thảm 10 bóng", s:{bombs:[1,10],power:[1,7],speed:[5,7]}},
  {id:"digini",  name:"Mật Ngọt",   desc:"Nữ hoàng tia nước",     s:{bombs:[2,7],power:[1,9],speed:[4,8]}},
  {id:"kephi",   name:"Thịt Mỡ",    desc:"Trùm thuốc nổ",         s:{bombs:[1,9],power:[2,9],speed:[4,8]}},
  {id:"uni",     name:"Bé Bỏng",    desc:"Tia chớp đấu trường",   s:{bombs:[1,6],power:[2,7],speed:[5,8]}},
  {id:"marid",   name:"Mắt Xanh",   desc:"Công chúa bóng nước",   s:{bombs:[2,9],power:[1,6],speed:[4,8]}},
  {id:"mos",     name:"Đầu Đinh",   desc:"Chiến binh chớp nhoáng",s:{bombs:[1,8],power:[1,5],speed:[5,8]}},
  {id:"dracula", name:"Bá Tước",    desc:"Chúa tể bóng đêm",      s:{bombs:[1,8],power:[2,8],speed:[5,9]}},
  {id:"lodumani",name:"Hải Tặc",    desc:"Thuyền trưởng hải tặc", s:{bombs:[3,9],power:[3,8],speed:[7,10]}},
  {id:"capy",    name:"Điềm Tĩnh",  desc:"Tinh linh chuột lang",  s:{bombs:[2,8],power:[2,8],speed:[5,8]}},
  {id:"kitsune", name:"Tiểu Hồ Ly", desc:"Hồ ly chín đuôi",       s:{bombs:[2,7],power:[1,8],speed:[6,9]}},
  {id:"draco",   name:"Tiểu Long",  desc:"Long vương thủy cung",  s:{bombs:[1,9],power:[2,9],speed:[5,8]}},
];
const byId = Object.fromEntries(CHARS.map(c => [c.id, c]));

const NEWS = [
  [["Cập nhật mùa giải Siêu Cấp mới", "17/12", 1], ["Ra mắt chế độ Bom Hẹn Giờ", "12/12", 1], ["Bảo trì định kỳ máy chủ", "05/12"], ["Siêu Thị thêm 1.017 skin bóng nước", "28/11"], ["Cân bằng chỉ số nhân vật Hải Tặc", "20/11"]],
  [["Đăng nhập 7 ngày nhận Tiểu Long", "15/12", 1], ["Săn Boss cuối tuần - x2 vàng", "13/12", 1], ["Đua top Đấu Trường Thế Giới", "10/12"], ["Giáng Sinh tuyết rơi - bản đồ mới", "01/12"], ["Sự kiện Sơn Lãnh Thổ", "25/11"]],
  [["10 chế độ chơi từ cổ điển đến Zombie", "17/12", 1], ["Hệ thống thú cưỡi: đĩa bay, cú, rùa", "11/12"], ["Đồ gốc: 1.958 món trang phục", "02/12"], ["Biểu cảm & chat trong trận", "22/11"], ["Màu đội theo thuật toán gốc", "18/11"]],
  [["Điều khiển: WASD / Mũi tên, Space đặt bóng", "17/12", 1], ["Dùng Kim và Khiên đúng lúc", "09/12"], ["Mẹo né tia nước ở góc bản đồ", "30/11"], ["Cách chơi Bảo Vệ Đội Trưởng", "21/11"], ["Tuyệt kỹ phím E ở chế độ Anh Hùng", "15/11"]],
];

const SERIES = [
  {name:"Công Viên Bóng Nước", tag:"MÙA 1", c:"#ec4899", av:"uni",     list:["uni","marid","digini","kitsune","capy","bazzi","kephi","dao","draco","mos"]},
  {name:"BÓNG NƯỚC",           tag:"LIÊN MINH VŨ TRỤ", c:"#7c3aed", av:"dao", list:["dao","draco","mos","kephi","uni","random","digini","lodumani"]},
  {name:"BÓNG NƯỚC",           tag:"ĐỘI SIÊU NHÂN", c:"#f59e0b", av:"digini", list:["digini","bazzi","capy","marid","kitsune","mos","dao"]},
  {name:"BÓNG NƯỚC",           tag:"TRẬN CHIẾN RỪNG SÂU", c:"#16a34a", av:"kephi", list:["kephi","capy","draco","bazzi","uni","kitsune"]},
  {name:"BÓNG NƯỚC",           tag:"SERIES KỲ NGỘ", c:"#dc2626", av:"dracula", list:["dracula","lodumani","kitsune","marid","random","draco","bazzi","mos","digini"]},
];

const PET_NAMES = ["Thỏ Bông","Ma Xanh","Mèo Mun","Ếch Rồng","Người Tuyết","Cánh Cụt Đỏ","Cánh Cụt Kính","Cánh Cụt Tím","Khỉ Lồng Đèn","Nấm Lùn","Hải Cẩu","Rái Cá","Gấu Nơ","Cây Thông","Mũ Gấu Đỏ","Gấu Trúc","Quả Dứa","Robot Đen","Lính Nhỏ","Robot Bạc","Hải Mã","Gấu Nâu","Cún Xoăn","Bánh Gừng"];
const PET_SKILL = [
  ["Phi nhanh: tốc độ di chuyển khi cưỡi +2 ô/giây trong 3s. Hồi 40s.", "Đỡ đòn: bị tia nước trúng khi đang cưỡi chỉ mất thú cưỡi, không bị nhốt."],
  ["Lướt bong bóng: lao thẳng 3 ô, đẩy bóng nước trên đường. Hồi 45s.", "Vàng nhận trong trận tăng 10%/20%/30%."],
  ["Nhảy cao: vượt qua 1 bóng nước phía trước. Hồi 35s.", "EXP nhận trong trận tăng 10%/20%/30%."],
];
const PETS = PET_NAMES.map((n, i) => {
  const k = PET_SKILL[i % 3];
  return {img:`assets/pets/Pet${String(i+1).padStart(3,"0")}.png`, name:n, p1:k[0], p2:k[1]};
});
const IO = "assets/items/orig/";
const ITEMS = [
  {img:IO+"Item_ItemBomb.png", name:"Thêm Bóng", p1:"Tăng thêm 1 quả bóng nước có thể đặt cùng lúc.", p2:"Rơi ra khi phá hộp. Tối đa theo chỉ số từng nhân vật."},
  {img:IO+"Item_ItemFire.png", name:"Bình Nước", p1:"Tăng tầm nổ của tia nước thêm 1 ô.", p2:"Rơi ra khi phá hộp. Tối đa theo chỉ số từng nhân vật."},
  {img:IO+"Item_ItemRoller.png", name:"Giày Patin", p1:"Tăng tốc độ chạy thêm 1 bậc.", p2:"Rơi ra khi phá hộp. Tối đa theo chỉ số từng nhân vật."},
  {img:IO+"Item_ItemMaxPower.png", name:"Tầm Nổ Tối Đa", p1:"Tia nước đạt ngay tầm nổ tối đa của nhân vật.", p2:"Hiếm - rơi ra khi phá hộp."},
  {img:IO+"Item_ItemStrength.png", name:"Siêu Dược", p1:"Tầm nổ tăng thẳng lên mức tối đa.", p2:"Hiếm - rơi ra khi phá hộp."},
  {img:IO+"Item_ItemShoe.png", name:"Giày Đá Bóng", p1:"Đi vào bóng nước để đá bóng trượt đi tới khi gặp vật cản.", p2:"Rơi ra khi phá hộp."},
  {img:IO+"Item_ItemPunch.png", name:"Găng Đấm", p1:"Đấm bóng nước bay qua đầu, rơi xuống cách vài ô.", p2:"Rơi ra khi phá hộp."},
  {img:IO+"Item_ItemRemote.png", name:"Máy Kích Nổ", p1:"Bóng đặt ra không tự nổ - bấm nút để kích nổ đúng lúc.", p2:"Rơi ra khi phá hộp."},
  {img:IO+"V_Item_RedDevil.png", name:"Quỷ Đỏ", p1:"Tốc độ lên tối đa và đá được bóng nước.", p2:"Hiếm - rơi ra khi phá hộp."},
  {img:IO+"V_Item_GreenDevil.png", name:"Quỷ Xanh", p1:"Bị đảo ngược phím di chuyển trong 8 giây. Cẩn thận!", p2:"Vật phẩm xấu - rơi ra khi phá hộp."},
  {img:IO+"Item_ItemHollow.png", name:"Bóng Ma", p1:"Hoá thành bóng ma 8 giây: đi xuyên qua hộp và bóng nước.", p2:"Rơi ra khi phá hộp."},
  {img:IO+"V_Item_Niddle.png", name:"Kim", p1:"Chọc vỡ bong bóng khi bị nhốt, thoát ra ngay. Phím Shift/Q.", p2:"Mua ở Siêu Thị. Mang tối đa 3 cái mỗi trận."},
  {img:IO+"Item_ItemShield.png", name:"Khiên", p1:"Bật lớp khiên bảo vệ, miễn nhiễm tia nước trong thời gian ngắn. Phím Shift/Q.", p2:"Mua ở Siêu Thị. Mang tối đa 4 cái mỗi trận."},
  {img:IO+"ItemUse_potion.png", name:"Thuốc Giải", p1:"Xoá trạng thái nhiễm độc ngay lập tức.", p2:"Rơi ra trong các chế độ có độc (Zombie)."},
  {img:IO+"V_Item_Dart.png", name:"Phi Tiêu", p1:"Phóng phi tiêu theo hướng nhìn, gặp bóng nước đầu tiên thì làm nổ ngay.", p2:"Mua ở Siêu Thị hoặc nhặt trên bản đồ (vào Túi Đồ)."},
  {img:IO+"V_Item_Spring.png", name:"Lò Xo", p1:"Bật nhảy tới 2 ô về phía trước, vượt qua vật cản hoặc bóng nước.", p2:"Mua ở Siêu Thị hoặc nhặt trên bản đồ (vào Túi Đồ)."},
  {img:IO+"V_Item_Scanner.png", name:"Máy Dò", p1:"Nhìn thấy vật phẩm ẩn trong hộp trong 10 giây.", p2:"Mua ở Siêu Thị hoặc nhặt trên bản đồ (vào Túi Đồ)."},
  {img:IO+"Item_ItemTurtle.png", name:"Rùa Chậm", p1:"Cưỡi rùa: chạy rất chậm. Trúng tia nước chỉ mất thú cưỡi, không bị nhốt.", p2:"Thú cưỡi - rơi ra khi phá hộp."},
  {img:IO+"Item_ItemTurtleRed.png", name:"Rùa Cướp Biển", p1:"Cưỡi rùa đỏ: tốc độ tối thiểu cấp 7. Trúng tia nước chỉ mất thú cưỡi, không bị nhốt.", p2:"Thú cưỡi - rơi ra khi phá hộp."},
  {img:IO+"Item_ItemOwl.png", name:"Cú Mèo", p1:"Cưỡi cú: tốc độ tối thiểu cấp 8. Trúng tia nước chỉ mất thú cưỡi, không bị nhốt.", p2:"Thú cưỡi - rơi ra khi phá hộp."},
  {img:IO+"Item_ItemAirship.png", name:"Đĩa Bay", p1:"Cưỡi đĩa bay: tốc độ cấp 9, bay qua khối cứng. Chỉ nhặt được xu. Trúng tia nước chỉ mất thú cưỡi.", p2:"Thú cưỡi - rơi ra khi phá hộp."},
];
const MAPS = [
  {k:"town", name:"Làng Bong Bóng", p1:"Quảng trường thị trấn với cột đá và hộp gỗ. Phù hợp người mới.", p2:"Độ khó: ★\nTối đa 8 người chơi."},
  {k:"desert", name:"Đồi Cát", p1:"Bãi cát nắng gắt, nhiều bụi cây che khuất tầm nhìn.", p2:"Độ khó: ★★\nTối đa 8 người chơi."},
  {k:"factory", name:"Nhà Máy", p1:"Băng chuyền đẩy người và bóng nước đi khắp bản đồ.", p2:"Độ khó: ★★\nTối đa 8 người chơi."},
  {k:"grave", name:"Nghĩa Địa", p1:"Bia mộ và bẫy chông - cẩn thận bóng ma lang thang.", p2:"Độ khó: ★★★★\nTối đa 8 người chơi."},
  {k:"ice", name:"Xứ Băng", p1:"Mặt hồ đóng băng, đường trơn trượt khó dừng lại.", p2:"Độ khó: ★★\nTối đa 8 người chơi."},
  {k:"pirate", name:"Boong Tàu", p1:"Thùng gỗ, rương báu trên boong tàu hải tặc.", p2:"Độ khó: ★★★\nTối đa 8 người chơi."},
  {k:"space", name:"Vũ Trụ", p1:"Hố đen hút người, cổng dịch chuyển và mưa thiên thạch.", p2:"Độ khó: ★★★★\nTối đa 8 người chơi."},
  {k:"camp", name:"Doanh Trại", p1:"Thùng thép gia cố, dây thép gai và tên lửa.", p2:"Độ khó: ★★★\nTối đa 8 người chơi."},
  {k:"underwater", name:"Đáy Biển", p1:"Rong biển, san hô và hộp quà dưới lòng đại dương.", p2:"Độ khó: ★★★\nTối đa 8 người chơi."},
  {k:"xmas", name:"Giáng Sinh", p1:"Cây thông, người tuyết và hộp quà khắp nơi.", p2:"Độ khó: ★★\nTối đa 8 người chơi."},
];
const FEATS = [
  {bg:"assets/maps/town.jpg", chars:["marid","uni"], pic:"assets/ui/lobby_bg.jpg", t:"10 CHẾ ĐỘ CHƠI", s:"Cổ điển • Siêu Cấp • Anh Hùng"},
  {bg:"assets/maps/grave.jpg", chars:["dracula","lodumani"], pic:"assets/maps/pirate.jpg", t:"SĂN BOSS 3 ẢI", s:"Hợp sức - hạ trùm"},
  {bg:"assets/maps/camp.jpg", chars:["mos","kephi"], pic:"assets/maps/factory.jpg", t:"ĐẠI CHIẾN ZOMBIE", s:"Sống sót 90 giây"},
  {bg:"assets/maps/xmas.jpg", chars:["kitsune","capy"], pic:"assets/ui/login_bg.webp", t:"SIÊU THỊ 163 MÓN", s:"Thời trang, bóng nước, thú cưỡi"},
  {bg:"assets/maps/space.jpg", chars:["draco","dao"], pic:"assets/maps/ice.jpg", t:"28 BẢN ĐỒ", s:"15 chủ đề độc đáo"},
];

const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];

// ===== Marquee =====
$$(".mq-track").forEach(t => {
  t.innerHTML = Array(16).fill("<span>SURVIVOR BOOM</span>").join("");
});

// ===== Header + side =====
const hdr = $(".hdr"), topBtn = $(".side-top");
const onScroll = () => {
  hdr.classList.toggle("solid", scrollY > 40);
  topBtn.classList.toggle("show", scrollY > 500);
};
addEventListener("scroll", onScroll, {passive: true}); onScroll();
topBtn.onclick = () => scrollTo({top: 0, behavior: "smooth"});
$(".side-toggle").onclick = () => $("#side").classList.toggle("closed");
$(".hdr-burger").onclick = () => $(".hdr-nav").classList.toggle("open");
$$(".hdr-nav a").forEach(a => a.addEventListener("click", () => {
  $$(".hdr-nav > a").forEach(x => x.classList.remove("on"));
  if (a.parentElement.classList.contains("hdr-nav")) a.classList.add("on");
  if (a.dataset.tab) setNewsTab(+a.dataset.tab);
  $(".hdr-nav").classList.remove("open");
}));

// QR trang trí
(() => {
  const c = $(".qr"), g = c.getContext("2d"), n = 25, s = 4;
  g.fillStyle = "#fff"; g.fillRect(0, 0, 100, 100); g.fillStyle = "#0b2d6b";
  let seed = 7; const rnd = () => (seed = (seed * 9301 + 49297) % 233280) / 233280;
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (rnd() > .52) g.fillRect(x * s, y * s, s, s);
  const finder = (x, y) => { g.fillStyle = "#0b2d6b"; g.fillRect(x, y, 28, 28); g.fillStyle = "#fff"; g.fillRect(x + 4, y + 4, 20, 20); g.fillStyle = "#0b2d6b"; g.fillRect(x + 8, y + 8, 12, 12); };
  finder(0, 0); finder(72, 0); finder(0, 72);
  g.fillStyle = "#fff"; g.fillRect(38, 38, 24, 24);
  const im = new Image(); im.onload = () => g.drawImage(im, 40, 40, 20, 20); im.src = "assets/ui/mascot.webp";
})();

// ===== News =====
const list = $(".nlist");
function setNewsTab(i) {
  $$(".ntabs button").forEach((b, j) => b.classList.toggle("on", i === j));
  list.innerHTML = NEWS[i].map(([t, d, hot]) =>
    `<li><a href="#">${hot ? '<span class="hot">HOT</span>' : ""}<span class="tt">${t}</span><span class="dt">${d}</span></a></li>`).join("");
}
$$(".ntabs button").forEach((b, i) => b.onclick = () => setNewsTab(i));
setNewsTab(0);
$(".nsearch input").addEventListener("input", e => {
  const q = e.target.value.trim().toLowerCase();
  $$(".nlist li").forEach(li => li.style.display = li.textContent.toLowerCase().includes(q) ? "" : "none");
});

function slider(track, dots, n, ms) {
  let i = 0, timer;
  const go = k => {
    i = (k + n) % n; track.style.transform = `translateX(${-100 * i}%)`;
    dots.forEach((d, j) => d.classList.toggle("on", j === i));
  };
  const auto = () => { clearInterval(timer); timer = setInterval(() => go(i + 1), ms); };
  dots.forEach((d, j) => d.onclick = () => { go(j); auto(); });
  auto();
  return {go: k => { go(k); auto(); }, get i() { return i; }};
}
slider($(".ns-track"), $$(".ns-dots i"), 2, 4500);

// ===== Blind box =====
const series = $(".series"), shelfA = $(".s-a"), shelfB = $(".s-b");
series.innerHTML = SERIES.map((s, i) =>
  `<div class="sr${i ? "" : " on"}" style="--c:${s.c}"><div><b>${s.name}</b><small>${s.tag}</small></div><img src="assets/avatars/${s.av}.webp" style="border-radius:50%;width:56px;bottom:5px;right:6px" alt=""></div>`).join("");
function fillShelves(k) {
  const L = SERIES[k].list, half = Math.ceil(L.length / 2);
  const toy = (id, j) => `<div class="toy" data-id="${id}" style="animation-delay:${j * 50}ms"><img src="assets/chars/${id}.webp" alt=""></div>`;
  shelfA.innerHTML = L.slice(0, half).map(toy).join("");
  shelfB.innerHTML = L.slice(half).map((id, j) => toy(id, j + half)).join("");
  $$(".sr").forEach((el, j) => el.classList.toggle("on", j === k));
}
$$(".sr").forEach((el, k) => el.onclick = () => fillShelves(k));
fillShelves(0);
document.addEventListener("click", e => {
  const t = e.target.closest(".toy"); if (t) openChar(t.dataset.id);
});
$("#mDetail").onclick = () => {
  const ids = $$(".toy").map(t => t.dataset.id).filter(id => byId[id]);
  openChar(ids[Math.floor(Math.random() * ids.length)]);
};

// ===== Modals =====
const openM = id => $(id).classList.add("open");
$$(".modal").forEach(m => m.addEventListener("click", e => {
  if (e.target === m || e.target.classList.contains("m-x")) m.classList.remove("open");
}));
addEventListener("keydown", e => { if (e.key === "Escape") $$(".modal.open").forEach(m => m.classList.remove("open")); });
$("[data-trailer]").onclick = () => openM("#mTrailer");
function openChar(id) {
  const c = byId[id];
  $("#cbImg").src = `assets/chars/${id}.webp`;
  $("#cbName").textContent = c ? c.name : "Bí Ẩn";
  $("#cbDesc").textContent = c ? c.desc : "Mở hộp để biết nhân vật nào sẽ xuất hiện!";
  const L = {bombs:"Số bóng", power:"Tầm nổ", speed:"Tốc độ"};
  $("#cbStats").innerHTML = c ? Object.entries(c.s).map(([k, [a, m]]) =>
    `<div class="stat"><label><span>${L[k]}</span><span>${a} / ${m}</span></label><div class="bar"><i style="width:${m * 10}%"></i><u style="width:${a * 10}%"></u></div></div>`).join("") : "";
  openM("#mChar");
}
setTimeout(() => openM("#mPromo"), 400);

// ===== Collection =====
const SETS = {pet: PETS, item: ITEMS, map: MAPS};
const H = {pet: ["Kỹ Năng Chủ Động", "Kỹ Năng Bị Động"], item: ["Công Dụng", "Cách Nhận"], map: ["Mô Tả", "Thông Tin"]};
let cKey = "pet", cIdx = 0;
const row = $(".th-row");
const imgOf = (k, o) => k === "map" ? `assets/maps/${o.k}.jpg` : o.img;
function renderColl() {
  const arr = SETS[cKey];
  row.innerHTML = arr.map((o, i) => `<button class="${cKey === "map" ? "map " : cKey === "item" ? "px " : ""}${i === cIdx ? "on" : ""}" data-i="${i}"><img src="${imgOf(cKey, o)}" alt=""></button>`).join("");
  $$("button", row).forEach(b => b.onclick = () => { cIdx = +b.dataset.i; showColl(); });
  showColl();
}
function showColl() {
  const o = SETS[cKey][cIdx], img = $("#cImg");
  img.className = cKey === "map" ? "map" : cKey === "item" ? "px" : "";
  img.src = imgOf(cKey, o);
  $("#cName").textContent = o.name;
  $("#cH1").textContent = H[cKey][0]; $("#cH2").textContent = H[cKey][1];
  $("#cP1").textContent = o.p1; $("#cP2").textContent = o.p2;
  $$("button", row).forEach((b, i) => b.classList.toggle("on", i === cIdx));
  const on = row.children[cIdx]; if (on) row.scrollLeft = on.offsetLeft - row.offsetLeft - 120;
}
$$(".ctabs button").forEach(b => b.onclick = () => {
  $$(".ctabs button").forEach(x => x.classList.toggle("on", x === b));
  cKey = b.dataset.k; cIdx = 0; renderColl();
});
$(".th-prev").onclick = () => { cIdx = (cIdx - 1 + SETS[cKey].length) % SETS[cKey].length; showColl(); };
$(".th-next").onclick = () => { cIdx = (cIdx + 1) % SETS[cKey].length; showColl(); };
renderColl();

// ===== Features =====
$(".f-track").innerHTML = FEATS.map(f => `
  <div class="fs" style="background-image:url(${f.bg})">
    <img class="fs-logo" src="assets/ui/logo.png" alt="">
    <img class="fs-pic" src="${f.pic}" alt="">
    <div class="fs-chars">${f.chars.map(c => `<img src="assets/chars/${c}.webp" alt="">`).join("")}</div>
    <div class="fs-text"><b>${f.t}</b><span>${f.s}</span></div>
  </div>`).join("");
$(".f-thumbs").innerHTML = FEATS.map((f, i) => `<button class="${i ? "" : "on"}" style="background-image:url(${f.bg})"></button>`).join("");
const fs = slider($(".f-track"), $$(".f-thumbs button"), FEATS.length, 5000);
$(".f-prev").onclick = () => fs.go(fs.i - 1);
$(".f-next").onclick = () => fs.go(fs.i + 1);
