import AppKit
import AVFoundation

// See make.sh. It's one continuous shot, filmed in three parts. They're filmed clean and kept; words and sound go on at the end, so changing those is quick.
setvbuf(stdout, nil, _IONBF, 0)
for f in ["Geist", "GeistMono"] { CTFontManagerRegisterFontsForURL(home.appending(path: "../../apps/mac/Resources/Fonts/" + f + ".ttf") as CFURL, .process, nil) }
let shots: [(name: String, from: Int, to: Int)] = [("open", 0, 402), ("lid", 402, 714), ("desk", 714, 1470)]
let args = CommandLine.arguments, film = Film(), fps = 60.0, draft = args.contains("draft"), folder = home.appending(path: draft ? "build/draft" : "build/final")
try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func board(_ w: Int, _ h: Int) -> CGContext {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: rgb, bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)!
    c.setShouldSmoothFonts(false); c.interpolationQuality = .high; return c
}
func shoot(_ tracer: Tracer, _ n: Int, _ c: CGContext) {
    let t = Double(n) / fps, lid = shots[1].from..<shots[1].to ~= n, subs = draft ? 8 : 32
    _ = tracer.frame(n, subs: subs, samples: draft ? 1 : lid ? 7 : 2) { film.pose(t + $0 * 0.5 / fps) }; tracer.copy(to: c)
}
/// Writes frames to a file as they're drawn.
final class Tape {
    let writer: AVAssetWriter, input: AVAssetWriterInput, feed: AVAssetWriterInputPixelBufferAdaptor; var sound: AVAssetWriterInput?
    static let color = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
    init(_ url: URL, _ w: Int, _ h: Int, final: Bool) {
        try? FileManager.default.removeItem(at: url); writer = try! AVAssetWriter(outputURL: url, fileType: final ? .mp4 : .mov); writer.shouldOptimizeForNetworkUse = final
        var s: [String: Any] = [AVVideoCodecKey: final ? AVVideoCodecType.h264 : .proRes422HQ, AVVideoWidthKey: w, AVVideoHeightKey: h, AVVideoColorPropertiesKey: Tape.color]
        if final { s[AVVideoCompressionPropertiesKey] = [AVVideoAverageBitRateKey: 10_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel, AVVideoExpectedSourceFrameRateKey: 60, AVVideoMaxKeyFrameIntervalKey: 120] }
        input = AVAssetWriterInput(mediaType: .video, outputSettings: s); feed = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h]); writer.add(input)
        if final { sound = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]); writer.add(sound!) }
        writer.startWriting(); writer.startSession(atSourceTime: .zero)
    }
    func add(_ c: CGContext, _ n: Int) {
        var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, feed.pixelBufferPool!, &b); CVPixelBufferLockBaseAddress(b!, [])
        for y in 0..<c.height { memcpy(CVPixelBufferGetBaseAddress(b!)! + y * CVPixelBufferGetBytesPerRow(b!), c.data! + y * c.bytesPerRow, c.width * 4) }
        CVPixelBufferUnlockBaseAddress(b!, []); while !input.isReadyForMoreMediaData { usleep(500) }; feed.append(b!, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: CMTimeScale(fps)))
    }
    func close() { input.markAsFinished(); sound?.markAsFinished(); let done = DispatchSemaphore(value: 0); writer.finishWriting { done.signal() }; done.wait(); precondition(writer.status == .completed, "\(writer.error!)") }
}
/// Reads a file's frames or sound in order.
func samples(_ url: URL, _ kind: AVMediaType, _ settings: [String: Any], _ use: (CMSampleBuffer) -> Void) {
    let asset = AVURLAsset(url: url), r = try! AVAssetReader(asset: asset), o = AVAssetReaderTrackOutput(track: asset.tracks(withMediaType: kind)[0], outputSettings: settings); r.add(o); r.startReading()
    while autoreleasepool(invoking: { if let b = o.copyNextSampleBuffer() { use(b); return true }; return false }) {}
}

switch args[1] {
case "still":  // still <out folder> <time>…
    let tracer = Tracer(film.desk), c = board(Tracer.w, Tracer.h), full = board(Int(W), Int(H))
    for a in args[3...] { guard let t = Double(a) else { continue }; shoot(tracer, Int(t * fps), c); full.draw(c.makeImage()!, in: CGRect(x: 0, y: 0, width: W, height: H)); film.overlay(t, full); try! NSBitmapImageRep(cgImage: full.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(filePath: args[2]).appending(path: String(format: "%05.2f.png", t))) }
case "shoot":  // shoot <name>…
    let tracer = Tracer(film.desk), c = board(Tracer.w, Tracer.h)
    for s in shots where args.contains(s.name) { let start = Date(), tape = Tape(folder.appending(path: s.name + ".mov"), c.width, c.height, final: false); for n in s.from..<s.to { autoreleasepool { shoot(tracer, n, c); tape.add(c, n - s.from) } }; tape.close(); print(s.name, "filmed in", Int(-start.timeIntervalSinceNow), "s") }
default:       // finish <out.mp4> <sound.wav>
    let tape = Tape(home.appending(path: args[2]), Int(W), Int(H), final: true), c = board(Int(W), Int(H)); var n = 0
    let voice = DispatchQueue(label: "sound"), heard = DispatchSemaphore(value: 0)
    voice.async { samples(home.appending(path: args[3]), .audio, [AVFormatIDKey: kAudioFormatLinearPCM]) { b in while !tape.sound!.isReadyForMoreMediaData { usleep(500) }; tape.sound!.append(b) }; tape.sound!.markAsFinished(); tape.sound = nil; heard.signal() }
    for s in shots { samples(folder.appending(path: s.name + ".mov"), .video, [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]) { b in
        let p = CMSampleBufferGetImageBuffer(b)!, w = CVPixelBufferGetWidth(p), h = CVPixelBufferGetHeight(p), row = CVPixelBufferGetBytesPerRow(p); CVPixelBufferLockBaseAddress(p, .readOnly); let from = CVPixelBufferGetBaseAddress(p)!
        if w == c.width { for y in 0..<h { memcpy(c.data! + y * c.bytesPerRow, from + y * row, w * 4) } }
        else { let i = CGContext(data: from, width: w, height: h, bitsPerComponent: 8, bytesPerRow: row, space: rgb, bitmapInfo: c.bitmapInfo.rawValue)!.makeImage()!; c.draw(i, in: CGRect(x: 0, y: 0, width: W, height: H)) }
        CVPixelBufferUnlockBaseAddress(p, .readOnly); film.overlay(Double(n) / fps, c); tape.add(c, n); n += 1
    } }
    heard.wait(); tape.close(); print("finished", args[2], n, "frames")
}
