
<div align="center">

# AdVanish

**🎄 Merry Christmas! We’re back.** Thanks for sticking with AdVanish and sending in bug reports.

Hate having ads shoved in your face? Got a jailbroken device? **AdVanish has you covered!**

Built for modern iOS versions, with support for different jailbreak types, plus a jailed build for devices without a jailbreak.

**Less waiting. Rights to have fun.**

[![Build](https://github.com/maxblox2999/AdVanish/actions/workflows/build.yml/badge.svg)](https://github.com/maxblox2999/AdVanish/actions)
[![Test release](https://img.shields.io/github/v/release/maxblox2999/AdVanish?include_prereleases&style=flat-square&color=8957e5)](https://github.com/maxblox2999/AdVanish/releases)
![iOS target](https://img.shields.io/badge/iOS-15--18_target-333333?style=flat-square&logo=apple)

[Download](https://github.com/maxblox2999/AdVanish/releases) · [Build your own](project/BUILD.md)

</div>

## Use

**Jailbreak:** Install the matching rootless, rootful, or RootHide package. Apps are enabled by default. Open AdVanish in Settings to disable individual apps.

**Jailed:** Inject the framework into an authorized decrypted IPA, then re-sign it. See [Instructions](project/BUILD.md#ipa-injection).

**Automatic ads** enables acceleration and completion. Turn it off for button-only acceleration. Targets **80x**, falling back to a lower rate when a player rejects it.

Rewards and server validation stay with the app.

## Support

- **Compatibility:** Rootless, rootful, RootHide, and jailed injection.
- **iOS Versions:** iOS 15-18. *(iOS 26 is experimental)*
- **Ad Types:** Supports reward-based ads, including server-sided ones. Designed to be universal, but it may not detect every ad type.
  
> [!IMPORTANT]
> Some ads may not accelerate or close. Automatic completion supports a limited set of providers. Separate ad timers can remain at normal speed. Report failures through Issues; include the app, ad behavior, and installed version.
>
> [!NOTE]
> AdVanish accelerates ads and closes them where supported. It works inside authorized iOS/iPadOS apps, not Safari. YouTube, Spotify, and Roblox are unsupported.

See [Ad Types](project/docs/AD_TYPES.md) and [Tests](project/docs/VALIDATION.md).

Source code, tests, and build tools are located in [`project/`](project/).

---

> [!CAUTION]
> Use AdVanish only in apps you have permission to test.

[maxblox2999](https://github.com/maxblox2999)  [Changes](project/docs/CHANGES.md)  [License](LICENSE)


## **AdVanish is no longer actively maintained but has not been discontinued. The project may be resumed or archived in the future, but I will most likely return to it. There is currently no estimated return date, as I am busy.**


## Star History

[![Star History Chart](https://api.star-history.com/chart?repos=advanish/advanish&type=timeline&legend=bottom-right)](https://www.star-history.com/?repos=advanish%2Fadvanish&type=timeline&legend=bottom-right)
