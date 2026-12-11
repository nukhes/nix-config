_:

let
  ublockLiteId = "ddkjiahejlhfcafbddmgiahcphecmpfh";
  webStoreUpdateUrl = "https://clients2.google.com/service/update2/crx";
in
{
  programs.chromium = {
    enable = true;
    homepageLocation = "about:blank";

    extraOpts = {
      NewTabPageLocation = "about:blank";
      HomepageIsNewTabPage = true;
      RestoreOnStartup = 5;
      ShowHomeButton = false;
      BookmarkBarEnabled = false;
      NTPCardsVisible = false;
      NTPMiddleSlotAnnouncementVisible = false;
      PromotionsEnabled = false;
      DefaultBrowserSettingEnabled = false;

      PrivacySandboxPromptEnabled = false;
      PrivacySandboxAdTopicsEnabled = false;
      PrivacySandboxSiteEnabledAdsEnabled = false;
      PrivacySandboxAdMeasurementEnabled = false;
      ShoppingListEnabled = false;
      MetricsReportingEnabled = false;
      UrlKeyedAnonymizedDataCollectionEnabled = false;
      FeedbackSurveysEnabled = false;
      ChromeVariations = 2;

      GenAiDefaultSettings = 2;
      GeminiSettings = 1;
      AIModeSettings = 1;
      HelpMeWriteSettings = 2;
      HistorySearchSettings = 2;
      TabCompareSettings = 2;
      DevToolsGenAiSettings = 2;
      GenAILocalFoundationalModelSettings = 1;
      LensOverlaySettings = 1;

      BrowserSignin = 0;
      SyncDisabled = true;
      PasswordManagerEnabled = false;
      PasswordSharingEnabled = false;
      PasswordLeakDetectionEnabled = false;
      AutofillAddressEnabled = false;
      AutofillCreditCardEnabled = false;
      PaymentMethodQueryEnabled = false;
      TranslateEnabled = false;
      SpellCheckServiceEnabled = false;
      SearchSuggestEnabled = false;
      NetworkPredictionOptions = 2;
      HttpsUpgradesEnabled = true;
      BlockThirdPartyCookies = true;
      BackgroundModeEnabled = false;
      HardwareAccelerationModeEnabled = true;
      MediaRecommendationsEnabled = false;
      SideSearchEnabled = false;

      ExtensionSettings = {
        ${ublockLiteId} = {
          installation_mode = "force_installed";
          update_url = webStoreUpdateUrl;
          toolbar_pin = "force_pinned";
        };
      };

      "3rdparty" = {
        extensions = {
          ${ublockLiteId} = {
            defaultFiltering = "complete";
          };
        };
      };
    };
  };
}
