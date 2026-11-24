import Accelerate
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins

final class ScreenRendererByGPU: ScreenRenderer {
    var bounds: CGRect = .init(origin: .zero, size: Screen.size)
    let imageOptions: [CIImageOption: Any]?
    var synchronizationClock: CMClock?
    var presentationTimeStamp: CMTime = .zero

    let context: CIContext

    var backgroundColor = CGColor(red: 0x00, green: 0x00, blue: 0x00, alpha: 0x00) {
        didSet {
            guard backgroundColor != oldValue else {
                return
            }
            backgroundCIColor = CIColor(cgColor: backgroundColor)
        }
    }

    private var canvas: CIImage = .init()
    private var images: [ScreenObject: CIImage] = [:]
    private var pixelBuffer: CVPixelBuffer?
    private let dynamicRangeMode: DynamicRangeMode
    private let outputColorSpace: CGColorSpace?
    private var backgroundCIColor = CIColor()
    private var roundedRectangleFactory = RoundedRectangleFactory()

    init(dynamicRangeMode: DynamicRangeMode) {
        self.dynamicRangeMode = dynamicRangeMode
        switch dynamicRangeMode {
        case .sdr:
            let srgb = CGColorSpace(name: CGColorSpace.sRGB)
            outputColorSpace = srgb
            let options: [CIContextOption: Any]? = srgb.map {
                [
                    .workingFormat: CIFormat.RGBAh.rawValue,
                    .workingColorSpace: $0,
                    .outputColorSpace: $0
                ]
            }
            if let device = MTLCreateSystemDefaultDevice() {
                context = CIContext(mtlDevice: device, options: options)
            } else {
                context = CIContext(options: options)
            }
            imageOptions = srgb.map { [.colorSpace: $0] }
        case .hdr:
            outputColorSpace = dynamicRangeMode.colorSpace
            context = dynamicRangeMode.makeCIContext()
            imageOptions = dynamicRangeMode.colorSpace.map { [.colorSpace: $0] }
        }
    }

    func setTarget(_ pixelBuffer: CVPixelBuffer?) {
        guard let pixelBuffer else {
            return
        }
        self.pixelBuffer = pixelBuffer
        canvas = CIImage(color: backgroundCIColor).cropped(to: bounds)
    }

    func layout(_ screenObject: ScreenObject) {
        guard let image: CIImage = screenObject.makeImage(self) else {
            return
        }
        if 0 < screenObject.cornerRadius {
            if let mask = roundedRectangleFactory.cornerRadius(screenObject.bounds.size, cornerRadius: screenObject.cornerRadius) {
                images[screenObject] = image.applyingFilter("CIBlendWithAlphaMask", parameters: [
                    "inputMaskImage": mask
                ])
            } else {
                images[screenObject] = image
            }
        } else {
            images[screenObject] = image
        }
    }

    func draw(_ screenObject: ScreenObject) {
        guard let image = images[screenObject] else {
            return
        }
        let origin = screenObject.bounds.origin
        let translateY = bounds.height - origin.y - screenObject.bounds.height
        if origin.x == 0 && translateY == 0 {
            canvas = image
                .composited(over: canvas)
        } else {
            canvas = image
                .transformed(by: .init(translationX: origin.x, y: translateY))
                .composited(over: canvas)
        }
    }

    func render() {
        guard let pixelBuffer else {
            return
        }
        context.render(canvas.cropped(to: bounds), to: pixelBuffer, bounds: bounds, colorSpace: outputColorSpace)
        dynamicRangeMode.attach(pixelBuffer)
    }
}
