# Homelab Dashboard

Monitor and control 47 self-hosted services from your phone. Homelab Dashboard runs natively on iPhone with SwiftUI and on Android with Jetpack Compose.

**Website:** https://johnnwi.github.io/homelab-project/

**Service documentation:** https://johnnwi.github.io/homelab-project/services/

[Installation](#installation) · [Screenshots](#screenshots) · [Supported services](#supported-services) · [Support](#support)

## We are back

After the project was archived in June 2026, development resumed with **1.7.0**. We redesigned both apps from the ground up, updated service integrations to match current APIs, and added controls for Home Assistant, Unraid, Jellyfin, and Paperless-ngx.

Both apps follow a [shared design system](docs/design-system.md). Large figures stand out in flat panels separated by fine lines. A small dot marks normal operation. When something needs attention, an icon and a label explain the problem without relying on color alone.

## Screenshots

Real screens from the apps, shown in device frames (frames are presentation only — the captures inside are untouched): the Android frame holds the Android app (1.7.0), the iPhone frame the iOS app (1.7.3 beta, captured in CI). The frames are the author's own mockups: the iPhone frame comes from his ZoeWallet project, the Android frame (Pixel-style) from his personal site ciprianiandrea.com — see media-docs/frames/.

| <img src="media-docs/screenshot-1.7.0/framed-android-zoe-home-dark.png" width="200" alt="Home screen, dark theme, in an Android frame"> | <img src="media-docs/screenshot-1.7.0/framed-iphone-zoe-home-light.png" width="200" alt="Home screen, light theme, in an iPhone frame"> |

Raw captures without frames: [home dark (Android)](media-docs/screenshot-1.7.0/home-dark.png) · [home light (iOS)](media-docs/screenshot-1.7.0/home-light-ios.png)

## Installation

> [!IMPORTANT]
> **The app has a new identifier.** From version 1.7.5 the app is published as
> `io.github.johnnwi.homelab` (previously `com.homelab.app` on Android and
> `homelab.foreverhomelab` on iOS), so it is no longer confused with the
> original upstream project. If you used the old app, install the new one and
> uninstall the old: settings and saved instances do not carry over.

### iPhone only · iOS 26+

1. Open **AltStore Classic / SideStore** and go to **Sources**.
2. Add the source URL below.
3. Find **Homelab Dashboard** in the source and tap **Install**.

```text
https://raw.githubusercontent.com/JohnnWi/homelab-project/main/apps.json
```

**Beta channel** — every push to the `beta` branch is published
automatically as a pre-release. To try new features early, add the beta
source instead (same app, higher build numbers; switching back to the
stable channel may require a reinstall):

```text
https://raw.githubusercontent.com/JohnnWi/homelab-project/main/apps-beta.json
```

### Android 8.0+

> [!IMPORTANT]
> **Upgrading from an earlier version?** Version 1.7.0 uses a new signing key. Save your instance URLs and credentials before uninstalling the old app. This one-time reinstall clears local data, so you’ll need to enter your instance details again.

Download **Homelab.apk** from [GitHub Releases](https://github.com/JohnnWi/homelab-project/releases) and open it on your device to install.

**F-Droid (personal repo)** — this project runs its own self-hosted
F-Droid repository, updated automatically at every release. Add it in
your F-Droid client to receive updates without checking the release
page:

- Stable: https://johnnwi.github.io/homelab-project/fdroid/repo?fingerprint=4F6B0FBB02DB151263410AF9A0A6ED95FFC0EF2CFC59CDDA2A97C7C1CBD6853D
- Beta: https://johnnwi.github.io/homelab-project/fdroid-beta/repo?fingerprint=4F6B0FBB02DB151263410AF9A0A6ED95FFC0EF2CFC59CDDA2A97C7C1CBD6853D

Both repos carry the same signed APK published on
[GitHub Releases](https://github.com/JohnnWi/homelab-project/releases).


## Supported services

The table lists all **47 services**. The controls column shows examples of actions you can take with the appropriate permissions. Per-service technical documentation (APIs, endpoints and edge cases) is in the [service documentation](https://johnnwi.github.io/homelab-project/services/).

| Service | What you can see | Controls |
| --- | --- | --- |
| <img src="media-docs/icons/adguard-home.png" width="22" height="22" alt="AdGuard Home" /> AdGuard Home | DNS queries, filtering statistics, and blocked services | Toggle protection, edit rules, and manage DNS rewrites |
| <img src="media-docs/icons/audiobookshelf.png" width="22" height="22" alt="Audiobookshelf" /> Audiobookshelf | Libraries, item counts, recently added titles, and in-progress listening | Read-only |
| <img src="media-docs/icons/bazarr.png" width="22" height="22" alt="Bazarr" /> Bazarr | Missing subtitle counts, health warnings, and scheduled tasks | Search and download subtitles, run tasks, and manage the blacklist |
| <img src="media-docs/icons/changedetection.png" width="22" height="22" alt="ChangeDetection" /> ChangeDetection | Watched pages, last check and last change times, and check errors | Recheck now, pause and resume watches |
| <img src="media-docs/icons/beszel.png" width="22" height="22" alt="Beszel" /> Beszel | System metrics, disk health, and container logs | Read-only |
| <img src="media-docs/icons/calagopus.png" width="22" height="22" alt="Calagopus" /> Calagopus | Game server status and resource usage | Start, stop, or restart servers |
| <img src="media-docs/icons/crafty-controller.png" width="22" height="22" alt="Crafty Controller" /> Crafty Controller | Minecraft server statistics and logs | Control server power and send console commands |
| <img src="media-docs/icons/dockhand.png" width="22" height="22" alt="Dockhand" /> Dockhand | Containers, stacks, and schedules | Control containers and stacks or edit Compose files |
| <img src="media-docs/icons/dockmon.png" width="22" height="22" alt="DockMon" /> DockMon | Docker hosts, containers, and logs | Restart or update containers |
| <img src="media-docs/icons/flaresolverr.png" width="22" height="22" alt="FlareSolverr" /> FlareSolverr | Service health and browser sessions | Create or close sessions |
| <img src="media-docs/icons/gitea.png" width="22" height="22" alt="Gitea" /> Gitea | Repositories, files, commits, issues, and notifications | Read-only |
| <img src="media-docs/icons/gluetun.png" width="22" height="22" alt="Gluetun" /> Gluetun | VPN connection status | Restart the VPN |
| <img src="media-docs/icons/gotify.png" width="22" height="22" alt="Gotify" /> Gotify | Server health and version, applications, clients, and recent push messages | Read-only |
| <img src="media-docs/icons/healthchecks.png" width="22" height="22" alt="Healthchecks" /> Healthchecks | Check status, ping history, and state changes | Create, edit, pause, or resume checks |
| <img src="media-docs/icons/home-assistant.png" width="22" height="22" alt="Home Assistant" /> Home Assistant | Entity states | Switch entities on or off, activate scenes, and run automations or scripts |
| <img src="media-docs/icons/immich.png" width="22" height="22" alt="Immich" /> Immich | Photo and video counts, albums, and storage usage | Read-only |
| <img src="media-docs/icons/jellyfin.png" width="22" height="22" alt="Jellyfin" /> Jellyfin | Active playback sessions and library information | Pause, resume, or stop playback and start a library scan |
| <img src="media-docs/icons/jellyseerr.png" width="22" height="22" alt="Jellyseerr" /> Jellyseerr | Media requests and their status | Request titles and approve or decline requests |
| <img src="media-docs/icons/jellystat.png" width="22" height="22" alt="Jellystat" /> Jellystat | Viewing activity and watch statistics | Read-only |
| <img src="media-docs/icons/komodo.png" width="22" height="22" alt="Komodo" /> Komodo | Stack status and deployment details | Run stack actions |
| <img src="media-docs/icons/lidarr.png" width="22" height="22" alt="Lidarr" /> Lidarr | Music library, download queue, and history | Add artists and search for missing albums |
| <img src="media-docs/icons/linkding.png" width="22" height="22" alt="Linkding" /> Linkding | Bookmarks, archived bookmarks, and tags | Read-only |
| <img src="media-docs/icons/linux-update-dashboard.png" width="22" height="22" alt="Linux Update" /> Linux Update | Available package updates by host | Check for updates, upgrade packages, and reboot hosts |
| <img src="media-docs/icons/maltrail.png" width="22" height="22" alt="Maltrail" /> Maltrail | Threat counts and detection events | Read-only |
| <img src="media-docs/icons/mealie.png" width="22" height="22" alt="Mealie" /> Mealie | Recipe statistics, recent recipes, and today's meal plan | Read-only |
| <img src="media-docs/icons/miniflux.png" width="22" height="22" alt="Miniflux" /> Miniflux | Feeds, categories, read/unread totals, and the latest unread entries | Read-only |
| <img src="media-docs/icons/navidrome.png" width="22" height="22" alt="Navidrome" /> Navidrome | Library statistics (artists and albums), recently added albums, and what is playing now | Read-only |
| <img src="media-docs/icons/nginx-proxy-manager.png" width="22" height="22" alt="Nginx Proxy Manager" /> Nginx Proxy Manager | Proxy hosts, streams, certificates, and audit logs | Edit hosts, manage access lists, and renew certificates |
| <img src="media-docs/icons/pangolin.png" width="22" height="22" alt="Pangolin" /> Pangolin | Organizations, sites, resources, and targets | Create or edit resources and targets |
| <img src="media-docs/icons/paperless-ngx.png" width="22" height="22" alt="Paperless-ngx" /> Paperless-ngx | Documents and their metadata | Assign metadata and reprocess documents |
| <img src="media-docs/icons/patchmon.png" width="22" height="22" alt="PatchMon" /> PatchMon | Host inventory, installed packages, and reports | Remove hosts from PatchMon |
| <img src="media-docs/icons/pi-hole.png" width="22" height="22" alt="Pi-hole" /> Pi-hole | DNS query history, top clients, and blocked domains | Toggle blocking and edit domain lists |
| <img src="media-docs/icons/plex.png" width="22" height="22" alt="Plex" /> Plex | Libraries, active streams, recent additions, and watch history | Read-only |
| <img src="media-docs/icons/portainer.png" width="22" height="22" alt="Portainer" /> Portainer | Container statistics, logs, and stack files | Start, stop, or restart containers and edit stacks |
| <img src="media-docs/icons/prowlarr.png" width="22" height="22" alt="Prowlarr" /> Prowlarr | Indexer health and search results | Test indexers and sync connected apps |
| <img src="media-docs/icons/proxmox.png" width="22" height="22" alt="Proxmox VE" /> Proxmox VE | Nodes, virtual machines, LXC containers, storage, and tasks | Control guest power, manage snapshots, and trigger backups |
| <img src="media-docs/icons/pterodactyl.png" width="22" height="22" alt="Pterodactyl" /> Pterodactyl | Game server status and resource usage | Start, stop, or restart servers |
| <img src="media-docs/icons/qbittorrent.png" width="22" height="22" alt="qBittorrent" /> qBittorrent | Torrent progress and transfer speeds | Pause, resume, recheck, or delete torrents |
| <img src="media-docs/icons/radarr.png" width="22" height="22" alt="Radarr" /> Radarr | Movie library, download queue, and history | Add movies and search for missing titles |
| <img src="media-docs/icons/sonarr.png" width="22" height="22" alt="Sonarr" /> Sonarr | Series, download queue, and history | Add shows and search for missing episodes |
| <img src="media-docs/icons/technitium.png" width="22" height="22" alt="Technitium DNS" /> Technitium DNS | DNS traffic and blocking status | Toggle blocking, update blocklists, and block domains |
| <img src="media-docs/icons/truenas-scale.png" width="22" height="22" alt="TrueNAS" /> TrueNAS | Storage pools, disks, alerts, and running services | Read-only |
| <img src="media-docs/icons/ubiquiti-unifi.png" width="22" height="22" alt="Ubiquiti Network (UniFi)" /> Ubiquiti Network (UniFi) | Network devices and connected clients | Authorize guest access |
| <img src="media-docs/icons/unraid.png" width="22" height="22" alt="Unraid" /> Unraid | Array status, parity checks, containers, and virtual machines | Start or stop containers, VMs, and the array, and control parity checks |
| <img src="media-docs/icons/uptime-kuma.png" width="22" height="22" alt="Uptime Kuma" /> Uptime Kuma | Monitor status and uptime metrics | Read-only |
| <img src="media-docs/icons/vikunja.png" width="22" height="22" alt="Vikunja" /> Vikunja | Projects and open tasks with due dates and priorities | Add tasks and mark them done |
| <img src="media-docs/icons/wakapi.png" width="22" height="22" alt="Wakapi" /> Wakapi | Daily coding activity and time summaries | Read-only |

## Support

Contact [@andreacipcip on Telegram](https://t.me/andreacipcip) for help or feedback.

## Privacy and license

Read the [privacy policy](docs/privacy.html). Homelab Dashboard is licensed under [Apache-2.0](LICENSE).
