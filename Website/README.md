# LinCity Rebuilt website

Serve this directory as a static site. It uses local assets and requires no build step or JavaScript.

| App Store Connect field | Path on the release host |
| --- | --- |
| Marketing URL | `/` |
| Support URL | `/support/` |
| Privacy Policy URL | `/privacy/` |

The proposed host is `lincity-rebuilt.lunarware.com`. When the LinCity Rebuilt listing is ready, replace the developer profile link in the homepage with the direct listing and update the availability text. Set the canonical URL and absolute social preview image URL once the host is confirmed.

The [release checklist](../documentation/before-releasing.md) covers publishing and verifying both GitHub links on the [Licensing page](licensing/index.html).

The comic image is the unchanged [Wondermark #666 strip](https://wondermark.com/c/666/) by David Malki !. Keep the image credit and link to the original with the figure.

To preview locally, run this from the repository root and visit [localhost:4173](http://localhost:4173/).

```sh
python3 -m http.server 4173 --bind 127.0.0.1 --directory Website
```
