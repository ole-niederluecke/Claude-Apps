// Korrigiert beim Hochladen eindeutige Tippfehler im Wochenplan – und nur die.
// Geändert wird ein Wort nur, wenn es sicher ein Tippfehler ist:
//  • doppelt getippter Wortteil („Ausfallschrittschritte“ → „Ausfallschritte“),
//  • genau ein bekanntes Wort ist nur einen Tastendruck entfernt (ein Buchstabe zu viel, zu wenig, falsch oder vertauscht),
//    der Fehler steckt mitten im Wort (keine Endungen wie Hürde/Hürden) und es ist kein Umlaut-Unterschied,
//  • überflüssige Leerzeichen am Schrägstrich zwischen zwei Wörtern („Rad /Ergo“, „Rad / Ergo“ → „Rad/Ergo“).
// Jede Korrektur ist nur ein Vorschlag: Der Trainer kann sie beim Hochladen einzeln abwählen oder ändern (applyFixes).
// Doppelte Leerzeichen fallen immer weg (unsichtbar, ändert nichts am Inhalt).
// Bekannte Wörter: Trainingswortschatz und Orte unten, Übungen aus der Übungssammlung, Wörter, die im Plan mehrfach vorkommen.
// Läuft im Browser und in Node (für Tests).
(function (root) {
  "use strict";

  const WORDS = `
  aufwärmen einlaufen auslaufen eingehen ausgehen dehnen dehnung mobilisation mobilisieren mobility koordination koordinationsleiter
  lauf läufe laufen laufschule lauf-abc skippings skipping anfersen kniehebelauf kniehebeläufe hopserlauf hopserläufe sprunglauf sprungläufe
  steigerung steigerungen steigerungslauf steigerungsläufe tempolauf tempoläufe tempo beschleunigung beschleunigungen beschleunigungsläufe
  sprint sprints sprinten kurzsprint langsprint sprinttraining sprintausdauer schnelligkeit schnelligkeitsausdauer fliegend fliegende
  tiefstart tiefstarts blockstart blockstarts hochstart hochstarts startübungen fallstart fallstarts reaktion reaktionsstarts
  hürde hürden hürdenlauf hürdenläufe hürdensprint hürdenübungen hürdengehen hürdenmobilität
  staffel staffeln staffellauf wechsel wechselzone stabwechsel
  ausdauer grundlagenausdauer dauerlauf dauerläufe extensiv extensive intensiv intensive intervall intervalle bergläufe berglauf treppe treppenläufe
  kraft krafttraining kraftraum maximalkraft schnellkraft sprungkraft reaktivkraft kraftausdauer rumpf rumpfkraft rumpfstabilität stabilisation
  stabilisationsübungen stabi athletik athletiktraining zirkel zirkeltraining
  kniebeuge kniebeugen frontkniebeuge frontkniebeugen nackenkniebeuge ausfallschritt ausfallschritte ausfallschritten
  kreuzheben rumänisches bankdrücken schulterdrücken klimmzüge klimmzug liegestütz liegestütze dips rudern rudergerät umsetzen reißen stoßen
  hüftheben hüftstrecker beinbeuger beinstrecker beinpresse wadenheben oberschenkel oberschenkelstrecker oberschenkelbeuger adduktoren abduktoren
  hamstrings nordic plank planks seitstütz unterarmstütz sit-ups crunches russian twists
  sprünge sprung springen kastensprünge kastensprung hocksprünge hockstrecksprünge strecksprünge standweitsprung standweitsprünge dreisprung
  weitsprung hochsprung stabhochsprung mehrfachsprünge einbeinsprünge sprunggelenk prellsprünge niedersprünge tiefsprünge hürdensprünge
  seilspringen medizinball medizinbälle würfe wurf einwurf einwürfe überkopfwurf kugelstoßen speerwurf diskuswurf hammerwurf
  ergometer fahrrad crosstrainer laufband schlitten zugwiderstand gewichtsweste theraband faszienrolle hantel hanteln langhantel kurzhantel
  wiederholung wiederholungen serie serien satz sätze pause pausen serienpause gehpause trabpause satzpause
  minuten minute sekunden sekunde meter locker lockeres zügig zügiges langsam schnell maximal submaximal explosiv kontrolliert
  links rechts beidbeinig einbeinig wechselseitig vorwärts rückwärts seitwärts gestreckt gebeugt
  training trainings wettkampf wettkämpfe wettkampfwoche testwoche tests test regeneration erholung optional alternativ alternative
  halle hallensaison freiluft freiluftsaison sommersaison wintersaison vorbereitung saisonvorbereitung stadion sportplatz turnhalle laufbahn
  montag dienstag mittwoch donnerstag freitag samstag sonntag jungs mädels gruppe gruppen
  köln dortmund düsseldorf leverkusen wuppertal bochum essen duisburg bonn aachen münster bielefeld gelsenkirchen mönchengladbach krefeld neuss
  solingen hagen siegen paderborn troisdorf frankfurt hamburg berlin münchen stuttgart karlsruhe mannheim erfurt leipzig dresden chemnitz halle
  magdeburg hannover bremen kassel sindelfingen neubrandenburg ludwigshafen saarbrücken koblenz mainz wiesbaden darmstadt heidelberg regensburg
  nürnberg augsburg freiburg rostock lübeck osnabrück oldenburg braunschweig göttingen würzburg bamberg gießen marburg siegburg
  hürth pulheim frechen kerpen bergheim euskirchen gummersbach remscheid velbert ratingen mülheim oberhausen bottrop recklinghausen herne witten
  iserlohn arnsberg lippstadt gütersloh detmold minden herford rheine bocholt wesel moers viersen düren jülich eschweiler stolberg leichlingen
  bergisch gladbach langenfeld hilden dormagen monheim wesseling niederkassel lohmar sankt augustin hennef königswinter
  `.split(/\s+/).filter(Boolean);

  const LETTERS = "A-Za-zÄÖÜäöüß";
  const WORD_RE = new RegExp(`[${LETTERS}]+`, "g");
  const UML = { ä: "a", ö: "o", ü: "u", ß: "s" };

  // Abstand mit Vertauschung zweier Nachbarbuchstaben als ein Fehler (optimal string alignment); bricht über 1 ab
  function dist1(a, b) {
    if (a === b) return 0;
    const la = a.length, lb = b.length;
    if (Math.abs(la - lb) > 1) return 2;
    let i = 0; while (i < la && i < lb && a[i] === b[i]) i++;
    if (la === lb) {
      if (a.slice(i + 1) === b.slice(i + 1)) return 1;                                   // ein Buchstabe falsch
      if (a[i] === b[i + 1] && a[i + 1] === b[i] && a.slice(i + 2) === b.slice(i + 2)) return 1;   // zwei vertauscht
      return 2;
    }
    return (la > lb ? a.slice(i + 1) === b.slice(i) : a.slice(i) === b.slice(i + 1)) ? 1 : 2;  // einer zu viel / zu wenig
  }
  // Stelle, an der sich zwei Wörter unterscheiden, und ob es nur ein Umlaut-Unterschied ist
  function diffInfo(a, b) {
    let i = 0; while (i < a.length && i < b.length && a[i] === b[i]) i++;
    let j = 0; while (j < a.length - i && j < b.length - i && a[a.length - 1 - j] === b[b.length - 1 - j]) j++;
    const ca = a.slice(i, a.length - j), cb = b.slice(i, b.length - j);
    const umlaut = ca.length === 1 && cb.length === 1 && (UML[ca] === cb || UML[cb] === ca);
    return { start: i, endGap: j, umlaut };
  }
  const keepCase = (orig, fixed) => orig === orig.toUpperCase() && orig.length > 1 ? fixed.toUpperCase()
    : orig[0] === orig[0].toUpperCase() ? fixed[0].toUpperCase() + fixed.slice(1) : fixed;

  function makeFixer(extraWords, corpus) {
    const known = new Set(WORDS);
    (extraWords || []).forEach(w => String(w || "").toLowerCase().match(WORD_RE)?.forEach(x => x.length >= 3 && known.add(x)));
    // Wörter, die im Plan selbst mindestens zweimal stehen, gelten als richtig geschrieben
    const count = {};
    (corpus || []).forEach(t => String(t || "").toLowerCase().match(WORD_RE)?.forEach(x => count[x] = (count[x] || 0) + 1));
    Object.entries(count).forEach(([w, n]) => { if (n >= 2 && w.length >= 4) known.add(w); });
    const list = [...known];
    const memo = new Map();

    function fixWord(w) {
      const lw = w.toLowerCase();
      if (memo.has(lw)) return memo.get(lw);
      let out = null;
      if (lw.length >= 6 && !known.has(lw) && !(w === w.toUpperCase())) {
        // 1. doppelt getippter Wortteil (mind. 4 Buchstaben), danach höchstens noch ein Tippfehler
        const m = lw.match(/(.{4,})\1/);
        if (m) {
          const once = lw.replace(m[0], m[1]);
          out = known.has(once) ? once : unique(once);
        }
        // 2. genau ein bekanntes Wort ist einen Tippfehler entfernt
        if (!out) out = unique(lw);
      }
      memo.set(lw, out);
      return out;
    }
    function unique(lw) {
      if (lw.length < 6) return null;
      const hits = list.filter(k => Math.abs(k.length - lw.length) <= 1 && k[0] === lw[0] && dist1(lw, k) === 1);
      if (hits.length !== 1) return null;
      const k = hits[0], d = diffInfo(lw, k);
      if (d.umlaut) return null;                          // Sprung/Sprüng…, Satz/Sätz… – oft Absicht
      if (d.endGap < 2) return null;                      // Unterschied am Wortende = meist Endung (Hürde/Hürden)
      if (d.start < 2) return null;                       // Fehler ganz vorne: zu unsicher
      return k;
    }
    // Sammelt Vorschläge für einen Text (ändert nichts): Wort → Wort und Schrägstrich-Stellen → ohne Leerzeichen
    function suggest(s, out) {
      if (!s) return;
      const t = String(s).replace(/ {2,}/g, " ");
      const slash = (re, fn) => t.replace(re, (...m) => { const to = fn(...m); if (to !== m[0]) out.push({ from: m[0], to, kind: "space" }); return m[0]; });
      // Schrägstrich mit Leerzeichen nur auf einer Seite
      slash(new RegExp(`[${LETTERS}]{2,} \\/[${LETTERS}]{2,}`, "g"), m => m.replace(" /", "/"));
      slash(new RegExp(`[${LETTERS}]{2,}\\/ [${LETTERS}]{2,}`, "g"), m => m.replace("/ ", "/"));
      // „Rad / Ergo“: nur wenn links und rechts je ein einzelnes Wort steht
      // (bei „Kniebeuge rückwärts / Ausfallschritt vorwärts“ trennt der Strich ganze Ausdrücke und bleibt, wie er ist)
      slash(new RegExp(`[${LETTERS}]{2,} \\/ [${LETTERS}]{2,}`, "g"), (m, off, str) => {
        const before = str.slice(0, off), after = str.slice(off + m.length);
        return new RegExp(`[${LETTERS}] $`).test(before) || new RegExp(`^ [${LETTERS}]`).test(after) ? m : m.replace(" / ", "/");
      });
      t.replace(WORD_RE, w => { const f = fixWord(w); if (f) out.push({ from: w, to: keepCase(w, f), kind: "word" }); return w; });
    }
    return { suggest, fixWord };
  }

  // Wendet ausgewählte Korrekturen an: [{from, to}] (Wörter ganz, Schrägstrich-Stellen als Textstück). Doppelte Leerzeichen fallen immer weg.
  function applyFixes(plans, rules) {
    const words = new Map(), bits = [];
    (rules || []).forEach(r => { if (!r || !r.from || r.to == null || r.from === r.to) return; if (r.kind === "space") bits.push(r); else words.set(r.from, r.to); });
    const fix = s => {
      if (!s) return s;
      let t = String(s).replace(/ {2,}/g, " ");
      bits.forEach(r => { t = t.split(r.from).join(r.to); });
      return words.size ? t.replace(WORD_RE, w => words.has(w) ? words.get(w) : w) : t;
    };
    return plans.map(p => Object.assign({}, p, {
      goal: fix(p.goal),
      days: p.days.map(d => Object.assign({}, d, {
        title: fix(d.title), info: fix(d.info),
        items: d.items.map(it => Object.assign({}, it, { text: fix(it.text), details: (it.details || []).map(fix) }))
      }))
    }));
  }

  // Vorschläge für alle Blätter (je Fehler einmal, mit Anzahl) und die Pläne mit allen Vorschlägen angewendet
  function fixPlans(plans, extraWords) {
    const corpus = [];
    plans.forEach(p => p.days.forEach(d => { corpus.push(d.title, d.info); d.items.forEach(it => { corpus.push(it.text, ...(it.details || [])); }); }));
    const fx = makeFixer(extraWords, corpus), raw = [];
    plans.forEach(p => { fx.suggest(p.goal, raw); p.days.forEach(d => { fx.suggest(d.title, raw); fx.suggest(d.info, raw); d.items.forEach(it => { fx.suggest(it.text, raw); (it.details || []).forEach(x => fx.suggest(x, raw)); }); }); });
    const sum = {};
    raw.forEach(f => { const k = f.kind + "\u0000" + f.from + "\u0000" + f.to; sum[k] = sum[k] || Object.assign({ n: 0 }, f); sum[k].n++; });
    const fixes = Object.values(sum);
    return { plans: applyFixes(plans, fixes), fixes };
  }

  const api = { fixPlans, applyFixes, makeFixer, dist1, WORDS };
  if (typeof module === "object" && module.exports) module.exports = api; else root.PlanFix = api;
})(typeof self !== "undefined" ? self : this);
