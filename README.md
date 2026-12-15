Local Qwen AI for iPhone

Run Qwen LLMs natively, privately, and 100% offline right on your iPhone—powered by llama.cpp and Apple Metal.

Why this exists

No cloud, no subscriptions, no data leaving your iPhone. This app brings local open-source AI directly to your pocket, utilizing your iPhone's GPU via Metal for fast on-device token generation.

Features

• 100% On-Device & Offline: Everything runs locally on your iPhone. Works in airplane mode.
• Qwen GGUF Support: Tailored for quantized Qwen models (e.g., Qwen 2.5 / Qwen 3).
• Apple Metal Acceleration: Offloads model layers to the iPhone GPU for smooth inference speeds.
• Real-Time Streaming: Instant token-by-token output in a native iPhone chat UI.
• Tweakable Generation: Control System Prompt, Temperature, Top-P, and Context Window directly on your phone.

iPhone Requirements

• Minimum: iPhone with 6 GB RAM (e.g., iPhone 12 Pro, 13 Pro, 14) – best with 1.5B models.
• Recommended: iPhone with 8 GB RAM (iPhone 15 Pro, iPhone 16 / 16 Pro or newer) – smoothly runs 3B / 4B models.
• OS: iOS 17.0 or later.
• Sideloading: AltServer running on your PC/Mac and AltStore installed on your iPhone.

Installation (via AltStore)

1. Download the latest .ipa file from the Releases page directly on your iPhone.
2. Make sure AltServer is running on your PC or Mac (and your iPhone is connected via USB or on the same Wi-Fi).
3. Open AltStore on your iPhone, go to the My Apps tab, and tap the + icon in the top-left corner.
4. Select the downloaded .ipa file to install it. (Keep AltServer running occasionally to refresh the 7-day app signature).

Adding a Qwen Model

Download a quantized .gguf model from Hugging Face (Q4_K_M is the sweet spot for iPhone RAM and speed):
• 6 GB RAM iPhones: Qwen-1.5B (~1.1 GB)
• 8 GB RAM iPhones: Qwen-3B or Qwen-4B (~2.5 – 3.0 GB)
Import the .gguf file directly into the app via the iOS Files app (or download it inside the app).

Tech Stack

• UI: SwiftUI (built for iPhone)
• Inference: llama.cpp
• Model: Qwen (.gguf)
• GPU Backend: Apple Metal

iPhone Caveats

• RAM Limits (Jetsam): iOS strictly enforces app memory limits. Do not try running 7B+ models on a 6–8 GB iPhone—the OS will immediately crash the app.
• Battery & Heat: Continuous local inference pushes the chip hard; expect battery drain and warmth during long chats.

License

MIT License – see LICENSE for details. Respect the respective licenses for Qwen and llama.cpp.
