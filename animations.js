/* Animations de l'accueil avec Motion (motion.min.js, chargé avant ce fichier).
   Le <head> ajoute la classe "mo" à <html> pour cacher ces éléments avant leur entrée.
   Sans Motion ou avec « réduire les animations », la classe est retirée et tout reste visible. */
(function(){
  var root = document.documentElement;
  if(!root.classList.contains('mo')) return;
  var M = window.Motion;
  if(!M){ root.classList.remove('mo'); return; }

  var EASE = [.16, 1, .3, 1];
  var IN = {opacity:[0, 1], transform:['translateY(18px)', 'none']};
  function $$(sel, ctx){ return Array.prototype.slice.call((ctx || document).querySelectorAll(sel)); }
  function enter(els, delay){
    if(!els.length) return;
    M.animate(els, IN, {duration:.6, ease:EASE, delay:M.stagger(.08, {startDelay:delay || 0})});
  }

  /* 1. Haut de page : le titre reste fixe (rapidité d'affichage), le reste arrive en ordre */
  enter($$('.hero-bar, .hero-top .lede, .hero-cta > *, .hero-info, .hero-visual .trk'), .1);
  /* panneau incliné : se dévoile de droite à gauche (comme le modèle 21st.dev) */
  var panel = document.querySelector('.hero-panel');
  if(panel){
    var to = getComputedStyle(panel).clipPath;
    M.animate(panel, {opacity:[0, 1], clipPath:['polygon(100% 0,100% 0,100% 100%,100% 100%)', to]}, {duration:1.1, ease:[.08, .82, .17, 1]});
  }

  /* 2. Cartes forfaits, réalisations, parrainage, carrières : une par une au défilement */
  ['.pack-grid', '.work-grid', '.ref-row', '.career-grid'].forEach(function(sel){
    var grid = document.querySelector(sel);
    if(!grid) return;
    M.inView(grid, function(){ enter($$(':scope > *', grid)); }, {amount:.15});
  });

  /* 3. Points clés de la carte foncée : un après l'autre */
  var stat = document.querySelector('.stat-card ul');
  if(stat) M.inView(stat, function(){ enter($$('li', stat), .15); }, {amount:.3});

  /* Cartes : légère montée au survol (souris seulement) */
  $$('.pack-card, .work-card, .ticket').forEach(function(card){
    M.hover(card, function(){
      M.animate(card, {transform:'translateY(-4px)'}, {duration:.25, ease:EASE});
      return function(){ M.animate(card, {transform:'none'}, {duration:.25, ease:EASE}); };
    });
  });

  /* 4. Boutons : petit enfoncement au clic ou au toucher */
  $$('.btn-primary, .call-btn, .mcb-btn, .pack-btn, .badge-notify, .filter-btn').forEach(function(btn){
    M.press(btn, function(){
      M.animate(btn, {transform:'scale(.96)'}, {duration:.1});
      return function(){ M.animate(btn, {transform:'none'}, {duration:.2, ease:EASE}); };
    });
  });
})();
