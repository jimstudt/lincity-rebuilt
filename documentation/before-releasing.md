# Before releasing LinCity Rebuilt

- [ ] Remove **Add 1,000,000 Credits (Testing)** from the Mac City menu and the iPad ellipsis menu. Remove the testing credit action and its tests as well.
- [ ] Remove **Unlock Next Tech Level (Testing)** from both menus, along with its testing action and tests.
- [ ] Review **Housing Occupancy** on Mac and iPad. Check that crowding colors and the service markers are readable and that the legend makes clear what each marker means.
- [ ] Review **Transit Capacity** on Mac and iPad with ore and waste backups at track, road, and rail junctions. Check that the resource picker, thresholds, and colors make bottlenecks easy to find at typical zoom levels.
- [ ] Use **LinCity Rebuilt** as the app name on both platforms and `lincity-rebuilt` as the name of the new public GitHub repository.
- [ ] Replace the developer profile link on the [website home page](../Website/index.html) with the direct LinCity Rebuilt App Store listing. Update the button and availability text, then verify the link opens the right listing before releasing the website.
- [ ] Start the public repository with a fresh commit of the reviewed release source and documentation. Leave the development history and original reference materials, including the ignored `documentation/original-lincity-help.md`, out of the source snapshot. Review the files going into the initial commit, including bundled assets and their license notices.
- [x] Publish the unchanged [LinCity 1.12.0 source archive](https://github.com/jimstudt/lincity-rebuilt/releases/download/original-lincity-1.12.0/lincity-1.12.0.tar.gz) on the public GitHub release. Keep it available as new versions of the rebuild ship.
- [x] Publish [Classic.tar](https://github.com/jimstudt/lincity-rebuilt/releases/download/original-lincity-1.12.0/Classic.tar) on the same release and point the app and website to it.
- [x] Verify that both release assets can be downloaded without a GitHub account, match the published files, and include the upstream copyright and license notices.
- [ ] Verify in the Mac and iPad apps that a player can install and use Classic tiles from the **Tile Set** menu.
