#!/usr/bin/env python3
"""Makes the App Store images from the current code: make_images.py OUTPUT_FOLDER. Works in a temporary copy, never in the repo."""
import base64, html, json, os, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
# iOS 18 draws the 8-point corners of the design system; iOS 26 rounds the cards more.
DEVICES = {'iphone': os.environ.get('STORE_IPHONE', 'iPhone 16 Pro Max'), 'ipad': os.environ.get('STORE_IPAD', 'iPad Pro 13-inch (M4)')}
RUNTIME = os.environ.get('STORE_RUNTIME', 'iOS-18-2')
LAYOUT = {'iphone': dict(w=1320, h=2868, dev=1000, top=640, h1=112, p=54, bez=22, r=141, side=90),
          'ipad': dict(w=2064, h=2752, dev=1860, top=500, h1=124, p=60, bez=34, r=28, side=100)}
CAPTIONS = json.loads((HERE / 'captions.json').read_text())

TEST = '''    @MainActor func testStoreImages() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let config = PreyConfig.sharedInstance
        let language = Bundle.main.preferredLocalizations[0].prefix(2), isPad = UIDevice.current.userInterfaceIdiom == .pad
        let kind = isPad ? "iPad" : "iPhone"
        config.nameDevice = language == "es" ? "\\(kind) de Ana" : "Ana's \\(kind)"
        config.userEmail = "ana@example.com"
        config.isPro = false
        UserDefaults.standard.set(true, forKey: "StoreImagesQR")
        for name in ["home", "qr", "unprotected", "password", "active", "themedark"] {
            let isDark = name == "themedark"
            config.theme = isDark ? .dark : .system
            config.isRegistered = name != "qr"
            let model = makeModel {
                guard name == "unprotected" else { return }
                $0.locationAccess = { .whileUsing }
                $0.isLocationPrecise = { false }
            }
            if name == "qr" { model.showSignIn() }
            let window = UIWindow(windowScene: scene)
            window.overrideUserInterfaceStyle = isDark ? .dark : .light
            let navigation = UINavigationController(rootViewController: HomeVC(model: model))
            window.rootViewController = navigation
            window.makeKeyAndVisible()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.6))
            if name == "password" { model.passwordFor = .settings }
            if isDark || name == "active" { navigation.pushViewController(SettingsVC(), animated: false) }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.5))
            if name == "active" {
                let subscription = SubscriptionVC()
                navigation.pushViewController(subscription, animated: false)
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 5))
                subscription.rootView.state = .active
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.6))
            }
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: "RAW/\\(isPad ? "ipad" : "iphone")-\\(language)-\\(name).png"))
            window.isHidden = true
        }
        config.theme = .system
    }

'''


def run(command, log=None, **options):
    result = subprocess.run(command, capture_output=True, text=True, **options)
    if result.returncode:
        errors = [line for line in (result.stdout + result.stderr).splitlines() if 'error' in line.lower()]
        sys.exit(f'{log or command[0]} failed:\n' + '\n'.join(errors[:10]))
    return result.stdout


def insert(file, before, text, replace=False):
    code = file.read_text()
    if code.count(before) != 1:
        sys.exit(f'{file.name} changed: update make_images.py, it looks for "{before.strip()}"')
    file.write_text(code.replace(before, text if replace else text + before))


def simulator(name):
    runtimes = json.loads(run(['xcrun', 'simctl', 'list', 'devices', 'available', '-j']))['devices']
    for runtime, devices in runtimes.items():
        for device in devices:
            if runtime.endswith(RUNTIME) and device['name'] == name:
                return device['udid'], device['state'] == 'Booted'
    sys.exit(f'no {name} simulator for {RUNTIME}; set STORE_RUNTIME, STORE_IPHONE or STORE_IPAD')


def capture(work):
    copy, raw = work / 'copy', work / 'raw'
    raw.mkdir()
    run(['rsync', '-a', '--exclude', '.git', '--exclude', '.env*', '--exclude', '*.env', '--exclude', '*.p8', '--exclude', '*.pem',
         '--exclude', '*.key', '--exclude', '.claude', f'{REPO}/', f'{copy}/'])
    insert(copy / 'Prey/Classes/HomeViews.swift', '@State private var method = Method.email',
           '@State private var method = UserDefaults.standard.bool(forKey: "StoreImagesQR") ? Method.qrCode : .email', replace=True)
    insert(copy / 'PreyTests/HomeModelTests.swift', '    private func makeModel(', TEST.replace('RAW', str(raw)))
    base = ['xcodebuild', '-project', 'Prey.xcodeproj', '-scheme', 'Prey', '-derivedDataPath', str(work / 'dd'), 'CODE_SIGNING_ALLOWED=NO']
    print('building...', flush=True)
    run(base + ['-destination', 'generic/platform=iOS Simulator', 'build-for-testing'], 'build', cwd=copy)
    for kind, name in DEVICES.items():  # One at a time: two booting simulators can stall the Mac.
        udid, was_booted = simulator(name)
        run(['xcrun', 'simctl', 'bootstatus', udid, '-b'])
        for language in ('en', 'es'):
            print('capturing', kind, language, flush=True)
            run(base + ['-destination', f'id={udid}', '-testLanguage', language, '-testRegion', 'US',
                        '-only-testing:PreyTests/HomeModelTests/testStoreImages', 'test-without-building'], 'capture', cwd=copy)
        if not was_booted:
            run(['xcrun', 'simctl', 'shutdown', udid])
    return raw


def compose(work, raw, output):
    data = lambda file: base64.b64encode(Path(file).read_bytes()).decode()
    fonts = ''.join(f"@font-face{{font-family:T;font-weight:{weight};src:url(data:font/ttf;base64,{data(REPO / f'Prey/Fonts/TitilliumWeb-{name}.ttf')})}}"
                    for weight, name in ((700, 'Bold'), (400, 'Regular')))
    for kind, c in LAYOUT.items():
        for language in ('en', 'es'):
            folder = output / f'{kind}-{language}'
            folder.mkdir(parents=True, exist_ok=True)
            for index, (name, texts) in enumerate(CAPTIONS.items()):
                title, line = map(html.escape, texts[language])
                right, left = (62, 34) if index % 2 else (34, 62)
                page = work / 'page.html'
                page.write_text(f'''<!doctype html><meta charset=utf-8><style>{fonts}
*{{box-sizing:border-box;margin:0}}body{{width:{c['w']}px;height:{c['h']}px;overflow:hidden;position:relative;background:#122F48;font-family:T;color:#fff}}
.g{{position:absolute;inset:0;background-image:linear-gradient(#ffffff14 3px,transparent 3px),linear-gradient(90deg,#ffffff14 3px,transparent 3px);background-size:66px 66px}}
.d{{position:absolute;inset:0;background:#3B79B9;clip-path:polygon(100% {right}%,100% 100%,0 100%,0 {left}%)}}
.t{{position:absolute;top:0;left:{c['side']}px;right:{c['side']}px;height:{c['top']}px;display:flex;flex-direction:column;justify-content:center;text-align:center;gap:20px}}
h1{{font-size:{c['h1']}px;line-height:1.12;text-wrap:balance}}p{{font-size:{c['p']}px;line-height:1.35;text-wrap:balance}}
.f{{position:absolute;top:{c['top']}px;left:{(c['w'] - c['dev']) / 2 - c['bez']}px;padding:{c['bez']}px;background:#0b1118;border-radius:{c['r'] + c['bez']}px;box-shadow:0 0 0 4px #5b6b7a,0 40px 90px #0009}}
.f img{{display:block;width:{c['dev']}px;border-radius:{c['r']}px}}.n{{position:absolute;top:{c['bez'] + 32}px;left:50%;width:284px;height:84px;margin-left:-142px;border-radius:42px;background:#000}}</style>
<div class=g></div><div class=d></div><div class=t><h1>{title}</h1><p>{line}</p></div>
<div class=f><img src="data:image/png;base64,{data(raw / f'{kind}-{language}-{name}.png')}">{'<div class=n></div>' if kind == 'iphone' else ''}</div>''')
                run([CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1', f"--user-data-dir={work / 'chrome'}",
                     f"--window-size={c['w']},{c['h']}", '--virtual-time-budget=2000', f"--screenshot={folder / f'0{index + 1}-{name}.png'}", f'file://{page}'], 'Chrome')


if __name__ == '__main__':
    if len(sys.argv) != 2 or sys.argv[1].startswith('-'):
        sys.exit(__doc__)
    target = Path(sys.argv[1]).expanduser().resolve()
    if target.is_relative_to(REPO) or (target.exists() and any(target.iterdir())):
        sys.exit('use a new or empty folder outside the repo')
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as temporary:
        folder = Path(temporary).resolve()
        compose(folder, capture(folder), target)
    print('done:', len(list(target.glob('*/*.png'))), 'images in', target)
