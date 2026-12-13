let
  mk =
    attrs:
    {
      tool_call = false;
      reasoning = false;
      vision = false;
    }
    // attrs;
in
[
  (mk {
    id = "qwen2.5-coder:3b";
    name = "Qwen 2.5 Coder 3B (Rápido · CPU/GPU)";
    tool_call = true;
  })
  (mk {
    id = "llama3.2:3b";
    name = "Llama 3.2 3B (Chat Rápido · CPU/GPU)";
    tool_call = true;
  })
  (mk {
    id = "gemma3:4b";
    name = "Gemma 3 4B";
    vision = true;
  })
  (mk {
    id = "deepseek-r1:8b";
    name = "DeepSeek R1 8B (Raciocínio · Xeon 32GB)";
    reasoning = true;
  })
  (mk {
    id = "cognitivecomputations/dolphin-mistral-nemo:12b";
    name = "Dolphin 2.9.4 Mistral Nemo 12B (Uncensored · Xeon 32GB)";
    tool_call = true;
  })
  (mk {
    id = "qwen3-vl:30b";
    name = "Qwen 3.0 30B";
    tool_call = true;
    vision = true;
  })
  (mk {
    id = "minicpm-v";
    name = "MiniCPM-V";
    tool_call = true;
    vision = true;
  })
]
