// ねこのおでかけの短い動画（15 秒・1080x1920・30fps・H.264 + AAC）を組み立てる。
// Mac に最初から入っている Swift（AVFoundation / Core Animation）だけを使う。
//
//   swift docs/video/nekonoodekake-short-1/build_video.swift <録画.mp4> <締めの絵.jpg> <効果音のフォルダ> <出力.mp4>
//
// 録画は `-screenshotMode -startGame catjam -autoplayDemo` で起動したシミュレータ（iPhone 17 Pro Max・1320x2868）を
// `xcrun simctl io <UDID> recordVideo` で撮ったもの。下の秒（raw）はその録画の中の時刻。
import AVFoundation
import AppKit
import QuartzCore

let args = CommandLine.arguments
guard args.count == 5 else {
    print("使い方: swift build_video.swift <録画.mp4> <締めの絵.jpg> <効果音のフォルダ> <出力.mp4>")
    exit(1)
}
let rawURL = URL(fileURLWithPath: args[1])
let endingURL = URL(fileURLWithPath: args[2])
let soundDir = URL(fileURLWithPath: args[3])
let outURL = URL(fileURLWithPath: args[4])

let renderSize = CGSize(width: 1080, height: 1920)
let total = 15.0
func t(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: 600) }

// MARK: - 映像の切り貼り（録画の秒 → 完成動画の秒）

struct Segment { let rawStart: Double; let rawEnd: Double; let outStart: Double; let outDuration: Double }
let segments = [
    // 0〜2 秒: 最後のねこ（緑）が滑ってのれんをくぐり、お庭へ歩いて出ていく
    Segment(rawStart: 17.9, rawEnd: 19.9, outStart: 0, outDuration: 2),
    // 2〜10 秒: 1 面を最初から片付ける（13.3 秒ぶんを 8 秒に・約 1.66 倍速）。上の段に残り時間
    Segment(rawStart: 4.6, rawEnd: 17.9, outStart: 2, outDuration: 8),
    // 10〜13 秒: クリアのカード（タイム・ベスト）
    Segment(rawStart: 23.3, rawEnd: 26.3, outStart: 10, outDuration: 3),
    // 13〜15 秒: 締めの絵の下に隠れる（映像の線を切らさないためだけに置く）
    Segment(rawStart: 25.9, rawEnd: 27.9, outStart: 13, outDuration: 2),
]
func outTime(raw: Double, in s: Segment) -> Double {
    s.outStart + (raw - s.rawStart) * s.outDuration / (s.rawEnd - s.rawStart)
}

// MARK: - 効果音（録画の中で盤が動き出した秒を ffmpeg の場面検出で拾ったもの）

let moveRaw = [5.03, 5.80, 6.63, 7.23, 7.93, 8.43, 9.03, 9.73, 10.97, 12.10, 12.80, 13.33, 13.97, 14.47, 15.03,
               15.73, 16.30, 16.87, 17.25]
var moveCues = moveRaw.map { outTime(raw: $0, in: segments[1]) }
moveCues.append(outTime(raw: 17.97, in: segments[0]))       // 緑のねこを、のれんの前へ滑らせる
let exitCues = [outTime(raw: 18.70, in: segments[0])]       // 緑のねこが、のれんをくぐって外へ
let clearCues = [10.05]                                     // クリアのカードが出る

func run() async throws {
    let raw = AVURLAsset(url: rawURL)
    guard let source = try await raw.loadTracks(withMediaType: .video).first else { fatalError("録画に映像がありません") }
    let comp = AVMutableComposition()
    let video = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
    for s in segments {
        let range = CMTimeRange(start: t(s.rawStart), end: t(s.rawEnd))
        try video.insertTimeRange(range, of: source, at: t(s.outStart))
        let inserted = CMTimeRange(start: t(s.outStart), duration: range.duration)
        if abs(range.duration.seconds - s.outDuration) > 0.001 {
            video.scaleTimeRange(inserted, toDuration: t(s.outDuration))
        }
    }

    // 効果音: 種類ごとに音の線を分けて重ならないようにする
    func addSound(_ name: String, at cues: [Double], volume: Float) async throws -> AVMutableAudioMixInputParameters {
        let asset = AVURLAsset(url: soundDir.appendingPathComponent(name))
        let track = try await asset.loadTracks(withMediaType: .audio).first!
        let duration = try await asset.load(.duration)
        let out = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
        for cue in cues where cue < total {
            let length = CMTimeMinimum(duration, t(total - cue))
            try out.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: track, at: t(max(0, cue - 0.02)))
        }
        let params = AVMutableAudioMixInputParameters(track: out)
        params.setVolume(volume, at: .zero)
        return params
    }
    let mix = AVMutableAudioMix()
    mix.inputParameters = [
        try await addSound("shogi-piece.caf", at: moveCues, volume: 0.8),   // 動かす: 木の駒を置くような軽い「コツ」
        try await addSound("card-flip.caf", at: exitCues, volume: 1.0),     // 出ていく: のれんをめくる「ふわっ」
        try await addSound("card-shuffle.caf", at: clearCues, volume: 1.0), // クリア: 札をまとめる「パラララ」
    ]

    // 映像の置き方: 録画の y=360 から下（上の段・盤・紹介文・操作の段）を幅いっぱいにして、上に見出しの帯を空ける
    let scale = renderSize.width / 1320
    let instruction = AVMutableVideoCompositionInstruction()
    instruction.timeRange = CMTimeRange(start: .zero, duration: t(total))
    instruction.backgroundColor = CGColor(red: 0xFC / 255, green: 0xF4 / 255, blue: 0xEB / 255, alpha: 1)
    let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: video)
    layerInstruction.setTransform(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: 0, ty: 290 - 360 * scale), at: .zero)
    instruction.layerInstructions = [layerInstruction]

    let composition = AVMutableVideoComposition()
    composition.renderSize = renderSize
    composition.frameDuration = CMTime(value: 1, timescale: 30)
    composition.instructions = [instruction]
    composition.animationTool = overlayTool()

    try? FileManager.default.removeItem(at: outURL)
    guard let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else { fatalError("書き出しを用意できません") }
    export.videoComposition = composition
    export.audioMix = mix
    export.timeRange = CMTimeRange(start: .zero, duration: t(total))
    try await export.export(to: outURL, as: .mp4)
    print("書き出し: \(outURL.path)")
}

// MARK: - 文字と締めの絵（Core Animation）

let ink = CGColor(red: 0x4A / 255, green: 0x34 / 255, blue: 0x28 / 255, alpha: 1)
let cream = CGColor(red: 0xFC / 255, green: 0xF4 / 255, blue: 0xEB / 255, alpha: 1)

/// 文字は書き出しの中で CATextLayer が描かれないことがあるため、先に画像へ描いてから層に貼る。
func textLayer(_ lines: String, size: CGFloat, frame: CGRect) -> CALayer {
    let font = NSFont(name: "HiraMaruProN-W4", size: size) ?? NSFont.boldSystemFont(ofSize: size)
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineSpacing = size * 0.15
    let text = NSAttributedString(string: lines, attributes: [
        .font: font, .foregroundColor: NSColor(cgColor: ink)!, .paragraphStyle: style,
        .strokeColor: NSColor(cgColor: ink)!, .strokeWidth: -2.5,   // 丸ゴの W4 を少し太らせる
    ])
    let width = Int(frame.width), height = Int(frame.height)
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let bounds = text.boundingRect(with: frame.size, options: [.usesLineFragmentOrigin, .usesFontLeading])
    let y = (frame.height - bounds.height) / 2
    text.draw(with: CGRect(x: 0, y: y, width: frame.width, height: bounds.height), options: [.usesLineFragmentOrigin, .usesFontLeading])
    NSGraphicsContext.restoreGraphicsState()
    let layer = CALayer()
    layer.frame = frame
    layer.contents = context.makeImage()
    return layer
}

func plate(_ frame: CGRect) -> CALayer {
    let layer = CALayer()
    layer.frame = frame
    layer.backgroundColor = CGColor(red: 1, green: 1, blue: 1, alpha: 0.86)
    layer.cornerRadius = 36
    return layer
}

func fade(_ layer: CALayer, from: Float, to: Float, at time: Double, duration: Double = 0.3) {
    layer.opacity = from
    let a = CABasicAnimation(keyPath: "opacity")
    a.fromValue = from
    a.toValue = to
    a.beginTime = AVCoreAnimationBeginTimeAtZero + time
    a.duration = duration
    a.fillMode = .forwards
    a.isRemovedOnCompletion = false
    layer.add(a, forKey: "fade-\(time)")
}

func overlayTool() -> AVVideoCompositionCoreAnimationTool {
    let frame = CGRect(origin: .zero, size: renderSize)
    let parent = CALayer()
    parent.frame = frame
    parent.isGeometryFlipped = true   // 上を y=0 にする
    let videoLayer = CALayer()
    videoLayer.frame = frame
    parent.addSublayer(videoLayer)

    // 見出しの帯（録画の上のほう＝ナビゲーションの段を隠す）。締めの絵に替わったら消す
    let band = CALayer()
    band.frame = CGRect(x: 0, y: 0, width: renderSize.width, height: 290)
    band.backgroundColor = cream
    parent.addSublayer(band)
    fade(band, from: 1, to: 0, at: 13)

    // 締めの絵（13〜15 秒）
    let ending = CALayer()
    ending.frame = frame
    ending.contentsGravity = .resizeAspectFill
    if let image = NSImage(contentsOf: endingURL)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
        ending.contents = image
    }
    parent.addSublayer(ending)
    fade(ending, from: 0, to: 1, at: 13, duration: 0.35)

    // 全体の上部の見出し（締めの絵の上では白い板を敷く）
    let titlePlate = plate(CGRect(x: 60, y: 30, width: 960, height: 240))
    parent.addSublayer(titlePlate)
    fade(titlePlate, from: 0, to: 1, at: 13)
    parent.addSublayer(textLayer("同じ色ののれんから\nねこを外へ", size: 68, frame: CGRect(x: 40, y: 30, width: 1000, height: 240)))

    // 締めの一言（13.2 秒から）
    let endPlate = plate(CGRect(x: 140, y: 1590, width: 800, height: 240))
    let endText = textLayer("App Storeで\nあそびば", size: 68, frame: CGRect(x: 140, y: 1590, width: 800, height: 240))
    for layer in [endPlate, endText] {
        parent.addSublayer(layer)
        fade(layer, from: 0, to: 1, at: 13.2)
    }

    return AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer: videoLayer, in: parent)
}

let done = DispatchSemaphore(value: 0)
Task {
    do { try await run() } catch { print("失敗: \(error)"); exit(1) }
    done.signal()
}
done.wait()
