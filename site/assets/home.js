// The landing under its first screen: the reel, the growing film and the gallery's arrows. The ring is in ring.js, shared parts are in site.js.
const bar = $(".nav");
new IntersectionObserver(([e]) => bar.classList.toggle("past", !e.isIntersecting), { rootMargin: "-60px 0px 0px" }).observe($("#desk"));
$$("section, ul").forEach((s) => [...s.querySelectorAll(":scope > [data-rise], :scope > .wrap > [data-rise]")].forEach((el, i) => el.style.setProperty("--n", i % 4)));

// The reel: the slide in the middle plays, its dot fills, and the next one comes when it ends.
{
  const reel = $(".reel"), slides = $$("li", reel), dots = $$(".dots div button"), play = $(".play");
  let at = -1, on = !reduced, seen = false;
  const video = (i) => $("video", slides[i]);
  const go = (i) => reel.scrollTo({ left: slides[i].offsetLeft - (reel.clientWidth - slides[i].clientWidth) / 2, behavior: reduced ? "auto" : "smooth" });
  function show(i) {
    if (i === at) return;
    at = i;
    slides.forEach((s, k) => { s.classList.toggle("now", k === i); const v = video(k); if (k !== i) v.pause(); else v.currentTime = 0; });
    dots.forEach((d, k) => { k === i ? d.setAttribute("aria-current", "true") : d.removeAttribute("aria-current"); d.firstChild.style.setProperty("--p", 0); });
    if (on && seen) video(i).play().catch(() => {});
  }
  const state = () => { play.classList.toggle("off", !on); play.setAttribute("aria-label", on ? "Pause" : "Play"); };
  slides.forEach((s, i) => {
    const v = video(i);
    v.addEventListener("timeupdate", () => { if (i === at) dots[i].firstChild.style.setProperty("--p", v.duration ? v.currentTime / v.duration : 0); });
    v.addEventListener("ended", () => { if (on && i === at) go((i + 1) % slides.length); });
    s.addEventListener("click", () => { if (i !== at) go(i); });
  });
  new IntersectionObserver((es) => es.forEach((e) => { if (e.intersectionRatio > 0.6) show(slides.indexOf(e.target)); }), { root: reel, threshold: [0.6, 0.9] }).observe(slides[0]);
  const mid = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) show(slides.indexOf(e.target)); }), { root: reel, rootMargin: "0px -49% 0px -49%" });
  slides.forEach((s) => mid.observe(s));
  new IntersectionObserver(([e]) => { seen = e.isIntersecting; if (at >= 0) seen && on ? video(at).play().catch(() => {}) : video(at).pause(); }, { threshold: 0.45 }).observe(reel);
  dots.forEach((d, i) => d.addEventListener("click", () => go(i)));
  play.addEventListener("click", () => { on = !on; state(); on ? video(at).play().catch(() => {}) : video(at).pause(); });
  state();
}

// The film grows into place as it arrives.
{
  const el = $("[data-grow]"); let queued = false;
  const draw = () => { queued = false; const r = el.parentElement.getBoundingClientRect(), top = r.top + el.offsetTop - el.parentElement.offsetTop; el.style.setProperty("--grow", (0.84 + 0.16 * Math.min(1, Math.max(0, (innerHeight - top) / (innerHeight * 0.75)))).toFixed(4)); };
  if (!reduced) { addEventListener("scroll", () => { if (!queued) { queued = true; requestAnimationFrame(draw); } }, { passive: true }); draw(); }
}

{
  const g = $(".gallery"), [back, next] = $$(".arrows button");
  const ends = () => { back.disabled = g.scrollLeft < 8; next.disabled = g.scrollLeft > g.scrollWidth - g.clientWidth - 8; };
  for (const b of [back, next]) b.addEventListener("click", () => g.scrollBy({ left: b.dataset.by * ($(".card").offsetWidth + 20) * Math.max(1, Math.floor(innerWidth / 480)), behavior: reduced ? "auto" : "smooth" }));
  g.addEventListener("scroll", ends, { passive: true }); ends();
}
