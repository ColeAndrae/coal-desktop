import AppKit

struct Shot: Decodable {
    let file, keys: String
    let seconds: Double
}
let dir = URL(fileURLWithPath: ".build/frames", isDirectory: true)
let width = 1920, height = 1280
let surface = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width*4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let paper = NSGraphicsContext(cgContext: surface, flipped: false)
let ink = NSColor(srgbRed: 0.6, green: 0.83, blue: 0.78, alpha: 1)
let dim = NSColor(white: 0.63, alpha: 1)
func type(_ s: String, _ x: CGFloat, _ y: CGFloat, _ font: NSFont, _ color: NSColor, centered: Bool = false) {
    let t = NSAttributedString(string: s, attributes: [.font:font, .foregroundColor:color])
    t.draw(at: NSPoint(x: x - (centered ? t.size().width/2 : 0), y: y - t.size().height/2))
}
func mark(x: CGFloat, y: CGFloat, size: CGFloat) {
    for i in 0...1 {
        let path = NSBezierPath(roundedRect: NSRect(x:x+CGFloat(i)*size*0.52,y:y,width:size*0.41,height:size),
                                xRadius:size*0.09,yRadius:size*0.09)
        (i == 0 ? NSColor.white : ink).setFill()
        path.fill()
    }
}

if CommandLine.arguments.contains("--icon") {
    let folder = URL(fileURLWithPath: ".build/Coal.iconset", isDirectory:true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories:true)
    for px in [16,32,128,256,512] {
        for k in [1,2] {
            let s = px*k
            let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:s,pixelsHigh:s,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
            NSGraphicsContext.current!.cgContext.scaleBy(x:Double(s)/100,y:Double(s)/100)
            NSColor(srgbRed:0.08,green:0.09,blue:0.11,alpha:1).setFill()
            NSBezierPath(roundedRect:NSRect(x:8,y:8,width:84,height:84),xRadius:19,yRadius:19).fill()
            mark(x:30,y:28,size:44)
            let suffix = k == 1 ? "" : "@2x"
            try bitmap.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent("icon_\(px)x\(px)\(suffix).png"))
        }
    }
    exit(0)
}

let shots = try JSONDecoder().decode([Shot].self, from: Data(contentsOf: dir.appendingPathComponent("sequence.json")))
surface.scaleBy(x: CGFloat(width)/1320, y: CGFloat(height)/880)
var last = ""
var elapsed = 0.0
let total = shots.reduce(0.0) { $0 + $1.seconds }
for shot in shots {
    try autoreleasepool {
        let url = dir.appendingPathComponent(shot.file)
        guard let image = NSBitmapImageRep(data: try Data(contentsOf: url))?.cgImage else { throw CocoaError(.fileReadCorruptFile) }
        let count = max(1,Int((shot.seconds*30).rounded()))
        let animate = last != shot.keys
        for i in 0..<count {
            NSGraphicsContext.current = paper
            if i == 0 {
                NSColor(srgbRed:7/255, green:8/255, blue:10/255,alpha:1).setFill()
                NSRect(x:0,y:0,width:1320,height:880).fill()
                surface.interpolationQuality = .high
                surface.draw(image, in:CGRect(x:0,y:56,width:1320,height:824))
                mark(x:26,y:25,size:22)
                type("Coal",60,36,.systemFont(ofSize:23,weight:.semibold),.white)
                type(" /   Orbit",117,35,.systemFont(ofSize:19,weight:.regular),dim)
            }
            NSColor(srgbRed:7/255, green:8/255, blue:10/255,alpha:1).setFill()
            NSRect(x:240,y:4,width:1080,height:58).fill()
            let t = animate ? 1 - pow(1-min(1,Double(i+1)/6),3) : 1
            type(shot.keys,660,36-5*(1-t),.monospacedSystemFont(ofSize:19,weight:.medium),ink.withAlphaComponent(t),centered:true)
            let progress = (elapsed + Double(i)/30)/total
            for (length,color) in [(155.0,NSColor(white:0.22,alpha:1)),(155.0*min(1,progress),ink)] {
                color.setFill()
                NSBezierPath(roundedRect: NSRect(x:1138,y:34,width:length,height:3),xRadius:1.5,yRadius:1.5).fill()
            }
            let data = Data(bytesNoCopy: surface.data!, count: height*width*4, deallocator:.none)
            try FileHandle.standardOutput.write(contentsOf:data)
        }
        elapsed += shot.seconds
        last = shot.keys
    }
}
