import {
  ButtonItem,
  Field,
  PanelSection,
  PanelSectionRow,
  TextField,
  ToggleField,
  staticClasses,
} from "@decky/ui";
import {
  addEventListener,
  callable,
  definePlugin,
  removeEventListener,
  toaster,
} from "@decky/api";
import { useEffect, useState } from "react";
import { FaAnchor } from "react-icons/fa";

interface Release {
  version: string;
  tag: string;
  name: string;
  url: string;
  pluginUrl: string | null;
  published: string;
  notes: string;
}

interface Target {
  path: string;
  label: string;
  installed: string | null;
  addonState: "enabled" | "disabled" | "missing";
  enabled: boolean;
  customSource: string | null;
}

interface Extra {
  name: string;
  title: string;
  description: string;
  repo: string;
  latest: Release | null;
  error: string | null;
  installed: string | null;
}

interface Status {
  repo: string;
  autoUpdate: boolean;
  latest: Release | null;
  error: string | null;
  targets: Target[];
  pluginVersion: string;
  pluginUpdate: boolean;
  justUpdated: string | null;
  template: "installed" | "outdated" | "missing" | "no-steam";
  addons: { name: string; title: string; version: string | null; enabled: boolean }[];
  extras: Extra[];
}

interface InstallResult {
  ok: boolean;
  error: string | null;
  results: { path: string; ok: boolean; error: string | null }[];
  version?: string;
}

const getStatus = callable<[refresh: boolean], Status>("get_status");
const install = callable<[], InstallResult>("install");
const installExtra = callable<[name: string], InstallResult>("install_extra");
const setAnyAddonEnabled = callable<[name: string, enabled: boolean], { ok: boolean }>(
  "set_any_addon_enabled"
);
const installTemplate = callable<[], { ok: boolean; error: string | null }>("install_template");

const TEMPLATE_TEXT: Record<Status["template"], string> = {
  installed: "Installed",
  outdated: "Update available",
  missing: "Not installed",
  "no-steam": "Steam folder not found",
};
const setAutoUpdate = callable<[enabled: boolean], boolean>("set_auto_update");
const setTargetEnabled = callable<[path: string, enabled: boolean], boolean>(
  "set_target_enabled"
);
const addCustomPath = callable<[path: string], { ok: boolean; error: string | null }>(
  "add_custom_path"
);
const removeCustomPath = callable<[path: string], boolean>("remove_custom_path");

// Decky's own InstallType.UPDATE (decky-loader frontend/src/plugin.ts)
const DECKY_INSTALL_TYPE_UPDATE = 2;

// Ask Decky to reinstall DeckHand from the release zip, exactly like
// Developer → "Install Plugin From URL". Decky shows its own confirmation
// prompt before anything is installed.
async function updatePlugin(url: string): Promise<void> {
  const backend = (window as any).DeckyBackend;
  if (!backend || typeof backend.call !== "function") {
    throw new Error("Decky backend not available");
  }
  // version "dev" makes Decky read the plugin name from the zip, as the
  // URL installer does.
  await backend.call("utilities/install_plugin", url, "DeckHand", "dev", "", DECKY_INSTALL_TYPE_UPDATE);
}

function versionKey(v: string): number[] {
  return (v.match(/\d+/g) ?? []).map(Number);
}

function isNewer(latest: string, installed: string | null): boolean {
  if (!installed || installed === "unknown") return true;
  const a = versionKey(latest);
  const b = versionKey(installed);
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    const x = a[i] ?? 0;
    const y = b[i] ?? 0;
    if (x !== y) return x > y;
  }
  return false;
}

function Content() {
  const [status, setStatus] = useState<Status | null>(null);
  const [busy, setBusy] = useState(false);
  const [customPath, setCustomPath] = useState("");
  const [message, setMessage] = useState<string | null>(null);

  const refresh = async (fromNetwork: boolean) => {
    setBusy(true);
    try {
      setStatus(await getStatus(fromNetwork));
    } finally {
      setBusy(false);
    }
  };

  useEffect(() => {
    refresh(false);
  }, []);

  if (!status) {
    return (
      <PanelSection>
        <PanelSectionRow>
          <Field label="Loading…" />
        </PanelSectionRow>
      </PanelSection>
    );
  }

  const enabled = status.targets.filter((t) => t.enabled);
  const latest = status.latest;
  const needsUpdate =
    !!latest && enabled.some((t) => isNewer(latest.version, t.installed));
  const anyInstalled = enabled.some((t) => t.installed);

  let actionLabel = "Install DeckHand";
  if (latest && anyInstalled) {
    actionLabel = needsUpdate ? `Update to v${latest.version}` : "Reinstall";
  } else if (latest) {
    actionLabel = `Install v${latest.version}`;
  }

  const onInstall = async () => {
    setBusy(true);
    setMessage(null);
    try {
      const r = await install();
      if (r.ok) {
        toaster.toast({
          title: "DeckHand",
          body: `Installed v${r.version}. Type /reload in WoW if it's running.`,
        });
      } else {
        setMessage(r.error ?? "Install failed");
      }
      setStatus(await getStatus(false));
    } finally {
      setBusy(false);
    }
  };

  const onInstallExtra = async (e: Extra) => {
    setBusy(true);
    setMessage(null);
    try {
      const r = await installExtra(e.name);
      if (r.ok) {
        toaster.toast({
          title: e.title,
          body: `Installed v${r.version}. Type /reload in WoW if it's running.`,
        });
      } else {
        setMessage(r.error ?? `Could not install ${e.title}`);
      }
      setStatus(await getStatus(false));
    } finally {
      setBusy(false);
    }
  };

  const extraLabel = (e: Extra) => {
    if (!e.latest) return `Install ${e.title}`;
    if (!e.installed) return `Install ${e.title} v${e.latest.version}`;
    return isNewer(e.latest.version, e.installed)
      ? `Update ${e.title} to v${e.latest.version}`
      : `Reinstall ${e.title}`;
  };

  const onAddPath = async () => {
    const r = await addCustomPath(customPath);
    if (r.ok) {
      setCustomPath("");
      setMessage(null);
      await refresh(false);
    } else {
      setMessage(r.error);
    }
  };

  const onUpdatePlugin = async () => {
    if (!latest?.pluginUrl) return;
    setMessage(null);
    try {
      await updatePlugin(latest.pluginUrl);
    } catch (e) {
      setMessage(`Could not start plugin update: ${e}`);
    }
  };

  return (
    <>
      {status.pluginUpdate && latest && (
        <PanelSection title="Plugin update">
          <PanelSectionRow>
            <ButtonItem
              layout="below"
              description="Decky will ask you to confirm"
              onClick={onUpdatePlugin}
            >
              {`Update DeckHand plugin to v${latest.version}`}
            </ButtonItem>
          </PanelSectionRow>
        </PanelSection>
      )}
      <PanelSection title="Add-on">
        <PanelSectionRow>
          <Field
            label="Latest release"
            description={status.error ?? undefined}
          >
            {latest ? `v${latest.version}` : "—"}
          </Field>
        </PanelSectionRow>
        <PanelSectionRow>
          <ButtonItem
            layout="below"
            disabled={busy || !latest || enabled.length === 0}
            onClick={onInstall}
          >
            {busy ? "Working…" : actionLabel}
          </ButtonItem>
        </PanelSectionRow>
        <PanelSectionRow>
          <ButtonItem layout="below" disabled={busy} onClick={() => refresh(true)}>
            Check for updates
          </ButtonItem>
        </PanelSectionRow>
        <PanelSectionRow>
          <ToggleField
            label="Update automatically"
            description="At startup: updates the add-on, and offers plugin updates"
            checked={status.autoUpdate}
            onChange={async (v: boolean) => {
              await setAutoUpdate(v);
              await refresh(false);
            }}
          />
        </PanelSectionRow>
        {message && (
          <PanelSectionRow>
            <Field label="Problem" description={message} />
          </PanelSectionRow>
        )}
      </PanelSection>

      {status.extras.length > 0 && (
        <PanelSection title="More add-ons">
          {status.extras.map((e) => (
            <PanelSectionRow key={`extra-${e.name}`}>
              <ButtonItem
                layout="below"
                label={e.title}
                description={
                  e.error ??
                  `${e.description} · ${e.installed ? `v${e.installed} installed` : "not installed"}`
                }
                disabled={busy || !e.latest || enabled.length === 0}
                onClick={() => onInstallExtra(e)}
              >
                {busy ? "Working…" : extraLabel(e)}
              </ButtonItem>
            </PanelSectionRow>
          ))}
          <PanelSectionRow>
            <Field description="Installed add-ons update with DeckHand when Update automatically is on" />
          </PanelSectionRow>
        </PanelSection>
      )}

      <PanelSection title="Back grips">
        <PanelSectionRow>
          <Field
            label="Steam Input template"
            description="Grips send F6–F9 for DeckHand's grip buttons"
          >
            {TEMPLATE_TEXT[status.template]}
          </Field>
        </PanelSectionRow>
        <PanelSectionRow>
          <ButtonItem
            layout="below"
            disabled={busy || status.template === "no-steam"}
            description={
              status.template === "installed"
                ? "In WoW's controller settings: Edit Layout → Templates → DeckHand"
                : undefined
            }
            onClick={async () => {
              setBusy(true);
              try {
                const r = await installTemplate();
                if (r.ok) {
                  toaster.toast({
                    title: "DeckHand",
                    body: "Template installed. Pick it under Templates in WoW's controller layout.",
                  });
                } else {
                  setMessage(r.error ?? "Could not install the template");
                }
              } finally {
                setBusy(false);
              }
              await refresh(false);
            }}
          >
            {status.template === "installed"
              ? "Reinstall template"
              : status.template === "outdated"
                ? "Update template"
                : "Install template"}
          </ButtonItem>
        </PanelSectionRow>
      </PanelSection>

      {status.addons.length > 0 && (
        <PanelSection title="WoW add-ons">
          {status.addons.map((a) => (
            <PanelSectionRow key={`addon-${a.name}`}>
              <ToggleField
                label={a.title}
                description={a.version ? `v${a.version}` : undefined}
                checked={a.enabled}
                disabled={busy}
                onChange={async (v: boolean) => {
                  setBusy(true);
                  try {
                    const r = await setAnyAddonEnabled(a.name, v);
                    if (!r.ok) setMessage(`Could not change ${a.title}`);
                  } finally {
                    setBusy(false);
                  }
                  await refresh(false);
                }}
              />
            </PanelSectionRow>
          ))}
          <PanelSectionRow>
            <Field description="Changes apply after /reload or restarting WoW" />
          </PanelSectionRow>
        </PanelSection>
      )}

      <PanelSection title="WoW folders">
        {status.targets.length === 0 && (
          <PanelSectionRow>
            <Field
              label="No WoW install found"
              description="Add your World of Warcraft folder below."
            />
          </PanelSectionRow>
        )}
        {status.targets.map((t) => (
          <PanelSectionRow key={t.path}>
            <ToggleField
              label={t.label}
              description={`${
                t.installed
                  ? `v${t.installed} ${t.addonState === "disabled" ? "installed, turned off" : "installed"}`
                  : "Not installed"
              } · ${t.path}`}
              checked={t.enabled}
              onChange={async (v: boolean) => {
                await setTargetEnabled(t.path, v);
                await refresh(false);
              }}
            />
          </PanelSectionRow>
        ))}
        <PanelSectionRow>
          <TextField
            label="Add a folder"
            description="World of Warcraft, _retail_, _forever_ or AddOns folder"
            value={customPath}
            onChange={(e) => setCustomPath(e.target.value)}
          />
        </PanelSectionRow>
        <PanelSectionRow>
          <ButtonItem
            layout="below"
            disabled={!customPath.trim()}
            onClick={onAddPath}
          >
            Add folder
          </ButtonItem>
        </PanelSectionRow>
        {Array.from(
          new Set(
            status.targets
              .map((t) => t.customSource)
              .filter((s): s is string => !!s)
          )
        ).map((source) => (
          <PanelSectionRow key={`rm-${source}`}>
            <ButtonItem
              layout="below"
              onClick={async () => {
                await removeCustomPath(source);
                await refresh(false);
              }}
            >
              Forget {source}
            </ButtonItem>
          </PanelSectionRow>
        ))}
      </PanelSection>

      <PanelSection>
        <PanelSectionRow>
          <Field label="Plugin" description={`v${status.pluginVersion} · ${status.repo}`} />
        </PanelSectionRow>
      </PanelSection>
    </>
  );
}

// Offer the plugin update at most once per Steam session.
let pluginUpdateOffered = false;

async function offerPluginUpdateOnStartup() {
  try {
    const status = await getStatus(true);
    if (pluginUpdateOffered || !status.autoUpdate || !status.pluginUpdate) return;
    if (!status.latest?.pluginUrl) return;
    pluginUpdateOffered = true;
    await updatePlugin(status.latest.pluginUrl);
  } catch (e) {
    console.warn("DeckHand: plugin update check failed", e);
  }
}

export default definePlugin(() => {
  // Give Wi-Fi a moment after boot before checking.
  const startupTimer = setTimeout(offerPluginUpdateOnStartup, 20000);

  const listener = addEventListener<[version: string]>(
    "deckhand_updated",
    (version) => {
      toaster.toast({ title: "DeckHand", body: `Add-on updated to v${version}` });
    }
  );

  const extraListener = addEventListener<[title: string, version: string]>(
    "extra_updated",
    (title, version) => {
      toaster.toast({ title: "DeckHand", body: `${title} updated to v${version}` });
    }
  );

  return {
    name: "DeckHand",
    titleView: <div className={staticClasses.Title}>DeckHand</div>,
    content: <Content />,
    icon: <FaAnchor />,
    onDismount() {
      clearTimeout(startupTimer);
      removeEventListener("deckhand_updated", listener);
      removeEventListener("extra_updated", extraListener);
    },
  };
});
