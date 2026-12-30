# Homelab Dashboard

Monitor and control 47 self-hosted services from your phone. Homelab Dashboard runs natively on iPhone with SwiftUI and on Android with Jetpack Compose.

[Installation](#installation) · [Supported services](#supported-services) · [Support](#support)

## We are back

After the project was archived in June 2026, development resumed with **1.7.0**. We redesigned both apps from the ground up, updated service integrations to match current APIs, and added controls for Home Assistant, Unraid, Jellyfin, and Paperless-ngx.

Both apps follow a [shared design system](docs/design-system.md). Large figures stand out in flat panels separated by fine lines. A small dot marks normal operation. When something needs attention, an icon and a label explain the problem without relying on color alone.

## Screenshots

Real screens from the 1.7.0 Android app, shown in device frames (frames are presentation only — the captures inside are untouched). The frames are the author's own mockups: the iPhone frame comes from his ZoeWallet project, the Android frame (Pixel-style) from his personal site ciprianiandrea.com — see media-docs/frames/.

| <img src="media-docs/screenshot-1.7.0/framed-iphone-zoe-onboarding.png" width="200" alt="Welcome screen in an iPhone frame"> | <img src="media-docs/screenshot-1.7.0/framed-android-zoe-home-dark.png" width="200" alt="Home screen, dark theme, in an Android frame"> | <img src="media-docs/screenshot-1.7.0/framed-iphone-zoe-home-light.png" width="200" alt="Home screen, light theme, in an iPhone frame"> | <img src="media-docs/screenshot-1.7.0/framed-android-zoe-settings-dark.png" width="200" alt="Settings with theme and app icon options, in an Android frame"> |

Connecting a service: <img src="media-docs/screenshot-1.7.0/framed-android-zoe-connect-beszel.png" width="200" alt="Connect a Beszel instance, in an Android frame">

Raw captures without frames: [onboarding](media-docs/screenshot-1.7.0/onboarding.png) · [home dark](media-docs/screenshot-1.7.0/home-dark.png) · [home light](media-docs/screenshot-1.7.0/home-light.png) · [settings](media-docs/screenshot-1.7.0/settings-dark.png) · [connect a service](media-docs/screenshot-1.7.0/connect-beszel.png)

## Installation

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

The table lists all **47 services**. The controls column shows examples of actions you can take with the appropriate permissions.

| Service | What you can see | Controls |
| --- | --- | --- |
| AdGuard Home | DNS queries, filtering statistics, and blocked services | Toggle protection, edit rules, and manage DNS rewrites |
| Audiobookshelf | Libraries, item counts, recently added titles, and in-progress listening | Read-only |
| Bazarr | Missing subtitle counts, health warnings, and scheduled tasks | Search and download subtitles, run tasks, and manage the blacklist |
| ChangeDetection | Watched pages, last check and last change times, and check errors | Recheck now, pause and resume watches |
| Beszel | System metrics, disk health, and container logs | Read-only |
| Calagopus | Game server status and resource usage | Start, stop, or restart servers |
| Crafty Controller | Minecraft server statistics and logs | Control server power and send console commands |
| Dockhand | Containers, stacks, and schedules | Control containers and stacks or edit Compose files |
| DockMon | Docker hosts, containers, and logs | Restart or update containers |
| FlareSolverr | Service health and browser sessions | Create or close sessions |
| Gitea | Repositories, files, commits, issues, and notifications | Read-only |
| Gluetun | VPN connection status | Restart the VPN |
| Gotify | Server health and version, applications, clients, and recent push messages | Read-only |
| Healthchecks | Check status, ping history, and state changes | Create, edit, pause, or resume checks |
| Home Assistant | Entity states | Switch entities on or off, activate scenes, and run automations or scripts |
| Immich | Photo and video counts, albums, and storage usage | Read-only |
| Jellyfin | Active playback sessions and library information | Pause, resume, or stop playback and start a library scan |
| Jellyseerr | Media requests and their status | Request titles and approve or decline requests |
| Jellystat | Viewing activity and watch statistics | Read-only |
| Komodo | Stack status and deployment details | Run stack actions |
| Lidarr | Music library, download queue, and history | Add artists and search for missing albums |
| Linkding | Bookmarks, archived bookmarks, and tags | Read-only |
| Linux Update | Available package updates by host | Check for updates, upgrade packages, and reboot hosts |
| Maltrail | Threat counts and detection events | Read-only |
| Mealie | Recipe statistics, recent recipes, and today's meal plan | Read-only |
| Miniflux | Feeds, categories, read/unread totals, and the latest unread entries | Read-only |
| Navidrome | Library statistics (artists and albums), recently added albums, and what is playing now | Read-only |
| Nginx Proxy Manager | Proxy hosts, streams, certificates, and audit logs | Edit hosts, manage access lists, and renew certificates |
| Pangolin | Organizations, sites, resources, and targets | Create or edit resources and targets |
| Paperless-ngx | Documents and their metadata | Assign metadata and reprocess documents |
| PatchMon | Host inventory, installed packages, and reports | Remove hosts from PatchMon |
| Pi-hole | DNS query history, top clients, and blocked domains | Toggle blocking and edit domain lists |
| Plex | Libraries, active streams, recent additions, and watch history | Read-only |
| Portainer | Container statistics, logs, and stack files | Start, stop, or restart containers and edit stacks |
| Prowlarr | Indexer health and search results | Test indexers and sync connected apps |
| Proxmox VE | Nodes, virtual machines, LXC containers, storage, and tasks | Control guest power, manage snapshots, and trigger backups |
| Pterodactyl | Game server status and resource usage | Start, stop, or restart servers |
| qBittorrent | Torrent progress and transfer speeds | Pause, resume, recheck, or delete torrents |
| Radarr | Movie library, download queue, and history | Add movies and search for missing titles |
| Sonarr | Series, download queue, and history | Add shows and search for missing episodes |
| Technitium DNS | DNS traffic and blocking status | Toggle blocking, update blocklists, and block domains |
| TrueNAS | Storage pools, disks, alerts, and running services | Read-only |
| Ubiquiti Network (UniFi) | Network devices and connected clients | Authorize guest access |
| Unraid | Array status, parity checks, containers, and virtual machines | Start or stop containers, VMs, and the array, and control parity checks |
| Uptime Kuma | Monitor status and uptime metrics | Read-only |
| Vikunja | Projects and open tasks with due dates and priorities | Add tasks and mark them done |
| Wakapi | Daily coding activity and time summaries | Read-only |

## Support

Contact [@andreacipcip on Telegram](https://t.me/andreacipcip) for help or feedback.

## Privacy and license

Read the [privacy policy](docs/privacy.html). Homelab Dashboard is licensed under [Apache-2.0](LICENSE).
