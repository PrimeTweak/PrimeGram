# PrimeGram

Adds privacy, media and interface options to Instagram. Every option is listed in
`FEATURES.md`.

Based on [Sparkle for Instagram](https://github.com/efibalogh/sparkle-ig) by efibalogh,
under the GPL-3.0 license (`LICENSE`).

## Build

Actions → **Debug PrimeGram** or **Release PrimeGram** → Run workflow with the link to a decrypted Instagram IPA.
**Include FLEX explorer**, **Build for SideStore** and **Bundle identifier** change the IPA.

- **Debug PrimeGram**: IPA with the developer tools, in the `debug` draft release, replaced at each build
- **Release PrimeGram** (default branch only): IPA and debs, in a draft release to publish

Release asks for the version and the changelog, its items separated by `;`.
