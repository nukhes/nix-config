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
    name = "qwen 2.5 coder 3b (fast, cpu/gpu)";
    tool_call = true;
  })
  (mk {
    id = "llama3.2:3b";
    name = "llama 3.2 3b (fast chat, cpu/gpu)";
    tool_call = true;
  })
  (mk {
    id = "gemma3:4b";
    name = "gemma 3 4b";
    vision = true;
  })
  (mk {
    id = "deepseek-r1:8b";
    name = "deepseek r1 8b (reasoning, xeon 32gb)";
    reasoning = true;
  })
  (mk {
    id = "cognitivecomputations/dolphin-mistral-nemo:12b";
    name = "dolphin 2.9.4 mistral nemo 12b (uncensored, xeon 32gb)";
    tool_call = true;
  })
  (mk {
    id = "qwen3-vl:30b";
    name = "qwen 3.0 30b";
    tool_call = true;
    vision = true;
  })
  (mk {
    id = "minicpm-v";
    name = "minicpm-v";
    tool_call = true;
    vision = true;
  })
]
