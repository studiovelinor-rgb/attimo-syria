(function () {
  var PHONE = "963996666669"; // +963 996 666 669

  function waLink(text) {
    return "https://wa.me/" + PHONE + "?text=" + encodeURIComponent(text);
  }

  // Every element with data-wa becomes a WhatsApp link
  function wireWa() {
    document.querySelectorAll("[data-wa]").forEach(function (el) {
      el.setAttribute("href", waLink(el.getAttribute("data-wa")));
      el.setAttribute("target", "_blank");
      el.setAttribute("rel", "noopener");
    });
  }

  var flavors = [
    { id: "moscow",    ar: "أمسيات موسكو", en: "Moscow Evenings",     c: "#7b72ff" },
    { id: "apple",     ar: "التفاحتين",     en: "Double Apple",        c: "#e0262b" },
    { id: "gum",       ar: "العلكة",        en: "Gum",                 c: "#2fb3e8" },
    { id: "grapemint", ar: "عنب بنعناع",    en: "Grape Mint",          c: "#4cc13a" },
    { id: "love",      ar: "الحب",          en: "Love",                c: "#a35cff" },
    { id: "mango",     ar: "مانجو مثلج",    en: "Iced Mango",          c: "#f5a623" },
    { id: "mint",      ar: "النعناع",       en: "Mint",                c: "#2fb14f" },
    { id: "grape",     ar: "عنب",           en: "Grape",               c: "#a6d62c" },
    { id: "lemonmint", ar: "ليمون بنعناع",  en: "Lemon With Mint",     c: "#f2c40f" }
  ];

  var grid = document.getElementById("flavorGrid");
  flavors.forEach(function (f) {
    var card = document.createElement("article");
    card.className = "card";
    card.style.setProperty("--c", f.c);

    var img = document.createElement("img");
    img.src = "assets/products/" + f.id + ".jpg";
    img.alt = "معسل اتيمو " + f.ar;
    img.loading = "lazy";
    img.width = 1000; img.height = 1000;
    img.addEventListener("click", function () { openLb(img.src, img.alt); });

    var body = document.createElement("div");
    body.className = "card-body";
    var h = document.createElement("h3"); h.textContent = "معسل " + f.ar;
    var en = document.createElement("span"); en.className = "en"; en.textContent = f.en + " Flavour";
    var ask = document.createElement("a");
    ask.className = "ask"; ask.textContent = "اطلب هذه النكهة";
    ask.setAttribute("data-wa", "مرحباً، أرغب بطلب معسل ATTIMO نكهة " + f.ar + " (" + f.en + ").");

    body.appendChild(h); body.appendChild(en); body.appendChild(ask);
    card.appendChild(img); card.appendChild(body);
    grid.appendChild(card);
  });

  // Ad gallery
  var gal = document.getElementById("gal");
  ["mango", "apple", "lemonmint", "mint", "grape", "love", "moscow", "gum"].forEach(function (n) {
    var img = document.createElement("img");
    img.src = "assets/gallery/" + n + ".jpg";
    img.alt = "إعلان اتيمو";
    img.loading = "lazy";
    img.addEventListener("click", function () { openLb(img.src, img.alt); });
    gal.appendChild(img);
  });

  // Lightbox
  var lb = document.getElementById("lb"), lbImg = lb.querySelector("img");
  function openLb(src, alt) { lbImg.src = src; lbImg.alt = alt || ""; lb.hidden = false; }
  function closeLb() { lb.hidden = true; lbImg.removeAttribute("src"); }
  lb.addEventListener("click", closeLb);
  document.addEventListener("keydown", function (e) { if (e.key === "Escape") closeLb(); });

  // Agent request form -> WhatsApp
  var form = document.getElementById("agentForm"), err = document.getElementById("err");
  form.addEventListener("submit", function (e) {
    e.preventDefault();
    var d = new FormData(form);
    var name = (d.get("name") || "").trim(), phone = (d.get("phone") || "").trim(),
        city = (d.get("city") || "").trim(), type = d.get("type") || "", msg = (d.get("msg") || "").trim();
    if (!name || !phone || !city || !type) {
      err.textContent = "الرجاء تعبئة الاسم والهاتف والمدينة ونوع النشاط.";
      err.hidden = false; return;
    }
    err.hidden = true;
    var text = "طلب وكالة / جملة - ATTIMO\n" +
      "الاسم: " + name + "\n" +
      "الهاتف: " + phone + "\n" +
      "المدينة: " + city + "\n" +
      "نوع النشاط: " + type +
      (msg ? "\nرسالة: " + msg : "");
    window.open(waLink(text), "_blank", "noopener");
  });

  wireWa();
})();
