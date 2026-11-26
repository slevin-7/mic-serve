# mic-serve

Use Claude Code's voice mode (`/voice`) in a session that runs on a remote Linux box, with the microphone of
the Mac in front of you.

Without it, `/voice` on a server says:

```
Voice mode needs a microphone, and SoX couldn't open one.
Remote servers usually have no microphone.
```

I run my Claude Code sessions on a small Linux container and reach them through [Rex](https://www.superlogical.com/rex)
from my Mac. Dictating into those sessions was the one thing missing.

## Read this first: what it opens up

While `mic-serve` runs on your Mac, **any process on the remote host that can SSH into your Mac can turn
your microphone on**. That includes coding agents running in auto mode on that host. Limits that are built in:

- `mic-serve` only listens on `127.0.0.1` of the Mac; nothing is reachable from the network directly.
  The remote side comes in over your existing SSH access to the Mac.
- It only runs while you keep it running. Start it when you want to dictate, stop it with Ctrl+C.
- Every recording shows a macOS notification ("microphone ON"), and macOS shows its orange microphone dot.
- One recording at a time, and each one stops after 120 seconds (`MIC_SERVE_MAX_SEK`).

If that trade-off is not fine for you, don't use it.

## How it works

```
Claude Code (Linux)  --runs-->  arecord (this stand-in)  --ssh-->  nc 127.0.0.1:47811 on the Mac
                                                                         |
                                            mic-serve (in a Rex tab)  <--+  --> rec (SoX) --> microphone
```

On Linux, Claude Code records with `arecord` when it finds one, as
`arecord -f S16_LE -r 16000 -c 1 -t raw -q -`. The stand-in in this repo answers that call by opening an SSH
connection to the Mac and running `nc` against `mic-serve`, which starts SoX's `rec` and streams raw 16 kHz
mono audio back. When Claude Code stops listening it kills `arecord`, the connection closes, and `rec` stops.
The probe Claude Code runs first (`arecord ... /dev/null`) never connects.

This relies on how Claude Code picks its recorder, which is not documented. Checked with Claude Code 2.1.332.

## Install

On the Mac:

```sh
brew install sox
cp mic-serve ~/.local/bin/        # or anywhere on your PATH
```

The remote host must be able to `ssh` into the Mac without a password (key login, Remote Login switched on).

On the Linux host (no real `arecord` installed, or put this one first on `PATH`):

```sh
cp arecord ~/.local/bin/
mkdir -p ~/.config/mic-serve
echo my-mac > ~/.config/mic-serve/host    # ssh destination or Host alias of the Mac
```

`MIC_SERVE_HOST` overrides that file. Check that Claude Code's `PATH` contains `~/.local/bin`.

## Use

1. On the Mac, open a tab in Rex and run `mic-serve`. The first time, macOS asks whether Rex may use the
   microphone. Allow it. (Run it from a terminal that has microphone access. A process started over SSH
   does not get it, which is why the recording happens on the Mac side.)
2. In Claude Code on the remote host, use `/voice` as usual.
3. Stop `mic-serve` with Ctrl+C when you are done dictating.

Settings (environment): `MIC_SERVE_PORT` (default 47811, set it on both sides), `MIC_SERVE_MAX_SEK`
(default 120), `MIC_SERVE_NOTIFY=0` turns the notification off.

## Test

`./test.sh` on a Mac runs without a microphone or a remote host. Fake `rec` and `ssh` stand in for them. It
checks that audio arrives, that hanging up stops `rec`, that the time limit works, and that the probe never
connects.

## Limits

- Remote host: Linux only. On a remote Mac, Claude Code uses another recording path that this does not cover.
- Client: macOS (notifications through `osascript`). The audio part would work anywhere SoX runs.
- The longer-term fix belongs in Rex itself: there is a feature request for letting programs on a remote Rex
  server record from the client microphone.

## License

MIT
