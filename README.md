# tmux-up

Versioned tmux layouts. One YAML file describes sessions, windows and the
commands they start; `bin/tmux-up` turns that file into live tmux sessions, so
a cron-debugging setup is reproducible on any box.

## Quick start

```sh
git clone https://github.com/aylzrdavid18/tmux-up
cd tmux-up
./bin/tmux-up --list
./bin/tmux-up cron
```

Dry run first if you want to see the commands:

```sh
./bin/tmux-up --dry-run cron
```

## Flags

| flag | argument | meaning |
| --- | --- | --- |
| `-c`, `--config` | file | layouts file, default `layouts.yaml` beside `bin/` |
| `-l`, `--list` | - | print layout names and roots, then exit |
| `-n`, `--dry-run` | - | print tmux commands instead of running them |
| `-f`, `--force` | - | rebuild the session even if it already exists |
| `-h`, `--help` | - | usage text |

Exit codes: `0` ok, `1` bad usage or missing file, `2` layout file failed to
parse, `3` session already running.

## Layout file

```yaml
defaults:
  shell: /bin/bash
  history_limit: 10000

layouts:
  cron:
    root: ~/ops
    windows:
      - name: jobs
        cmd: crontab -l
      - name: logs
        cmd: tail -f /var/log/cron
        split: h
```

`split: h` puts the pane side by side, `split: v` stacks it. `~` in `root`
expands to `$HOME`. Only this subset is understood: two-space indentation,
scalars, and `- name:` items. Anchors, multi-line strings and inline maps are
not supported, and a ` #` inside a command starts a comment.

## Sample run

```sh
$ ./bin/tmux-up --dry-run cron
tmux new-session -d -s cron -n jobs -c /home/me/ops
tmux send-keys -t cron:jobs 'crontab -l' C-m
tmux new-window -t cron: -n logs -c /home/me/ops
tmux send-keys -t cron:logs 'tail -f /var/log/cron' C-m
tmux split-window -h -t cron:logs -c /home/me/ops
tmux new-window -t cron: -n shell -c /home/me/ops
tmux select-window -t cron:jobs
```

## Tests

```sh
./tests/test_layouts.sh
```

Plain bash, no framework, non-zero exit when a check fails.
