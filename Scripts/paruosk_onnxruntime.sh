#!/bin/sh
# Parsisiunčia ONNX Runtime 1.22.2 statinį iOS/macOS paketą (tą patį, kurį naudoja sherpa-onnx; HF csukuangfj/ios-onnxruntime)
# ir sudeda jį į standartinę Swift Package Manager formą: Frameworks/onnxruntime.xcframework/<architektūra>/libonnxruntime.a + Headers.
# Naudojimas:  sh Scripts/paruosk_onnxruntime.sh
set -e
V=1.22.2
B="https://huggingface.co/csukuangfj/ios-onnxruntime/resolve/main/$V/onnxruntime.xcframework"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
D="$ROOT/Frameworks/onnxruntime.xcframework"
mkdir -p "$D"
for S in ios-arm64 ios-arm64_x86_64-simulator macos-arm64_x86_64; do
  mkdir -p "$D/$S/Headers"
  [ -s "$D/$S/libonnxruntime.a" ] || curl -sSfL -o "$D/$S/libonnxruntime.a" "$B/$S/onnxruntime.a"
  cp "$ROOT/Sources/COnnxRuntime/include/onnxruntime_c_api.h" "$D/$S/Headers/"
  echo "$S: $(wc -c < "$D/$S/libonnxruntime.a") B"
done
cat > "$D/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>AvailableLibraries</key>
	<array>
		<dict>
			<key>BinaryPath</key><string>libonnxruntime.a</string>
			<key>HeadersPath</key><string>Headers</string>
			<key>LibraryIdentifier</key><string>ios-arm64</string>
			<key>LibraryPath</key><string>libonnxruntime.a</string>
			<key>SupportedArchitectures</key><array><string>arm64</string></array>
			<key>SupportedPlatform</key><string>ios</string>
		</dict>
		<dict>
			<key>BinaryPath</key><string>libonnxruntime.a</string>
			<key>HeadersPath</key><string>Headers</string>
			<key>LibraryIdentifier</key><string>ios-arm64_x86_64-simulator</string>
			<key>LibraryPath</key><string>libonnxruntime.a</string>
			<key>SupportedArchitectures</key><array><string>arm64</string><string>x86_64</string></array>
			<key>SupportedPlatform</key><string>ios</string>
			<key>SupportedPlatformVariant</key><string>simulator</string>
		</dict>
		<dict>
			<key>BinaryPath</key><string>libonnxruntime.a</string>
			<key>HeadersPath</key><string>Headers</string>
			<key>LibraryIdentifier</key><string>macos-arm64_x86_64</string>
			<key>LibraryPath</key><string>libonnxruntime.a</string>
			<key>SupportedArchitectures</key><array><string>arm64</string><string>x86_64</string></array>
			<key>SupportedPlatform</key><string>macos</string>
		</dict>
	</array>
	<key>CFBundlePackageType</key><string>XFWK</string>
	<key>XCFrameworkFormatVersion</key><string>1.0</string>
</dict>
</plist>
PLIST
echo "Paruošta: $D"
