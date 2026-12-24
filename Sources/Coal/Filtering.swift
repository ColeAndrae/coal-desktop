import Foundation

let blockedHosts = [
    "doubleclick.net", "googlesyndication.com", "googleadservices.com", "adservice.google.com", "amazon-adsystem.com",
    "adnxs.com", "criteo.com", "criteo.net", "taboola.com", "outbrain.com", "scorecardresearch.com", "moatads.com",
    "rubiconproject.com", "pubmatic.com", "openx.net", "casalemedia.com", "quantserve.com", "adsrvr.org",
    "advertising.com", "3lift.com", "sharethrough.com", "teads.tv", "smartadserver.com", "bidswitch.net", "adform.net",
    "serving-sys.com", "zedo.com", "yieldmo.com", "media.net", "hotjar.com",
    "adsystem.com", "ads-twitter.com", "ads.linkedin.com", "ads.yahoo.com", "ads.reddit.com",
    "adroll.com", "adtechus.com", "adsafeprotected.com", "adzerk.net", "bidsxchange.com",
    "bttrack.com", "contextweb.com", "demdex.net", "exelator.com", "eyeota.net", "gumgum.com",
    "indexww.com", "lijit.com", "mathtag.com", "mediavine.com", "mgid.com", "nrich.ai",
    "omnitagjs.com", "onetag-sys.com", "openx.com", "pagead2.googlesyndication.com", "pangle.io",
    "popads.net", "prebid.org", "revcontent.com", "rlcdn.com", "smaato.net", "spotxchange.com",
    "stickyadstv.com", "tremorhub.com", "triplelift.com", "undertone.com", "yieldlab.net",
]

func blockRules() -> String {
    var rules = [[String:Any]]()
    func block(_ pattern:String, external:Bool = false) {
        var trigger:[String:Any] = ["url-filter":pattern]
        if external { trigger["load-type"] = ["third-party"] }
        rules.append(["trigger":trigger,"action":["type":"block"]])
    }
    for host in blockedHosts {
        block(#"^https?://([^:/]+\.)?"# + host.replacingOccurrences(of:".",with:"\\.") + "[:/]", external:true)
    }
    // Leave player, media segments, captions and account endpoints alone.
    for path in ["pagead/","api/stats/ads","ptracking/ad/","get_midroll_info","youtubei/v1/player/ad_break"] {
        block(#"^https?://([^:/]+\.)?youtube(-nocookie)?\.com/"# + path)
    }
    for path in ["pagead/","adsense/","ads/measurement/"] {
        block(#"^https?://([^:/]+\.)?google\.com/"# + path)
    }
    func hide(_ css:String, domains:[String] = []) {
        var trigger:[String:Any] = ["url-filter":".*"]
        if !domains.isEmpty { trigger["if-domain"] = domains }
        rules.append(["trigger":trigger,"action":["type":"css-display-none","selector":css]])
    }
    hide("ins.adsbygoogle, [id^='div-gpt-ad-'], [data-ad-client^='ca-pub-'], iframe[id^='google_ads_iframe_']")
    hide("ytd-ad-slot-renderer, ytd-promoted-sparkles-web-renderer, ytd-display-ad-renderer, ytd-in-feed-ad-layout-renderer, ytd-banner-promo-renderer, ytd-player-legacy-desktop-watch-ads-renderer, ytd-companion-slot-renderer, ytm-promoted-sparkles-web-renderer, #masthead-ad, .ytp-ad-overlay-container",
         domains:["*youtube.com","*youtube-nocookie.com"])
    // Restrict feed and search selectors to their own sites. A generic
    // "sponsored" text match would also take out real results and posts.
    hide("[data-ad-slot][data-ad-unit], [data-ad-client][data-ad-slot], iframe[title='Advertisement' i], [id^='google_ads_iframe_'], [id^='taboola-'][data-placement], .OUTBRAIN[data-widget-id]")
    hide("shreddit-ad-post, .promotedlink, [data-before-content='advertisement']", domains:["*reddit.com"])
    hide("article[data-is-sponsored='true'], li[data-is-sponsored='true'], [componentkey*='urn:li:sponsoredContentV2'], iframe[componentkey$='_ad']",domains:["*linkedin.com"])
    hide("#tads, #tadsb, #bottomads, #rhsads, [data-text-ad]", domains:["www.google.com","www.google.ca"])
    hide("#b_results > .b_ad, #b_context .b_ad",domains:["*bing.com"])
    hide("[data-layout$='_ads'], .results--ads",domains:["*duckduckgo.com"])
    hide("ytd-search-pyv-renderer, ytd-promoted-video-renderer, ytm-ad-slot-renderer, ytd-action-companion-ad-renderer, ytd-rich-item-renderer:has(ytd-ad-slot-renderer), ytd-reel-video-renderer:has(ytd-ad-slot-renderer)",domains:["*youtube.com","*youtube-nocookie.com"])
    // Restrict common publisher-side ad loaders to script requests.
    for pattern in [#"^https?://[^/]+/([^?]*/)?prebid([.-][a-z0-9.-]+)?\.js([?].*)?$"#,
                    #"^https?://[^/]+/([^?]*/)?adsbygoogle\.js([?].*)?$"#,
                    #"^https?://([^:/]+\.)?googletagservices\.com/tag/js/gpt\.js"#] {
        rules.append(["trigger":["url-filter":pattern,"resource-type":["script"]],"action":["type":"block"]])
    }
    let bytes = try! JSONSerialization.data(withJSONObject:rules,options:.sortedKeys)
    return String(decoding:bytes,as:UTF8.self)
}
