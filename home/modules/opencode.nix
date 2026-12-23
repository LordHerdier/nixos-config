# home/modules/opencode.nix
#
# LM Studio on nico (over Tailscale) as an opencode provider. The API key
# is fetched from `pass` at request time through an opencode identity, so
# it never lands in the nix store. Populate with:
#   pass insert lmstudio/api

{ pkgs, ... }:

let
  # Context limits come from LM Studio's /api/v0/models. LM Studio loads a
  # model with its own (smaller) context setting unless raised there.
  model = name: context: tools: {
    inherit name;
    limit = {
      inherit context;
      output = 32768;
    };
    capabilities = { inherit tools; };
  };
in
{
  programs.opencode = {
    enable = true;

    # Write ~/.config/opencode/opencode.json directly. The mutable mode loads
    # its file through OPENCODE_CONFIG, which the long-lived background
    # service (`opencode serve --service`) never sees once it is running.
    mutableSettings = false;

    settings = {
      experimental.identities = true;

      identities.lmstudio-pass = {
        type = "command";
        name = "pass lmstudio/api";
        command = [
          "${pkgs.pass}/bin/pass"
          "show"
          "lmstudio/api"
        ];
      };

      providers.nico = {
        name = "LM Studio (nico)";
        package = "@ai-sdk/openai-compatible";
        identity = "lmstudio-pass";
        settings.baseURL = "https://nico.tailc769e7.ts.net/v1";
        models = {
          "qwen/qwen3.5-9b" = model "Qwen3.5 9B" 262144 true;
          "google/gemma-4-12b-qat" = model "Gemma 4 12B QAT" 262144 true;
          "gemma-4-12b-it-uncensored" = model "Gemma 4 12B IT (uncensored)" 131072 true;
          "qwen3.5-9b-claude-4.6-os-auto-variable-heretic-uncensored-thinking-max-neocode-imatrix" =
            model "Qwen3.5 9B NeoCode (thinking)" 262144
              true;
          "lfm2.5-8b-a1b-hermes-agentic-coder-abliterated-v3" =
            model "LFM2.5 8B Hermes Agentic Coder" 128000
              false;
          "devstral-small-2-2512" = model "Devstral Small 2" 262144 true;
          "unsloth/DeepSeek-V4.1-Flash-1214-GGUF" = model "DeepSeek V4.1 Flash" 262144 true;
        };
      };

      model = "nico/qwen/qwen3.5-9b";
    };
  };
}
