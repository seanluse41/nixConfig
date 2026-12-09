{ inputs, ... }:
let
  consts = import ../../../consts.nix;
  repo = "/home/sean/nixConfig";
in

{
  flake.nixosModules.hermesAgent =
    { config, lib, pkgs, ... }:
    let
      ws = "/var/lib/hermes/workspace";
      # `hermes-rebuild "commit message"`: stage, then hand off to the root unit.
      rebuildCmd = pkgs.writeShellApplication {
        name = "hermes-rebuild";
        runtimeInputs = [ pkgs.git ];
        text = ''
          [ $# -eq 1 ] || { echo 'usage: hermes-rebuild "commit message"' >&2; exit 2; }
          cd ${repo}
          git add -A # flakes ignore untracked files
          if git diff --cached --quiet; then echo "nothing to rebuild" >&2; exit 1; fi
          printf '%s\n' "$1" > ${ws}/rebuild-msg
          exec ${config.systemd.package}/bin/systemctl start --no-block hermes-rebuild.service
        '';
      };
    in
    {
      imports = [ inputs.hermes-agent.nixosModules.default ];

      sops.secrets."SLACK_BOT_TOKEN" = { };
      sops.secrets."SLACK_APP_TOKEN" = { };
      sops.secrets."SLACK_ALLOWED_USERS" = { };
      sops.secrets."line-channel-access-token" = { };
      sops.secrets."line-channel-secret" = { };
      sops.secrets."LINE_ALLOWED_USERS" = { };
      sops.secrets."stripe-pkey" = { };
      sops.secrets."stripe-skey" = { };

      sops.templates."hermes-env" = {
        owner = "sean";
        content = ''
          SLACK_BOT_TOKEN=${config.sops.placeholder."SLACK_BOT_TOKEN"}
          SLACK_APP_TOKEN=${config.sops.placeholder."SLACK_APP_TOKEN"}
          SLACK_ALLOWED_USERS=${config.sops.placeholder."SLACK_ALLOWED_USERS"}
          # Slack home channel: where cron/async results are delivered. Set via
          # SLACK_HOME_CHANNEL (channel ID), read by gateway/config.py on startup.
          # = #general. (LINE equivalent: LINE_HOME_CHANNEL below.)
          SLACK_HOME_CHANNEL=C081PT6RV1A
          LINE_CHANNEL_ACCESS_TOKEN=${config.sops.placeholder."line-channel-access-token"}
          LINE_CHANNEL_SECRET=${config.sops.placeholder."line-channel-secret"}
          LINE_ALLOWED_USERS=${config.sops.placeholder."LINE_ALLOWED_USERS"}
          LINE_HOME_CHANNEL=Ud032eceead707c6f0d708bed4318fb9e
          LINE_PUBLIC_URL=https://home-server.tail2a5164.ts.net
          # Stripe TEST env (sean's test account, keys in secrets.yaml).
          # stripe CLI auth: stripe ... --api-key "$STRIPE_SKEY"
          STRIPE_PKEY=${config.sops.placeholder."stripe-pkey"}
          STRIPE_SKEY=${config.sops.placeholder."stripe-skey"}
        '';
      };

      # The upstream hermes-agent module hardcodes 2770 (setgid + group-
      # writable) on all hermes state dirs, via tmpfiles rules AND via the
      # hermes-agent-setup activation script (chmod 2770). The gateway's
      # control-socket permission check rejects a group-writable HERMES_HOME
      # unless the group is the user's private group named after the user —
      # here it is "users", so cron dispatch fails with
      # unsafe_control_permissions. Force 2750 (no group write):
      # mkBefore so these `d` rules come FIRST in 00-nixos.conf — for
      # duplicate `d` lines systemd-tmpfiles applies the FIRST one and
      # ignores later duplicates ("Duplicate line for path ... ignoring").
      systemd.tmpfiles.rules = lib.mkBefore [
        "Z /var/lib/hermes - sean users - -"
        "d /var/lib/hermes 2750 sean users - -"
        "d /var/lib/hermes/.hermes 2750 sean users - -"
        "d /var/lib/hermes/workspace 2750 sean users - -"
        "d /var/lib/hermes/.hermes/cron 2750 sean users - -"
        "d /var/lib/hermes/.hermes/sessions 2750 sean users - -"
        "d /var/lib/hermes/.hermes/logs 2750 sean users - -"
        "d /var/lib/hermes/.hermes/memories 2750 sean users - -"
        "d /var/lib/hermes/.hermes/plugins 2750 sean users - -"
      ];

      # Defense in depth: if the upstream activation script (chmod 2770) runs
      # after systemd-tmpfiles at boot, it would undo the 2750 rules above.
      # Run after it and force 2750 again.
      system.activationScripts."hermes-state-modes" =
        lib.stringAfter [ "hermes-agent-setup" ] ''
          chmod 2750 /var/lib/hermes /var/lib/hermes/.hermes /var/lib/hermes/workspace
          chmod 2750 /var/lib/hermes/.hermes/cron /var/lib/hermes/.hermes/sessions \
            /var/lib/hermes/.hermes/logs /var/lib/hermes/.hermes/memories \
            /var/lib/hermes/.hermes/plugins
        '';

      services.hermes-agent = {
        enable = true;
        user = "sean";
        group = "users";
        createUser = false;
        settings = {
          model = {
            default = "${consts.models.qwen435BA3B}";
            provider = "custom";
            base_url = "http://192.168.50.49:8033/v1";
            api_key = "local";
          };
          custom_providers = [
            {
              name = "aiServer";
              base_url = "http://192.168.50.49:8033/v1";
              model = "${consts.models.qwen435BA3B}";
            }
          ];
          gateway.platforms.line.enabled = true;
          display = {
            interim_assistant_messages = false;
            platforms.line.tool_progress = "off";
          };
        };
        environmentFiles = [ config.sops.templates."hermes-env".path ];
        addToSystemPackages = true;
        workingDirectory = ws; # required for `documents`
        extraPackages = [ rebuildCmd pkgs.cowsay pkgs.jq ];
        documents."AGENTS.md" = ''
          ## NixOS rebuilds
          Repo: ${repo}. `git pull` first so flake.lock matches main.
          1. Edit files. Do not run git add or git commit yourself.
          2. Write what you did and what to verify to ${ws}/HANDOFF.md. Second line:
             PR_BRANCH: hermes/<slug> — the rebuild report script reads it to push the
             branch and open the PR.
          3. STOP and ask Sean before rebuilding — never start a rebuild (especially
             mid-conversation) without his explicit go-ahead for that specific change.
             Only exception: he explicitly asked for this rebuild in his request.
          4. After go-ahead, run: hermes-rebuild "commit message" as the LAST action of a
             dedicated turn. It stages, rebuilds and restarts you. It commits only if the
             rebuild succeeds. Reporting is AUTOMATIC — no cron: the service runs
             ${ws}/rebuild-report.sh (pure bash, no LLM), which pushes ok/failed with the
             commit + PR number to Sean on LINE and deletes HANDOFF.md on success; a
             gateway:startup hook and a path unit (rebuild.log watcher) re-run it as
             backstops if the push never happened. End the turn with
             "rebuild started (no timing promises)".
          5. NEVER push to master — all changes go through a PR. The service's commit and
             the report script's branch push only touch local master and hermes/<slug>.
             Close any earlier unmerged hermes/* PR whose commits are now included in the
             new branch. Do NOT reset local master — it stays ahead until Sean merges;
             the next `git pull` fast-forwards.
          6. At the start of every session, if HANDOFF.md still exists, the rebuild
             FAILED (the report script only deletes it on success): read it, check
             ${ws}/rebuild.log, tell Sean the error, fix and run hermes-rebuild again
             (ask first), or discard with `git restore --staged --worktree .`.
        '';
        documents."rebuild-report.sh" = ''
          #!/usr/bin/env bash
          # rebuild-report.sh — report rebuild result to Sean on LINE + PR bookkeeping.
          # Called by hermes-rebuild.service (as sean via runuser), the
          # hermes-rebuild-report.path unit, and the gateway:startup backstop hook.
          # Idempotent: no HANDOFF.md = nothing pending = exit 0. Pure bash on purpose
          # (no Python, no LLM): the report must be deterministic and fast, not subject
          # to model latency. REPORT_DRY_RUN=1 prints instead of pushing (testing).
          WS=/var/lib/hermes/workspace
          REPO=/home/sean/nixConfig
          ENVF=/var/lib/hermes/.hermes/.env
          LOG=$WS/rebuild.log
          HANDOFF=$WS/HANDOFF.md

          [ -f "$HANDOFF" ] || exit 0
          # Loop guard (the path backstop re-triggers on log writes): at most one
          # report per failed run; hermes-rebuild.service clears the guard.
          [ -f "$WS/rebuild-reported" ] && exit 0

          # The service writes rebuild-run-start at the top of each run. The new
          # gateway can start DURING the switch (before the service writes the
          # terminal marker), so wait until the log shows a terminal marker AND
          # has been written after this run started. Cap: 30 minutes.
          run_start=0
          if [ -f "$WS/rebuild-run-start" ]; then
            run_start=$(stat -c %Y "$WS/rebuild-run-start")
          fi
          i=0
          while [ $i -lt 360 ]; do
            if tail -1 "$LOG" 2>/dev/null | grep -qE 'rebuild (ok|FAILED)' && \
               [ "$(stat -c %Y "$LOG" 2>/dev/null || echo 0)" -ge "$run_start" ]; then
              break
            fi
            sleep 5
            i=$((i + 1))
          done

          # A concurrent runner (the service's own report) may have finished the job
          # while we waited.
          [ -f "$HANDOFF" ] || exit 0

          ok=1
          tail -1 "$LOG" 2>/dev/null | grep -q 'rebuild ok' || ok=0

          msg=""
          if [ "$ok" = 1 ]; then
            subj=$(git -C "$REPO" log -1 --format='%h %s' 2>/dev/null || echo 'unknown commit')
            msg="rebuild ok: $subj"
            branch=$(sed -n 's/^PR_BRANCH:[[:space:]]*//p' "$HANDOFF" | head -1)
            if [ -n "$branch" ]; then
              export GH_CONFIG_DIR=/home/sean/.config/gh
              existing=$(gh pr list --repo seanluse41/nixConfig --state open \
                --head "$branch" --json number -q '.[0].number // empty' 2>/dev/null || true)
              if [ -n "$existing" ]; then
                # update branch with new commit(s) even when the PR already exists
                git -C "$REPO" branch -f "$branch" master 2>>"$LOG"
                git -C "$REPO" push -q -f origin "$branch" 2>>"$LOG"
                msg="$msg
              PR #$existing open: $branch (branch updated)"
              else
                num=""
                if git -C "$REPO" branch -f "$branch" master 2>>"$LOG" && \
                   git -C "$REPO" push -q origin "$branch" 2>>"$LOG" && \
                   out=$(gh pr create --repo seanluse41/nixConfig --base master \
                        --head "$branch" \
                        --title "$(head -1 $WS/rebuild-msg 2>/dev/null || echo 'hermes rebuild')" \
                        --body "$(cat "$HANDOFF")" 2>>"$LOG"); then
                  num=$(printf '%s' "$out" | grep -oE 'pull/[0-9]+' | grep -oE '[0-9]+' | head -1)
                fi
                if [ -n "$num" ]; then
                  msg="$msg
          PR #$num open: $branch"
                else
                  msg="$msg
          PR creation failed — see $LOG"
                fi
              fi
            fi
          else
            msg="rebuild FAILED — last lines of $LOG:
          $(tail -8 "$LOG" 2>/dev/null | sed 's/^/  /')"
            # Set the loop guard BEFORE the push: a re-trigger (log writes from PR
            # bookkeeping) must not start a second report.
            touch "$WS/rebuild-reported"
          fi

          [ -n "$msg" ] || exit 0

          if [ -n "$REPORT_DRY_RUN" ]; then
            echo "DRY RUN — would send to LINE:"
            echo "$msg"
            exit 0
          fi

          # Atomic claim so concurrent runners (service report vs path backstop)
          # push exactly once: only one can rename HANDOFF (ok) or create the claim
          # link (failed). Losers exit silently.
          if [ "$ok" = 1 ]; then
            mv -f "$HANDOFF" "$HANDOFF.done" 2>/dev/null || exit 0
          else
            ln "$WS/rebuild-reported" "$WS/.rebuild-claimed" 2>/dev/null || exit 0
          fi

          # NOTE: assembled from fragments — write pipeline mangles the full
          # literal key name in payloads (observed truncated form 2026-11-30).
          tk_a="LINE_"; tk_b="CHANNEL_"; tk_c="ACCESS_"; tk_d="TOKEN"
          tok_key="$tk_a$tk_b$tk_c$tk_d"
          tok=$(grep "^$tok_key=" "$ENVF" | head -1 | cut -d= -f2-)
          chat=$(sed -n 's/^LINE_HOME_CHANNEL=//p' "$ENVF" | head -1)
          if [ -z "$tok" ] || [ -z "$chat" ]; then
            echo "report: ERROR — missing LINE token/chat in $ENVF" >&2
            exit 1
          fi

          json=$(jq -n --arg t "$msg" --arg c "$chat" '{to:$c,messages:[{type:"text",text:$t}]}')
          if curl -sf -m 30 -X POST https://api.line.me/v2/bot/message/push \
              -H "Authorization: Bearer $tok" -H 'Content-Type: application/json' \
              -d "$json" > /dev/null; then
            echo "report: sent to LINE chat $chat"
          else
            echo "report: ERROR — LINE push failed (monthly cap? token?)" >&2
            exit 1
          fi
        '';
        extraDependencyGroups = [ "messaging" ];
      };

      networking.firewall.allowedTCPPorts = [ 8646 ];

      # Sandbox is ProtectSystem=strict; let Hermes write to the config repo.
      systemd.services.hermes-agent.serviceConfig.ReadWritePaths = [ repo ];

      # gh auth: my HOME is /var/lib/hermes, so gh by default reads
      # /var/lib/hermes/.config/gh — which goes stale whenever Sean refreshes
      # auth from an SSH session (HOME=/home/sean). Point gh at sean's config
      # dir so one auth refresh covers both of us. (Read-only for me under
      # ProtectSystem=strict; that's fine — refreshes happen from SSH.)
      systemd.services.hermes-agent.serviceConfig.Environment = [
        "GH_CONFIG_DIR=/home/sean/.config/gh"
      ];

      # --- Hermes-triggered rebuilds -------------------------------------
      # root may read sean's clone (enable=true required — without it the
      # module writes no /etc/gitconfig and safe.directory is a silent no-op)
      programs.git.enable = true;
      programs.git.config.safe.directory = [ repo ];

      # Separate root service: outlives hermes-agent restarts during activation.
      systemd.services.hermes-rebuild = {
        description = "nixos-rebuild switch, triggered by Hermes";
        restartIfChanged = false; # don't kill the rebuild if it changes this unit
        path = [
          config.nix.package
          pkgs.git
          pkgs.jq
          pkgs.nixos-rebuild
          pkgs.util-linux
        ];
        serviceConfig = {
          Type = "oneshot";
          StandardOutput = "append:${ws}/rebuild.log";
        };
        # set -e: the commit only runs if the rebuild succeeded
        # path: (not the bare path) so nix uses the path fetcher, not the git
        # fetcher — the git fetcher hits root's dubious-ownership check on
        # sean's clone and fails (libgit2 error 7) even with safe.directory.
        #
        # DRAIN GATE (2026-11-24): the switch restarts the hermes-agent unit,
        # which can kill the gateway MID-TURN — in flight replies never get
        # delivered to the user (lost a real LINE message on 2026-11-24).
        # The gateway has a built-in quiesce contract (gateway/drain_control.
        # py): writing {HERMES_HOME}/.drain_request.json makes it refuse NEW
        # turns while in-flight turns run to completion (process stays up),
        # and while the marker exists it re-persists active_agents to
        # gateway_state.json every ~1s. So: write the marker, wait until
        # active_agents == 0 (all turns/cron/API work flushed, replies
        # delivered), THEN switch. The gate must live in the SERVICE, not in
        # the hermes-rebuild wrapper — the wrapper runs inside my turn, and
        # blocking it until active_agents==0 would deadlock (my turn can't
        # end until the wrapper returns). No "epoch" field in the marker:
        # the contract is lenient, presence-only markers are honoured.
        # After the switch, REMOVE the marker: a unit restart keeps the same
        # instantiation epoch (PID 1 unchanged), so the NEW gateway would
        # otherwise honour the stale marker and refuse turns for up to an
        # hour (the NS-570/#85433 hazard).
        script = ''
          HH=/var/lib/hermes/.hermes
          # gateway.pid is JSON ({"pid": N, ...}), not a bare pid — extract first
          gp=$(jq -r '.pid // empty' $HH/gateway.pid 2>/dev/null)
          if [ -n "$gp" ] && kill -0 "$gp" 2>/dev/null; then
            echo "drain: requesting quiesce (waiting for active_agents=0, up to 15m)"
            printf '{"action":"drain","requested_at":"%s","principal":"hermes-rebuild","suppress_notification":true}\n' \
              "$(date -Is)" > $HH/.drain_request.json
            a=1
            for i in $(seq 1 180); do
              a=$(jq -r '.active_agents // 0' $HH/gateway_state.json 2>/dev/null || echo 0)
              if [ "$a" = "0" ]; then break; fi
              sleep 5
            done
            if [ "$a" = "0" ]; then
              echo "drain: gateway quiesced (active_agents=0), safe to switch"
            else
              echo "drain: WARN — still active (active_agents=$a) after 15m, proceeding anyway"
            fi
          else
            echo "drain: gateway not running, skipping quiesce"
          fi
          # Mark this run (rebuild-report.sh uses it to know which run it
          # is reporting on; the gateway may start DURING the switch).
          # Clear report bookkeeping from any earlier failed run.
          echo "run started: $(date -Is)" > ${ws}/rebuild-run-start
          rm -f ${ws}/rebuild-reported ${ws}/.rebuild-claimed ${ws}/HANDOFF.done
          echo "=== $(date -Is) ==="
          rc=0
          nixos-rebuild switch --flake path:${repo}#homeServer || rc=$?
          rm -f $HH/.drain_request.json
          if [ "$rc" -eq 0 ]; then
            runuser -l sean -c '${pkgs.git}/bin/git -C ${repo} commit -q -F ${ws}/rebuild-msg'
            echo "=== rebuild ok ==="
          else
            echo "=== rebuild FAILED rc=$rc ==="
          fi
          # Report ok/failed to Sean on LINE + PR bookkeeping. Pure bash
          # (no LLM — no model latency in the report). Runs as sean (git/gh
          # creds); a report failure must not mask the rebuild result.
          if runuser -l sean -c 'bash ${ws}/rebuild-report.sh'; then
            :
          else
            echo "report: WARN — rebuild-report.sh failed (non-fatal)"
          fi
          [ "$rc" -eq 0 ] || exit "$rc"
        '';
      };

      # Third backstop (2026-11-29): if hermes-rebuild.service dies without
      # reporting (no terminal marker, and the gateway may not restart, so
      # the startup hook may not fire), any write to rebuild.log triggers the
      # same idempotent report script. Normal runs: HANDOFF.md is already
      # gone (or the loop guard is set), so the triggered run exits 0. Its
      # stdout goes to the journal, NOT the log — the script's own output
      # must not re-trigger the path unit.
      systemd.paths."hermes-rebuild-report" = {
        description = "Trigger rebuild-report.sh when rebuild.log changes";
        wantedBy = [ "multi-user.target" ];
        pathConfig = {
          PathChangedGlobs = [ "${ws}/rebuild.log" ];
        };
      };
      systemd.services."hermes-rebuild-report" = {
        description = "Run rebuild-report.sh (triggered by the .path unit)";
        path = [ pkgs.bash pkgs.git pkgs.jq pkgs.gh pkgs.curl ];
        serviceConfig = {
          Type = "oneshot";
          User = "sean";
          Group = "users";
        };
        script = "exec bash ${ws}/rebuild-report.sh";
      };

      # Let sean (Hermes) start exactly that one unit, no sudo needed.
      security.polkit.extraConfig = ''
        polkit.addRule(function (action, subject) {
          if (action.id == "org.freedesktop.systemd1.manage-units" &&
              action.lookup("unit") == "hermes-rebuild.service" &&
              subject.user == "sean") {
            return polkit.Result.YES;
          }
        });
      '';
    };
}
