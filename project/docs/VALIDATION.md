# Tests

Run from `project/`.

```sh
node scripts/embed-web.cjs
node --test tests/web.test.cjs
python3 -m unittest discover -s tests -p 'test_*.py'
node tests/browser/verify.cjs
```

Browser tests need Node.js 22+ and Edge. To use Chromium, set `BROWSER_PATH` to its executable.

With Xcode and an iOS Simulator on macOS:

```sh
python3 scripts/test-ios.py --video tests/ios/fixture.mp4
python3 scripts/test-ios.py --video tests/ios/fixture.mp4 --injected --output dist/ios-injected.json
python3 scripts/test-ios.py --video tests/ios/fixture.mp4 --injected --manual --output dist/ios-injected-manual.json
```

GitHub Actions exercises Settings, native playback, injected hooks and manual mode in the iOS Simulator. The fixtures use UIKit, AVPlayer and WebKit. SDK callbacks and playback-rate rejection are mocked. Browser tests cover media, timers, playables, frames, controls and animations.

Package checks cover layout, architectures, dependencies and minimum iOS. Release reports identify the tested commit.

Unity auto-close and reward payouts passed in one app on a rootless iPhone. Google and Mintegral completion still need live verification. Moloco auto-close is unsupported.
