{ lib, pkgs, ... }:

let
  feed = url: title: tags: { inherit url title tags; };
in
{
  programs.newsboat = {
    enable = true;
    autoReload = true;
    browser = lib.mkIf (!pkgs.stdenv.hostPlatform.isLinux) "open";

    urls = [
      (feed "https://www.theguardian.com/world/rss" "The Guardian - World" [
        "world"
        "en"
      ])
      (feed "https://feeds.npr.org/1001/rss.xml" "NPR News" [
        "world"
        "en"
      ])
      (feed "https://rss.dw.com/rdf/rss-en-all" "DW World News" [
        "world"
        "en"
      ])
      (feed "https://www.aljazeera.com/xml/rss/all.xml" "Al Jazeera English" [
        "world"
        "en"
      ])
      (feed "https://feeds.propublica.org/propublica/main" "ProPublica" [
        "investigative"
        "en"
      ])
      (feed "https://agenciabrasil.ebc.com.br/rss/ultimasnoticias/feed.xml" "Agência Brasil" [
        "brasil"
        "pt"
      ])
      (feed "https://apublica.org/feed/" "Agência Pública" [
        "brasil"
        "investigative"
        "pt"
      ])
      (feed "https://news.ycombinator.com/rss" "Hacker News" [
        "tech"
        "news"
      ])
      (feed "https://lobste.rs/rss" "Lobsters" [
        "tech"
        "dev"
      ])
      (feed "https://github.com/trending.atom" "GitHub Trending" [
        "dev"
        "code"
      ])
    ];

    extraConfig = ''
      html-renderer "${pkgs.html2text}/bin/html2text -utf8 -width 80"
      color listnormal default default
      color listfocus black yellow bold
      bind-key j down
      bind-key k up
    '';
  };
}
