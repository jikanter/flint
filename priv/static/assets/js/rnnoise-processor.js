// RNNoise AudioWorklet Processor
// Processes 480-sample frames (10ms at 48kHz) through RNNoise WASM for noise suppression.
// Uses @jitsi/rnnoise-wasm Emscripten module (exports: _rnnoise_create, _rnnoise_process_frame,
// _rnnoise_destroy, _malloc, _free, HEAPF32).

const FRAME_SIZE = 480; // 10ms at 48kHz

class RNNoiseProcessor extends AudioWorkletProcessor {
  constructor() {
    super();
    this.module = null;
    this.state = null;
    this.inputPtr = null;
    this.outputPtr = null;
    this.buffer = new Float32Array(FRAME_SIZE);
    this.bufferIndex = 0;
    this.outputBuffer = new Float32Array(FRAME_SIZE);
    this.hasProcessedFrame = false;
    this.enabled = true;

    this.port.onmessage = (event) => {
      if (event.data.type === "init") {
        this.initRNNoise(event.data.wasmUrl);
      } else if (event.data.type === "toggle") {
        this.enabled = event.data.enabled;
      }
    };
  }

  async initRNNoise(wasmUrl) {
    try {
      const response = await fetch(wasmUrl);
      const wasmBytes = await response.arrayBuffer();

      // Instantiate the raw WASM module
      const { instance } = await WebAssembly.instantiate(wasmBytes);
      const exports = instance.exports;

      // The Jitsi WASM exports: e=rnnoise_init, f=rnnoise_create, g=malloc,
      // h=rnnoise_destroy, i=free, j=rnnoise_process_frame, plus memory
      this.module = {
        memory: exports.memory || exports.a,
        rnnoise_init: exports.e || exports._rnnoise_init,
        rnnoise_create: exports.f || exports._rnnoise_create,
        rnnoise_destroy: exports.h || exports._rnnoise_destroy,
        rnnoise_process_frame: exports.j || exports._rnnoise_process_frame,
        malloc: exports.g || exports._malloc,
        free: exports.i || exports._free
      };

      // Initialize and create state
      if (this.module.rnnoise_init) {
        this.module.rnnoise_init();
      }
      this.state = this.module.rnnoise_create();

      // Pre-allocate buffers (480 floats = 1920 bytes each)
      this.inputPtr = this.module.malloc(FRAME_SIZE * 4);
      this.outputPtr = this.module.malloc(FRAME_SIZE * 4);

      this.port.postMessage({ type: "ready" });
    } catch (err) {
      // Fallback: passthrough mode
      this.port.postMessage({ type: "error", error: err.message });
    }
  }

  process(inputs, outputs) {
    const input = inputs[0];
    const output = outputs[0];

    if (!input || !input[0]) return true;

    const inputData = input[0];
    const outputData = output[0];

    if (!this.enabled || !this.module || !this.state) {
      outputData.set(inputData);
      return true;
    }

    // Buffer input samples until we have a full 480-sample frame
    for (let i = 0; i < inputData.length; i++) {
      this.buffer[this.bufferIndex++] = inputData[i] * 32768; // float → int16 range

      if (this.bufferIndex >= FRAME_SIZE) {
        // Copy input buffer to WASM heap
        const heapIn = new Float32Array(
          this.module.memory.buffer,
          this.inputPtr,
          FRAME_SIZE
        );
        heapIn.set(this.buffer);

        // Process frame through RNNoise
        const vadProb = this.module.rnnoise_process_frame(
          this.state,
          this.outputPtr,
          this.inputPtr
        );

        // Read denoised output from WASM heap
        const heapOut = new Float32Array(
          this.module.memory.buffer,
          this.outputPtr,
          FRAME_SIZE
        );
        this.outputBuffer.set(heapOut);

        this.bufferIndex = 0;
        this.hasProcessedFrame = true;

        // Report VAD probability back to main thread (0.0-1.0)
        this.port.postMessage({ type: "vad", probability: vadProb });
      }
    }

    // Output processed samples (convert back from int16 range)
    if (this.hasProcessedFrame) {
      for (let i = 0; i < outputData.length; i++) {
        outputData[i] = (this.outputBuffer[i] || 0) / 32768;
      }
    } else {
      outputData.set(inputData);
    }

    return true;
  }
}

registerProcessor("rnnoise-processor", RNNoiseProcessor);
