"""Select only the Stash iCloud and push entitlements from a decoded macOS profile."""
import plistlib
import sys

profile = plistlib.loads(sys.stdin.buffer.read())["Entitlements"]
app = "com.apple.application-identifier"
team = "com.apple.developer.team-identifier"
push = "com.apple.developer.aps-environment"
containers = "com.apple.developer.icloud-container-identifiers"
services = "com.apple.developer.icloud-services"
environment = "com.apple.developer.icloud-container-environment"
container = "iCloud.com.smartech.stash"

if (profile.get(app, "").partition(".")[2] != "com.smartech.stash"
        or not profile.get(team)
        or profile.get(push) not in ("development", "production")
        or container not in profile.get(containers, [])
        or not {"*", "CloudKit"}.intersection(profile.get(services, []))):
    sys.exit("Expected a macOS com.smartech.stash profile with CloudKit, iCloud.com.smartech.stash and push notifications.")

plistlib.dump({
    app: profile[app], team: profile[team], push: profile[push],
    containers: [container], services: ["CloudKit"], environment: profile[push].capitalize(),
}, sys.stdout.buffer)
