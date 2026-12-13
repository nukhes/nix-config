{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;

  calibrePkg = pkgs.calibre.override { unrarSupport = true; };
  calibreConfigDir = "${config.xdg.configHome}/calibre";
  calibreLibraryDir = "${config.xdg.dataHome}/calibre/library";

  calibreToolbar = [
    "Add Books"
    "Edit Metadata"
    "Convert Books"
    "View"
    "Remove Books"
    "Preferences"
    "Location Manager"
    "AI Vision Metadata"
  ];
  calibreVisibility = {
    tag_browser = false;
    book_details = false;
    book_list = true;
    cover_browser = false;
    quick_view = false;
  };

  calibreDesired = pkgs.writeText "calibre-desired.json" (
    builtins.toJSON {
      "global.py.json".library_path = calibreLibraryDir;
      "dynamic.pickle.json".welcome_wizard_was_run = true;
      "gui.json" = {
        action-layout-toolbar = calibreToolbar;
        action-layout-toolbar-device = calibreToolbar;
        action-layout-toolbar-child = [ ];
        action-layout-menubar = [ ];
        action-layout-menubar-device = [ ];
        show_splash_screen = false;
        show_layout_buttons = false;
        show_vl_tabs = false;
        main_window_central_widget_state = {
          layout = "wide";
          wide_visibility = calibreVisibility;
          narrow_visibility = calibreVisibility;
        };
      };
      "gui.py.json" = {
        gui_layout = "wide";
        disable_animations = true;
        systray_icon = false;
        disable_tray_notification = true;
      };
    }
  );

  configureCalibre = pkgs.writeShellApplication {
    name = "configure-calibre";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
    text = ''
      cfg_dir="${calibreConfigDir}" lib_dir="${calibreLibraryDir}"
      mkdir -p "$cfg_dir" "$lib_dir"
      if [ ! -e "$lib_dir/metadata.db" ]; then
        CALIBRE_CONFIG_DIRECTORY="$cfg_dir" "${calibrePkg}/bin/calibredb" --with-library "$lib_dir" list >/dev/null
      fi

      while IFS= read -r fname; do
        path="$cfg_dir/$fname"
        cur="{}"
        if [ -f "$path" ] && jq -e 'type == "object"' "$path" >/dev/null 2>&1; then
          cur="$(cat "$path")"
        fi
        updated="$(jq -n --argjson cur "$cur" --slurpfile d "${calibreDesired}" --arg f "$fname" '$cur * $d[0][$f]')"
        if [ -L "$path" ] || [ ! -f "$path" ] || ! jq -ne --argjson a "$cur" --argjson b "$updated" '$a == $b' >/dev/null; then
          tmp="$(mktemp "$cfg_dir/.calibre-XXXXXX.tmp")"
          printf '%s\n' "$updated" > "$tmp"
          chmod 0644 "$tmp"
          mv -f "$tmp" "$path"
        fi
      done < <(jq -r 'keys[]' "${calibreDesired}")
    '';
  };

  xtctoolSrc = "https://github.com/chazeon/xtctool/archive/d7bff34ff835889e158ca8ff2253de06a3e825cf.tar.gz";
  wheelLibs = lib.makeLibraryPath [
    pkgs.stdenv.cc.cc.lib
    pkgs.zlib
  ];
  buildConstraints = pkgs.writeText "xtctool-build-constraints.txt" "hatchling<1.28\n";

  siteCustomize = pkgs.writeTextDir "sitecustomize.py" ''
    import atexit
    import signal
    import warnings

    signal.signal(signal.SIGINT, signal.SIG_DFL)
    warnings.filterwarnings("ignore", category=FutureWarning)

    try:
        import fitz
        import numpy as np
        from PIL import Image
        from xtctool.core.xth import XTHWriter
        from xtctool.utils.pdf import PDFConverter

        _LUT = np.array([3, 1, 2, 0], dtype=np.uint8)

        def _fast_encode_bitplanes(self, pixel_values):
            mapped = _LUT[pixel_values][:, ::-1].T
            return bytearray(np.packbits((mapped >> 1) & 1, axis=1).tobytes()), \
                   bytearray(np.packbits(mapped & 1, axis=1).tobytes())

        XTHWriter._encode_bitplanes = _fast_encode_bitplanes

        _doc_cache = {}

        def _close_all():
            for doc in _doc_cache.values():
                try:
                    doc.close()
                except Exception:
                    pass
            _doc_cache.clear()

        atexit.register(_close_all)

        def _get_doc(pdf_path):
            doc = _doc_cache.get(pdf_path)
            if doc is None or getattr(doc, "is_closed", False):
                _close_all()
                doc = fitz.open(pdf_path)
                _doc_cache[pdf_path] = doc
            return doc

        def _fast_get_page_count(self, pdf_path):
            return len(_get_doc(pdf_path))

        def _fast_render_page(self, pdf_path, page_num):
            doc = _get_doc(pdf_path)
            idx = page_num - 1
            if idx < 0 or idx >= len(doc):
                raise ValueError(f"Page {page_num} out of range (1-{len(doc)})")
            pix = doc[idx].get_pixmap(matrix=fitz.Matrix(self.zoom, self.zoom))
            return Image.frombytes("RGB", (pix.width, pix.height), pix.samples)

        PDFConverter.get_page_count = _fast_get_page_count
        PDFConverter.render_page = _fast_render_page
    except Exception:
        pass
  '';

  xtctoolConfig = (pkgs.formats.toml { }).generate "xtctool.toml" {
    output = {
      format = "xth";
      width = 480;
      height = 800;
      resample_method = "BOX";
    };
    xth = {
      dither = false;
      threshold1 = 85;
      threshold2 = 170;
      threshold3 = 245;
    };
  };

  pdfToXtc = pkgs.writeShellApplication {
    name = "pdf-to-xtc";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.qpdf
      pkgs.uv
    ];
    text = ''
      case "''${1:-}" in -h|--help) printf 'Usage: pdf-to-xtc <PDF_DIR> [OUT_DIR]\n'; exit 0 ;; esac
      if [ "$#" -lt 1 ] || [ "$#" -gt 2 ] || [ ! -d "$1" ]; then
        printf 'Usage: pdf-to-xtc <PDF_DIR> [OUT_DIR]\n' >&2
        exit 1
      fi

      src="''${1%/}"; src="''${src:-/}"
      out="''${2:-$src/xtc-out}"
      mapfile -d "" pdfs < <(find "$src" -maxdepth 1 -type f -iname '*.pdf' -print0 | sort -z)
      if [ "''${#pdfs[@]}" -eq 0 ]; then
        printf 'pdf-to-xtc: no PDFs found in %s\n' "$src" >&2
        exit 1
      fi

      mkdir -p "$out"
      work="$(mktemp -d)"
      trap 'rm -rf "$work"' EXIT
      trap 'exit 130' INT TERM

      export UV_CACHE_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/xtctool-uv"
      export UV_PYTHON="${pkgs.python3}/bin/python3" UV_PYTHON_DOWNLOADS=never UV_NO_CONFIG=1 PYTHONWARNINGS=ignore
      export PYTHONPATH="${siteCustomize}''${PYTHONPATH:+:$PYTHONPATH}"
      ${lib.optionalString isLinux ''export LD_LIBRARY_PATH="${wheelLibs}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"''}

      chunk=50 total="''${#pdfs[@]}" n=0 failed=0
      for pdf in "''${pdfs[@]}"; do
        n=$((n + 1))
        name="$(basename "$pdf")"
        dest="$out/''${name%.*}.xtch"
        ln -sfn "$(realpath "$pdf")" "$work/in.pdf"
        rm -f "$work/out.xtc"

        if ! pages="$(qpdf --warning-exit-0 --show-npages "$work/in.pdf" 2>/dev/null)"; then
          failed=$((failed + 1))
          printf '[%d/%d] %s FAILED (unreadable PDF)\n' "$n" "$total" "$name" >&2
          continue
        fi

        ranges=()
        for ((s = 1; s <= pages; s += chunk)); do
          e=$((s + chunk - 1 > pages ? pages : s + chunk - 1))
          ranges+=("$work/in.pdf:$s-$e")
        done

        printf '[%d/%d] %s (%d pages)\n' "$n" "$total" "$name" "$pages"
        if uvx --quiet --build-constraints ${buildConstraints} \
          --from "xtctool[markdown] @ ${xtctoolSrc}" \
          xtctool convert -c ${xtctoolConfig} -o "$work/out.xtc" "''${ranges[@]}" >/dev/null && [ -s "$work/out.xtc" ]; then
          [ "$(head -c 3 "$work/out.xtc" || true)" = "XTC" ] \
            && printf 'H' | dd of="$work/out.xtc" bs=1 seek=3 count=1 conv=notrunc status=none
          mv -f "$work/out.xtc" "$dest"
          printf '  -> %s\n' "$dest"
        else
          failed=$((failed + 1))
          printf '  FAILED\n' >&2
        fi
      done
      [ "$failed" -eq 0 ]
    '';
  };
in
{
  programs.obsidian.enable = true;

  home.packages = [ pdfToXtc ] ++ lib.optional isLinux calibrePkg;

  home.activation.configureCalibre = lib.mkIf isLinux (
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if ! ${pkgs.procps}/bin/pgrep -x calibre >/dev/null 2>&1; then
        run ${lib.getExe configureCalibre}
      fi
    ''
  );
}
