# Ad support

Automatic mode targets 80x video and web timing inside enabled apps, including non-ad content. Ad detection decides when AdVanish can interact with or close an ad.

| Content | Acceleration |
| --- | --- |
| AVPlayer video | 80x, with 40x/20x/16x/8x/4x/2x fallback; no seeking |
| HTML video and nested frames | Playback speed and frame timing |
| MRAID, HTML5 and time-based playables | JS timers, clocks, animation frames and CSS/Web Animations |
| Native countdowns | NSTimer waits from 0.5 to 30 seconds during a detected ad |
| Canvas/WebGL | Time-based logic may speed up. Fixed-step logic may run at normal speed. |

## Closing

- Google rewarded: wait for the original SDK reward callback.
- Google video interstitial/app-open: captured video items must finish without a mixed web phase.
- AppLovin MAX: match the reward to its AppLovin adapter and creative. Native X views need their original SDK tap registration.
- Unity: use the SDK's visible, enabled web Close control.
- Mintegral: supports some playable skip buttons, end-card Close buttons and native X controls. See the [test scope](VALIDATION.md) for device coverage.

Other adapters can be detected even when AdVanish has no automatic close path for them.

Manual mode acts only after a button press and never closes automatically. It can accelerate one SDK-owned native/web pair and supported countdowns without changing paused, looped or ended decorative video. Replacing the selected playable node requires another press.

Optional banner blocking covers Google AdMob and Ad Manager views. Game-reserved space may remain; other banner SDKs and native feeds are unsupported.

Acceleration also covers MRAID, VPAID, HSADX, VSDK and recognized Unity surfaces. Worker clocks, server timers and inaccessible frames can keep running at normal speed. Playables that require real touches or gameplay may need manual input. Rewards stay with the SDK and server.

[Test scope](VALIDATION.md)
