Local Qwen AI for iPhone

Run Qwen 3 (0.6B & 1.7B) natively, privately, and 100% offline right on your iPhone—powered by llama.cpp and Apple Metal.

Why this exists

No cloud, no subscriptions, no data leaving your iPhone. This app brings lightweight, ultra-fast open-source AI directly to your pocket, utilizing your iPhone's GPU via Metal for instant on-device token generation.

Features

• 100% On-Device & Offline: Everything runs locally on your iPhone. Works in airplane mode.
• Built for Qwen 0.6B & 1.7B: Optimized for compact Qwen 3 .gguf models—fast responses with minimal memory footprint.
• Apple Metal Acceleration: Offloads model layers to the iPhone GPU for smooth inference speeds.
• Real-Time Streaming: Instant token-by-token output in a native iPhone chat UI.
• Tweakable Generation: Control System Prompt, Temperature, Top-P, and Context Window directly on your phone.

iPhone Requirements

• Minimum: iPhone with 4 GB RAM (e.g., iPhone 11, 12, 13) – runs Qwen 0.6B smoothly.
• Recommended: iPhone with 6 GB+ RAM (iPhone 12 Pro, 13 Pro, 14 or newer) – runs Qwen 1.7B with plenty of headroom.
• OS: iOS 17.0 or later.
• Sideloading: AltServer running on your PC/Mac and AltStore installed on your iPhone.

Installation (via AltStore)

1. Download the latest .ipa file from the Releases page directly on your iPhone.
2. Make sure AltServer is running on your PC or Mac (and your iPhone is connected via USB or on the same Wi-Fi).
3. Open AltStore on your iPhone, go to the My Apps tab, and tap the + icon in the top-left corner.
4. Select the downloaded .ipa file to install it. (Keep AltServer running occasionally to refresh the 7-day app signature).

Models

This app uses quantized .gguf versions of Qwen (Q4_K_M or Q8_0 recommended):
• Qwen 0.6B (~400 – 650 MB): Ultra-fast generation, lowest battery usage, ideal for quick replies and older iPhones.
• Qwen 1.7B (~1.1 – 1.8 GB): Smarter reasoning and better instruction following while still running fast on mobile.
(Add or import the .gguf files via the iOS Files app or download them inside the app).

Tech Stack

• UI: SwiftUI (built for iPhone)
• Inference: llama.cpp
• Models: Qwen 0.6B / Qwen 1.7B (.gguf)
• GPU Backend: Apple Metal

iPhone Caveats

• Battery & Heat: Continuous local inference pushes the chip; expect some warmth during extended chat sessions, though 0.6B/1.7B stay much cooler than larger models.
• 7-Day Sideload Limit: Free Apple Developer accounts require refreshing the app via AltStore/AltServer every 7 days.

License

MIT License – see LICENSE for details. Respect the respective licenses for Qwen and llama.cpp.
