<div align="center">

# AdVanish

**🎄 Merry Christmas! We're so back.**

AdVanish speeds up ads in iOS apps and closes supported ads when they finish.

[![Build](https://github.com/maxblox2999/AdVanish/actions/workflows/build.yml/badge.svg)](https://github.com/maxblox2999/AdVanish/actions)
[![Test release](https://img.shields.io/github/v/release/maxblox2999/AdVanish?include_prereleases&style=flat-square&color=8957e5)](https://github.com/maxblox2999/AdVanish/releases)
![iOS target](https://img.shields.io/badge/iOS-15--18_target-333333?style=flat-square&logo=apple)

[Download](https://github.com/maxblox2999/AdVanish/releases) · [Build from source](project/BUILD.md)

</div>

## Official beta notice

AdVanish v0.8.14 is the current beta. Use it only in apps you own or have explicit permission to test.

For legal and compliance reasons, we’re retiring older public releases to align downloads with this policy.

## Install

| Setup | Download |
| --- | --- |
| Rootless jailbreak | `AdVanish-<version>-rootless.deb` |
| Rootful jailbreak | `AdVanish-<version>-rootful.deb` |
| RootHide | `AdVanish-<version>-roothide.deb` |
| Jailed | `AdVanish-<version>-jailed.zip` and the [IPA injection guide](project/BUILD.md#ipa-injection) |

Targets iOS 15–18. iOS 26 is experimental. iPadOS testing covered 17.7.12.

## Use

Open **Settings → AdVanish** to choose which apps are enabled. Eligible apps are enabled by default. Switch off **Automatic ads** to use the manual button.

Video playback targets 80× and falls back when the player rejects that rate. Automatic closing depends on the ad provider. Some countdowns run at normal speed. The app and ad SDK still decide when to award rewards.

AdVanish works in authorized iOS and iPadOS. If an ad stays open or runs at normal speed, include the installed AdVanish version and what happened when you [open an issue](https://github.com/maxblox2999/AdVanish/issues).

[Ad support](project/docs/AD_TYPES.md) · [Tests](project/docs/VALIDATION.md) · [Changes](project/docs/CHANGES.md) · [License](LICENSE)

## Star History

[![Star History Chart](https://api.star-history.com/chart?repos=maxblox2999/AdVanish&type=timeline&legend=bottom-right)](https://www.star-history.com/?repos=maxblox2999%2FAdVanish&type=timeline&legend=bottom-right)
