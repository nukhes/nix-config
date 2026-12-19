{
  config,
  lib,
  pkgs,
  ...
}:

let
  hasStylix = config.stylix.enable or false;
  fontName = config.my.font.name;
in
{
  home.packages = lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.tor-browser;

  programs.firefox = {
    enable = true;

    policies = {
      DisableTelemetry = true;
      DisableFirefoxStudies = true;
      DisablePocket = true;
      DontCheckDefaultBrowser = true;
      SearchEngines = {
        Default = "Google";
        Remove = [
          "Bing"
          "Amazon.com"
          "eBay"
          "Twitter"
          "Perplexity"
        ];
      };
    };

    profiles.default-profile.settings = {
      "accessibility.typeaheadfind.flashBar" = 0;
      "app.normandy.api_url" = "";
      "app.normandy.enabled" = false;
      "app.shield.optoutstudies.enabled" = false;
      "breakpad.reportURL" = "";
      "browser.aboutConfig.showWarning" = false;
      "browser.aboutwelcome.enabled" = false;
      "browser.ai.control.default" = "blocked";
      "browser.bookmarks.openInTabClosesMenu" = false;
      "browser.cache.disk.enable" = false;
      "browser.compactmode.show" = true;
      "browser.contentblocking.category" = "standard";
      "browser.discovery.enabled" = false;
      "browser.download.autohideButton" = false;
      "browser.download.folderList" = 1;
      "browser.download.manager.addToRecentDocs" = false;
      "browser.download.open_pdf_attachments_inline" = true;
      "browser.download.start_downloads_in_tmp_dir" = true;
      "browser.download.useDownloadDir" = true;
      "browser.formfill.enable" = false;
      "browser.menu.showViewImageInfo" = true;
      "browser.ml.chat.enabled" = false;
      "browser.ml.chat.menu" = false;
      "browser.ml.enable" = false;
      "browser.ml.linkPreview.enabled" = false;
      "browser.newtabpage.activity-stream.asrouter.userprefs.cfr.addons" = false;
      "browser.newtabpage.activity-stream.asrouter.userprefs.cfr.features" = false;
      "browser.newtabpage.activity-stream.default.sites" = "";
      "browser.newtabpage.activity-stream.feeds.section.topstories" = false;
      "browser.newtabpage.activity-stream.feeds.telemetry" = false;
      "browser.newtabpage.activity-stream.showSponsored" = false;
      "browser.newtabpage.activity-stream.showSponsoredCheckboxes" = false;
      "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
      "browser.newtabpage.activity-stream.telemetry" = false;
      "browser.newtabpage.enabled" = false;
      "browser.places.speculativeConnect.enabled" = false;
      "browser.preferences.moreFromMozilla" = false;
      "browser.privateWindowSeparation.enabled" = false;
      "browser.privatebrowsing.forceMediaMemoryCache" = true;
      "browser.privatebrowsing.resetPBM.enabled" = true;
      "browser.safebrowsing.downloads.remote.block_potentially_unwanted" = false;
      "browser.safebrowsing.downloads.remote.block_uncommon" = false;
      "browser.safebrowsing.downloads.remote.enabled" = false;
      "browser.safebrowsing.provider.google4.dataSharingURL" = "";
      "browser.search.separatePrivateDefault.ui.enabled" = true;
      "browser.search.serpEventTelemetryCategorization.regionEnabled" = false;
      "browser.search.suggest.enabled" = false;
      "browser.search.update" = false;
      "browser.sessionhistory.max_entries" = 6;
      "browser.sessionstore.interval" = 60000;
      "browser.shell.checkDefaultBrowser" = false;
      "browser.startup.homepage" = "chrome://browser/content/blanktab.html";
      "browser.startup.homepage_override.mstone" = "ignore";
      "browser.tabs.crashReporting.sendReport" = false;
      "browser.tabs.groups.smart.enabled" = false;
      "browser.tabs.inTitlebar" = lib.mkDefault (if pkgs.stdenv.hostPlatform.isLinux then 0 else 1);
      "browser.toolbars.bookmarks.visibility" = "never";
      "browser.translations.automaticallyPopup" = false;
      "browser.translations.enable" = false;
      "browser.uitour.enabled" = false;
      "browser.urlbar.groupLabels.enabled" = false;
      "browser.urlbar.quicksuggest.enabled" = false;
      "browser.urlbar.scotchBonnet.enableOverride" = false;
      "browser.urlbar.speculativeConnect.enabled" = false;
      "browser.urlbar.trending.featureGate" = false;
      "browser.urlbar.trimHttps" = true;
      "browser.urlbar.untrimOnUserInteraction.featureGate" = true;
      "browser.xul.error_pages.expert_bad_cert" = true;
      "captivedetect.canonicalURL" = "";
      "datareporting.healthreport.uploadEnabled" = false;
      "datareporting.policy.dataSubmissionEnabled" = false;
      "datareporting.usage.uploadEnabled" = false;
      "dom.security.https_only_mode" = true;
      "dom.security.https_only_mode_error_page_user_suggestions" = true;
      "editor.truncate_user_pastes" = false;
      "extensions.formautofill.creditCards.enabled" = false;
      "extensions.getAddons.cache.enabled" = false;
      "extensions.getAddons.showPane" = false;
      "extensions.htmlaboutaddons.recommendations.enabled" = false;
      "findbar.highlightAll" = true;
      "full-screen-api.transition-duration.enter" = "0 0";
      "full-screen-api.transition-duration.leave" = "0 0";
      "full-screen-api.warning.timeout" = 0;
      "general.smoothScroll" = false;
      "geo.provider.network.url" = "https://beacondb.net/v1/geolocate";
      "gfx.canvas.accelerated.cache-size" = lib.mkDefault 256;
      "gfx.webrender.all" = lib.mkDefault true;
      "layout.word_select.eat_space_to_next_word" = false;
      "media.eme.enabled" = true;
      "media.hardwaremediakeys.enabled" = false;
      "media.memory_cache_max_size" = lib.mkDefault 65536;
      "network.IDN_show_punycode" = true;
      "network.auth.subresource-http-auth-allow" = 1;
      "network.captive-portal-service.enabled" = false;
      "network.connectivity-service.enabled" = false;
      "network.dns.disablePrefetch" = true;
      "network.dns.disablePrefetchFromHTTPS" = true;
      "network.early-hints.preconnect.max_connections" = 0;
      "network.http.referer.XOriginTrimmingPolicy" = 2;
      "network.http.referer.disallowCrossSiteRelaxingDefault.top_navigation" = true;
      "network.http.speculative-parallel-limit" = 0;
      "network.prefetch-next" = false;
      "nimbus.rollouts.enabled" = false;
      "pdfjs.enableScripting" = false;
      "permissions.default.desktop-notification" = 2;
      "permissions.default.geo" = 2;
      "permissions.manager.defaultsUrl" = "";
      "privacy.antitracking.isolateContentScriptResources" = true;
      "privacy.bounceTrackingProtection.mode" = 1;
      "privacy.clearHistory.cookiesAndStorage" = false;
      "privacy.clearHistory.formdata" = true;
      "privacy.fingerprintingProtection" = true;
      "privacy.globalprivacycontrol.enabled" = true;
      "privacy.history.custom" = true;
      "privacy.query_stripping.enabled" = true;
      "privacy.query_stripping.enabled.pbmode" = true;
      "privacy.resistFingerprinting" = false;
      "privacy.sanitize.timeSpan" = 0;
      "privacy.spoof_english" = 2;
      "privacy.trackingprotection.emailtracking.enabled" = true;
      "privacy.trackingprotection.enabled" = true;
      "privacy.trackingprotection.socialtracking.enabled" = true;
      "privacy.userContext.ui.enabled" = true;
      "screenshots.browser.component.last-saved-method" = "copy";
      "security.csp.reporting.enabled" = false;
      "security.ssl.treat_unsafe_negotiation_as_broken" = true;
      "security.tls.enable_0rtt_data" = false;
      "sidebar.revamp" = false;
      "sidebar.revamp.defaultLauncherVisible" = false;
      "sidebar.visibility" = "hide-sidebar";
      "signon.formlessCapture.enabled" = false;
      "signon.management.page.breach-alerts.enabled" = false;
      "signon.privateBrowsingCapture.enabled" = false;
      "toolkit.coverage.endpoint.base" = "";
      "toolkit.coverage.opt-out" = true;
      "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
      "toolkit.telemetry.archive.enabled" = false;
      "toolkit.telemetry.bhrPing.enabled" = false;
      "toolkit.telemetry.coverage.opt-out" = true;
      "toolkit.telemetry.enabled" = false;
      "toolkit.telemetry.firstShutdownPing.enabled" = false;
      "toolkit.telemetry.newProfilePing.enabled" = false;
      "toolkit.telemetry.reportingpolicy.firstRun" = false;
      "toolkit.telemetry.server" = "data:,";
      "toolkit.telemetry.shutdownPingSender.enabled" = false;
      "toolkit.telemetry.unified" = false;
      "toolkit.telemetry.updatePing.enabled" = false;
      "ui.prefersReducedMotion" = 1;
      "widget.gtk.file-manager-show-items-timeout-ms" = 5000;
    }
    // lib.optionalAttrs (!hasStylix) {
      "font.name.monospace.x-western" = fontName;
      "font.name.sans-serif.x-western" = fontName;
      "font.name.serif.x-western" = fontName;
    };
  };

  programs.google-chrome = {
    enable = true;
    extensions = lib.optional pkgs.stdenv.hostPlatform.isDarwin {
      id = "ddkjiahejlhfcafbddmgiahcphecmpfh";
    };
    commandLineArgs =
      lib.optionals (pkgs.stdenv.hostPlatform.isLinux && config.my.workstation.enableZed) [
        "--ignore-gpu-blocklist"
        "--enable-unsafe-webgpu"
        "--enable-features=Vulkan"
      ]
      ++ [
        "--no-first-run"
        "--no-default-browser-check"
        "--disable-search-engine-choice-screen"
        "--disable-features=OptimizationGuideModelDownloading,OptimizationHintsFetching,OptimizationTargetPrediction,OptimizationHints,Translate,PrivacySandboxSettings4,LensOverlay"
      ];
  };
}
