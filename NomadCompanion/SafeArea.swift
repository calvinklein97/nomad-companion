import Foundation

/// Die Webansicht füllt das ganze Display. Dieses Skript hält den Inhalt der Nomad-Seiten
/// aus Dynamic Island, abgerundeten Ecken und Home-Balken heraus, während Kopfzeile,
/// Werkzeugleisten und Hintergrund bis an den Rand laufen. Die SD-Karte bleibt unverändert.
enum SafeArea {
    static let source: String = #"""
    (function () {
      if (document.getElementById('nomad-safearea')) return;
      var css = `
      :root{
        --na-t:env(safe-area-inset-top,0px); --na-r:env(safe-area-inset-right,0px);
        --na-b:env(safe-area-inset-bottom,0px); --na-l:env(safe-area-inset-left,0px);
        --header-height:calc(64px + var(--na-t)) !important;
      }
      /* Kopfzeile: Farbe bis an den Rand, Inhalt darunter bzw. daneben */
      html body > header:not(.adm-header):not(#na){
        height:calc(64px + var(--na-t)) !important; min-height:calc(64px + var(--na-t)) !important;
        max-height:calc(64px + var(--na-t)) !important; padding-top:var(--na-t) !important;
        padding-left:max(14px,var(--na-l)) !important; padding-right:max(16px,var(--na-r)) !important;
      }
      /* Musik und Übersetzer haben eigene Leisten */
      body[data-page="music"] > .tabs,
      .langbar, .modebar, body > .work{
        box-sizing:border-box;
        padding-left:max(10px,var(--na-l)) !important; padding-right:max(10px,var(--na-r)) !important;
      }
      /* die Liste liegt in einem iframe, Innenabstand wirkt dort nicht */
      body[data-page="music"] > .iframe-container{margin-left:var(--na-l);margin-right:var(--na-r)}
      .adm-top{padding-top:var(--na-t);padding-left:var(--na-l);padding-right:var(--na-r)}
      .dv-top{padding-top:var(--na-t) !important}
      /* Leisten und Inhalt seitlich einrücken */
      .toolbar, .reader-header, #topbar, .dv-bar, .dv-tabs{
        padding-left:max(1rem,var(--na-l)) !important; padding-right:max(1rem,var(--na-r)) !important;
      }
      body > main{
        box-sizing:border-box;
        padding-left:max(1rem,var(--na-l)) !important; padding-right:max(1rem,var(--na-r)) !important;
      }
      /* unten: Platz zum Hochscrollen über den Home-Balken (Musik regelt das selbst) */
      body:not([data-page="music"])::after{content:"";display:block;flex:none;height:var(--na-b)}
      /* Leisten am unteren Rand */
      .audio-player{
        padding-left:max(14px,var(--na-l)) !important; padding-right:max(14px,var(--na-r)) !important;
        padding-bottom:max(10px,var(--na-b)) !important;
      }
      .player-bar, .np-sheet{padding-left:max(14px,var(--na-l)) !important; padding-right:max(14px,var(--na-r)) !important}
      /* Vollbild-Fenster (Details, Video, Listen) */
      .modal, .video-modal, .episode-modal, .list-modal{
        box-sizing:border-box; padding-top:var(--na-t) !important;
        padding-left:var(--na-l) !important; padding-right:var(--na-r) !important;
      }
      `;
      var st = document.createElement('style');
      st.id = 'nomad-safearea';
      st.textContent = css;
      (document.head || document.documentElement).appendChild(st);
    })();
    """#
}
