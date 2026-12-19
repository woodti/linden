# Linden on WoodUI

Build the Chinese and English landing pages and guides with `node website/build.mjs` from the root of the repository. The output is in `website/dist`. Mount it at `/linden/` for preview. No third-party fonts or analytics are required.

The dedicated Worker serves the Linden paths on woodui.com. It looks up the latest GitHub Release and uses release.json as a fallback. Update the fallback version, size, digest and URL after verifying each public DMG.

For a deployment with appropriate Cloudflare permissions, run `npm ci` and `npx cf deploy --dry-run` inside website/deploy. Review the routes before running `npx cf deploy`. Other products and the WoodUI homepage are deployed separately.
