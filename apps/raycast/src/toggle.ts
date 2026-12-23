import { LaunchProps, open, showHUD, showToast, Toast } from "@raycast/api";
import { runAppleScript } from "@raycast/utils";

/** By bundle ID, since macOS has an app called Console too. Opens Console if it isn't running. */
const script = `on run argv
tell application id "systems.visual.console" to toggle (item 1 of argv)
end run`;

const latest = "https://github.com/traf/console/releases/latest";

type Problem = { message: string; fix?: { title: string; url: string } };

export default async function Toggle({ arguments: { title } }: LaunchProps<{ arguments: Arguments.Toggle }>) {
  // Most switches answer at once, so only a slow one says it's working.
  let progress: Promise<Toast> | undefined;
  const slow = setTimeout(() => {
    progress = showToast({ style: Toast.Style.Animated, title: `Toggling ${title}…` });
  }, 400);
  try {
    const answer = await runAppleScript(script, [title], { timeout: 15_000 }).finally(() => clearTimeout(slow));
    await (await progress)?.hide();
    await showHUD(answer);
  } catch (error) {
    await progress;
    const { message, fix } = explain(String(error));
    await showToast({
      style: Toast.Style.Failure,
      title: message,
      primaryAction: fix && { title: fix.title, onAction: () => open(fix.url) },
    });
  }
}

/** A problem in plain words, with what fixes it. */
function explain(error: string): Problem {
  switch (error.match(/\((-\d+)\)/)?.[1]) {
    case "-1743":
      return {
        message: "Let Raycast control Console",
        fix: {
          title: "Open System Settings",
          url: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation",
        },
      };
    case "-1728":
    case "-10814":
      return { message: "Install Console first", fix: { title: "Get Console", url: latest } };
    // It's there, but too old to know the word.
    case "-1708":
    case "-2740":
    case "-2741":
      return {
        message: "Update Console first",
        fix: { title: "Get Latest Version", url: latest },
      };
    // Console's own words.
    case "-10000":
      return { message: error.match(/got an error: (.*?)\.? \(-10000\)/)?.[1] ?? "That didn’t work. Try again" };
    default:
      return { message: "Console didn’t answer. Try again" };
  }
}
