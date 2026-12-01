// Samsung TV (Tizen) host for the Care Live Wallpaper scene. build.sh loads it before the scene's
// own scripts. It does on the TV what the macOS app does natively: TV defaults, keeping the
// screen on, and the remote. The scene fetches the Care metrics itself (see index.html).
(() => {
  'use strict';

  // No mouse on a TV, and the dark scene whatever the TV's colour setting. Larger text, to read
  // across a room. 30 fps: a 2025 Crystal UHD's Mali-G52 GPU draws a frame in under 33 ms, so 30
  // keeps motion even where 60 would stutter.
  window.__careConfig = Object.assign({ cursor: false, theme: 'dark', fps: 30, text: 1.5 }, window.__careConfig || {});

  // Keep the TV's screen saver off while the app is open (set again whenever it comes back).
  const awake = () => {
    try {
      webapis.appcommon.setScreenSaver(webapis.appcommon.AppCommonScreenSaverState.SCREEN_SAVER_OFF);
    } catch (e) {
      console.warn('screen saver:', e);
    }
  };
  awake();

  // Back on the remote closes the app.
  addEventListener('keydown', e => {
    if (e.keyCode !== 10009) return;
    try { tizen.application.getCurrentApplication().exit(); } catch (err) { console.warn('exit:', err); }
  });

  // Pause while another app or input is in front.
  document.addEventListener('visibilitychange', () => {
    if (window.careWallpaper) careWallpaper.visible(!document.hidden);
    if (!document.hidden) awake();
  });
})();
