#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$script_dir/lib.sh"
repo_root="$(cd "$script_dir/../.." && pwd)"
TMPDIR_BUILD="$(mktemp -d "${TMPDIR:-/tmp}/asf-manifests-test.XXXXXX")"

# Static YAML checks for all automation manifests.
ruby -ryaml -rjson -e '
def load_yaml(path)
  abort "FAIL: missing #{path}" unless File.file?(path)
  YAML.load_stream(File.read(path)).compact.first
end

def load_docs(path)
  abort "FAIL: missing #{path}" unless File.file?(path)
  YAML.load_stream(File.read(path)).compact
end

def check(condition, message)
  abort "FAIL: #{message}" unless condition
end

root = ARGV[0]
template = load_yaml(File.join(root, "infrastructure/kagent/spec-writer-agenttemplate.yaml"))
check(template["kind"] == "AgentTemplate", "template kind")
check(template.dig("metadata", "name") == "spec-writer", "template name")
check(template.dig("metadata", "namespace") == "kagent", "template namespace")
check(template.dig("spec", "modelConfig", "name") == "openrouter-via-gateway", "template modelConfig")
skill = template.dig("spec", "skills", 0) || {}
check(skill["name"] == "brainstorming", "template brainstorming skill name")
check(skill.dig("source", "git", "url") == "https://github.com/obra/superpowers.git", "skill git url")
check(skill.dig("source", "git", "commit") == "522986dabe61efd8bee711a6ffe30df679cf6195", "skill pinned commit")
check(skill.dig("source", "path") == "skills/brainstorming", "skill path")
prompt = template.dig("spec", "systemPrompt").to_s.downcase
check(prompt.include?("brainstorming"), "template prompt mentions brainstorming")
check(prompt.include?("never ask"), "template prompt forbids asking")
check(prompt.include?("open questions"), "template prompt requires Open questions")
check(!prompt.include?("ask a focused question"), "template prompt must not stay interactive")

agent = load_yaml(File.join(root, "infrastructure/kagent/spec-writer.yaml"))
check(agent["kind"] == "Agent", "agent kind")
check(agent.dig("metadata", "name") == "spec-writer", "agent name")
check(agent.dig("spec", "harnessRef", "name") == "kagent-default", "agent harnessRef")
check(agent.dig("spec", "template", "ref", "name") == "spec-writer", "agent references template")
check(agent.dig("spec", "template", "inline").nil?, "agent has no inline template")
check(agent.dig("spec", "workspace", "repositories", 0, "ref") == "aa2895abf31e2fed05e084787f513867f084d227", "agent workspace pin")

base = File.join(root, "infrastructure/automation")
kustomization = load_yaml(File.join(base, "kustomization.yaml"))
check(kustomization["kind"] == "Kustomization", "kustomization kind")
resources = kustomization["resources"] || []
%w[namespace.yaml rbac.yaml cronjob-scan.yaml pipeline-ai-spec.yaml].each do |r|
  check(resources.include?(r), "kustomization resources include #{r}")
end
check(!resources.include?("spec-writer-agenttemplate.yaml"), "AgentTemplate lives in infrastructure/kagent, not automation kustomization")
gen = (kustomization["configMapGenerator"] || []).find { |g| g["name"] == "ai-spec-scripts" }
check(!gen.nil?, "kustomization configMapGenerator ai-spec-scripts")
expected_scripts = %w[gh-app-token.sh scan-issues.sh prepare-agent.sh draft-spec.sh publish-spec.sh cleanup-agent.sh]
listed = (gen["files"] || []).map { |f| File.basename(f) }.sort
check(listed == expected_scripts.sort, "configMapGenerator script list: #{listed.inspect}")
gen["files"].each { |f| check(File.file?(File.join(base, f)), "script exists: #{f}") }
check(kustomization.dig("generatorOptions", "disableNameSuffixHash") == true, "disableNameSuffixHash")

docs = %w[namespace.yaml rbac.yaml cronjob-scan.yaml pipeline-ai-spec.yaml]
  .flat_map { |f| load_docs(File.join(base, f)) }
namespace = docs.find { |d| d["kind"] == "Namespace" && d.dig("metadata", "name") == "factory-automation" }
check(!namespace.nil?, "Namespace factory-automation")

cron = docs.find { |d| d["kind"] == "CronJob" && d.dig("metadata", "name") == "ai-spec-scan" }
check(!cron.nil?, "CronJob ai-spec-scan")
check(cron.dig("metadata", "namespace") == "factory-automation", "CronJob namespace")
check(cron.dig("spec", "schedule") == "* * * * *", "CronJob schedule")
check(cron.dig("spec", "concurrencyPolicy") == "Forbid", "CronJob concurrencyPolicy")
check(cron.dig("spec", "jobTemplate", "spec", "backoffLimit") == 0, "CronJob backoffLimit")
check(cron.dig("spec", "jobTemplate", "spec", "activeDeadlineSeconds") == 120, "CronJob activeDeadlineSeconds")
pod = cron.dig("spec", "jobTemplate", "spec", "template", "spec")
check(pod["restartPolicy"] == "Never", "CronJob restartPolicy")
check(pod["serviceAccountName"] == "ai-spec-scanner", "CronJob serviceAccountName")
container = pod["containers"][0]
check(container["image"] == "alpine:3.22", "CronJob image")
cmd = ((container["command"] || []) + (container["args"] || [])).join(" ")
check(cmd.include?("/scripts/scan-issues.sh"), "CronJob runs scan script")
check(cmd.include?("apk add --no-cache bash curl jq openssl ca-certificates"), "CronJob installs tools")
env_by_name = (container["env"] || []).to_h { |e| [e["name"], e] }
%w[GITHUB_APP_ID GITHUB_APP_INSTALLATION_ID GITHUB_APP_PRIVATE_KEY].each do |name|
  ref = env_by_name.dig(name, "valueFrom", "secretKeyRef")
  check(!ref.nil? && ref["name"] == "github-app", "CronJob secret ref #{name}")
end
check(env_by_name.dig("GITHUB_APP_ID", "valueFrom", "secretKeyRef", "key") == "app-id", "CronJob app-id key")
check(env_by_name.dig("GITHUB_APP_INSTALLATION_ID", "valueFrom", "secretKeyRef", "key") == "installation-id", "CronJob installation-id key")
check(env_by_name.dig("GITHUB_APP_PRIVATE_KEY", "valueFrom", "secretKeyRef", "key") == "private-key.pem", "CronJob private-key key")
check(env_by_name["REPO_FULL_NAME"]["value"] == "biellukasz/factory-payment-demo", "CronJob repo env")
check(env_by_name["LABEL"]["value"] == "ai-spec", "CronJob label env")
check(env_by_name["BASE_BRANCH"]["value"] == "main", "CronJob base branch env")
check(env_by_name["MAX_RESTARTS"]["value"].to_s == "3", "CronJob max restarts env")
check(env_by_name["SA_TOKEN_PATH"]["value"] == "/var/run/secrets/kubernetes.io/serviceaccount/token", "CronJob SA token path env")
check(env_by_name["SA_CA_PATH"]["value"] == "/var/run/secrets/kubernetes.io/serviceaccount/ca.crt", "CronJob SA CA path env")
check((pod["volumes"] || []).any? { |v| v.dig("configMap", "name") == "ai-spec-scripts" }, "CronJob scripts configMap volume")
check((container["volumeMounts"] || []).any? { |m| m["name"] == "scripts" && m["mountPath"] == "/scripts" }, "CronJob scripts mount")

sas = docs.select { |d| d["kind"] == "ServiceAccount" }.map { |d| d.dig("metadata", "name") }
check(sas.sort == %w[ai-spec-runner ai-spec-scanner], "ServiceAccounts #{sas.inspect}")
scanner_role = docs.find { |d| d["kind"] == "Role" && d.dig("metadata", "namespace") == "factory-automation" }
check(!scanner_role.nil?, "scanner Role")
rule = scanner_role["rules"].find { |r| (r["resources"] || []).include?("pipelineruns") }
check(!rule.nil? && rule["apiGroups"] == ["tekton.dev"], "scanner Role pipelineruns")
%w[get list create delete].each { |v| check((rule["verbs"] || []).include?(v), "scanner Role verb #{v}") }
scanner_binding = docs.find { |d| d["kind"] == "RoleBinding" && d.dig("metadata", "namespace") == "factory-automation" }
check(!scanner_binding.nil?, "scanner RoleBinding")
check(scanner_binding["subjects"].any? { |s| s["kind"] == "ServiceAccount" && s["name"] == "ai-spec-scanner" && s["namespace"] == "factory-automation" }, "scanner RoleBinding subject")
agent_role = docs.find { |d| d["kind"] == "Role" && d.dig("metadata", "namespace") == "kagent" }
check(!agent_role.nil?, "kagent Role")
arule = agent_role["rules"].find { |r| (r["resources"] || []).include?("agents") }
check(!arule.nil? && arule["apiGroups"] == ["api.kagent.dev"], "kagent Role agents")
%w[get list create delete].each { |v| check((arule["verbs"] || []).include?(v), "kagent Role verb #{v}") }
agent_binding = docs.find { |d| d["kind"] == "RoleBinding" && d.dig("metadata", "namespace") == "kagent" }
check(agent_binding["subjects"].any? { |s| s["kind"] == "ServiceAccount" && s["name"] == "ai-spec-runner" && s["namespace"] == "factory-automation" }, "kagent RoleBinding subject")
check(agent_binding.dig("roleRef", "name") == agent_role.dig("metadata", "name"), "kagent RoleBinding roleRef")

pipeline = docs.find { |d| d["kind"] == "Pipeline" && d.dig("metadata", "name") == "ai-spec" }
check(!pipeline.nil?, "Pipeline ai-spec")
check(pipeline.dig("metadata", "namespace") == "factory-automation", "Pipeline namespace")
check((pipeline.dig("spec", "params") || []).map { |p| p["name"] } == %w[repo-full-name base-branch base-sha issue-number issue-title issue-body], "Pipeline params")
check((pipeline.dig("spec", "workspaces") || []).map { |w| w["name"] } == ["work"], "Pipeline workspaces")
tasks = pipeline.dig("spec", "tasks") || []
check(tasks.map { |t| t["name"] } == %w[prepare-agent draft publish], "Pipeline task order")
check(tasks[1]["runAfter"] == ["prepare-agent"], "draft runAfter prepare-agent")
check(tasks[2]["runAfter"] == ["draft"], "publish runAfter draft")
finally = pipeline.dig("spec", "finally") || []
check(finally.map { |t| t["name"] } == ["cleanup-agent"], "Pipeline finally cleanup-agent")

all_tasks = tasks + finally
all_tasks.each do |task|
  ts = task["taskSpec"]
  check(!ts.nil?, "#{task["name"]} inline taskSpec")
  vols = ts["volumes"] || []
  check(vols.any? { |v| v.dig("configMap", "name") == "ai-spec-scripts" }, "#{task["name"]} scripts volume")
  check(!vols.any? { |v| v.key?("secret") }, "#{task["name"]} must not have secret volumes")
  step = ts["steps"][0]
  check((step["volumeMounts"] || []).any? { |m| m["mountPath"] == "/scripts" }, "#{task["name"]} scripts mount")
  cmd = ((step["command"] || []) + (step["args"] || [])).join(" ")
  match = cmd.match(%r{/scripts/([a-z0-9-]+\.sh)})
  check(!match.nil?, "#{task["name"]} references a /scripts/*.sh file")
  check(File.file?(File.join(base, "scripts", match[1])), "#{task["name"]} script exists: #{match[1]}")
  check(step["image"] == "alpine:3.22", "#{task["name"]} image")
end

secret_tasks = all_tasks.select do |task|
  JSON.generate(task).include?("github-app")
end
check(secret_tasks.map { |t| t["name"] } == ["publish"], "github-app secret only in publish task: #{secret_tasks.map { |t| t["name"] }.inspect}")
prepare_task = tasks.find { |t| t["name"] == "prepare-agent" }
prep_env = prepare_task["taskSpec"]["steps"][0]["env"].to_h { |e| [e["name"], e] }
check(prep_env["REPO_URL"]["value"] == "https://github.com/$(params.repo-full-name).git", "prepare-agent repo URL param")
check(prep_env["AGENT_NAME"]["value"] == "ai-spec-$(params.issue-number)", "prepare-agent agent name")
draft_task = tasks.find { |t| t["name"] == "draft" }
draft_env = draft_task["taskSpec"]["steps"][0]["env"].to_h { |e| [e["name"], e] }
check(draft_env["ISSUE_TITLE"]["value"] == "$(params.issue-title)", "draft issue title param")
check(draft_env["ISSUE_BODY"]["value"] == "$(params.issue-body)", "draft issue body param")
check(draft_env["WORKSPACE"]["value"] == "/workspace", "draft workspace env")
publish_task = tasks.find { |t| t["name"] == "publish" }
publish_env = publish_task["taskSpec"]["steps"][0]["env"].to_h { |e| [e["name"], e] }
%w[GITHUB_APP_ID GITHUB_APP_INSTALLATION_ID GITHUB_APP_PRIVATE_KEY].each do |name|
  check(publish_env.dig(name, "valueFrom", "secretKeyRef", "name") == "github-app", "publish secret ref #{name}")
end
check(publish_env["SPEC_FILE"]["value"] == "/workspace/out/spec.md", "publish spec file")
cleanup_task = finally.find { |t| t["name"] == "cleanup-agent" }
cleanup_env = cleanup_task["taskSpec"]["steps"][0]["env"].to_h { |e| [e["name"], e] }
check(cleanup_env["AGENT_NAME"]["value"] == "ai-spec-$(params.issue-number)", "cleanup agent name")


project = load_yaml(File.join(root, "gitops/projects/factory-automation.yaml"))
check(project["kind"] == "AppProject" && project.dig("metadata", "name") == "factory-automation", "AppProject factory-automation")
dest_namespaces = (project.dig("spec", "destinations") || []).map { |d| d["namespace"] }
check(dest_namespaces.sort == %w[factory-automation kagent], "AppProject destinations #{dest_namespaces.inspect}")
check((project.dig("spec", "clusterResourceWhitelist") || []).any? { |r| r["group"] == "" && r["kind"] == "Namespace" }, "AppProject Namespace whitelist")
ns_kinds = (project.dig("spec", "namespaceResourceWhitelist") || []).map { |r| r["kind"] }
%w[ConfigMap ServiceAccount Role RoleBinding CronJob Pipeline AgentTemplate Agent].each do |kind|
  check(ns_kinds.include?(kind), "AppProject namespace whitelist #{kind}")
end

app = load_yaml(File.join(root, "gitops/applications/factory-automation.yaml"))
check(app["kind"] == "Application" && app.dig("metadata", "name") == "factory-automation", "Application factory-automation")
check(app.dig("spec", "project") == "factory-automation", "Application project")
check(app.dig("spec", "source", "path") == "infrastructure/automation", "Application path")
check(app.dig("spec", "destination", "namespace") == "factory-automation", "Application destination")
check(app.dig("spec", "syncPolicy", "automated", "prune") == true, "Application automated prune")
check(app.dig("spec", "syncPolicy", "automated", "selfHeal") == true, "Application automated selfHeal")

kagent_app = load_yaml(File.join(root, "gitops/applications/kagent-spec-writer.yaml"))
check(kagent_app["kind"] == "Application" && kagent_app.dig("metadata", "name") == "kagent-spec-writer", "Application kagent-spec-writer")
check(kagent_app.dig("spec", "project") == "factory-automation", "kagent-spec-writer project")
check(kagent_app.dig("spec", "source", "path") == "infrastructure/kagent", "kagent-spec-writer path")
kagent_include = kagent_app.dig("spec", "source", "directory", "include").to_s
check(kagent_include.include?("spec-writer-agenttemplate.yaml"), "kagent-spec-writer includes template")
check(kagent_include.include?("spec-writer.yaml"), "kagent-spec-writer includes agent")
check(kagent_app.dig("spec", "destination", "namespace") == "kagent", "kagent-spec-writer destination")
check(kagent_app.dig("spec", "syncPolicy", "automated", "prune") == true, "kagent-spec-writer automated prune")
check(kagent_app.dig("spec", "syncPolicy", "automated", "selfHeal") == true, "kagent-spec-writer automated selfHeal")

bootstrap = File.read(File.join(root, "scripts/bootstrap-gitops.sh"))
check(bootstrap.include?("gitops/projects/factory-automation.yaml"), "bootstrap-gitops applies factory-automation project")
verify = File.read(File.join(root, "scripts/verify-gitops.sh"))
check(verify.include?("factory-automation"), "verify-gitops checks factory-automation project")

puts "manifest checks passed"
' "$repo_root"

# Kustomize build must succeed and include generated ConfigMap data.
kubectl_bin="$repo_root/bin/kubectl"
[[ -x "$kubectl_bin" ]] || kubectl_bin="$(command -v kubectl || true)"
[[ -n "$kubectl_bin" && -x "$kubectl_bin" ]] || fail "kubectl is needed for kustomize build check"
kustomize_out="$TMPDIR_BUILD/kustomize.yaml"
"$kubectl_bin" kustomize "$repo_root/infrastructure/automation" > "$kustomize_out"
ruby -ryaml -e '
docs = YAML.load_stream(File.read(ARGV[0])).compact
cm = docs.find { |d| d["kind"] == "ConfigMap" && d.dig("metadata", "name") == "ai-spec-scripts" }
abort "FAIL: kustomize output missing ai-spec-scripts ConfigMap" if cm.nil?
expected = %w[cleanup-agent.sh draft-spec.sh gh-app-token.sh prepare-agent.sh publish-spec.sh scan-issues.sh]
abort "FAIL: generated ConfigMap keys #{cm["data"].keys.inspect}" unless cm["data"].keys.sort == expected
' "$kustomize_out"

# bootstrap-automation.sh must refuse missing GitHub App files before calling kubectl.
tmp_guard="$(mktemp -d)"
trap 'rm -rf "$tmp_guard" "$TMPDIR_BUILD"' EXIT
mkdir -p "$tmp_guard/bin" "$tmp_guard/missing"
cat > "$tmp_guard/bin/kubectl" <<'EOF'
#!/usr/bin/env bash
touch "$GUARD_MARKER"
exit 99
EOF
chmod +x "$tmp_guard/bin/kubectl"
if env PATH="$tmp_guard/bin:$PATH" GUARD_MARKER="$tmp_guard/called" \
  GITHUB_APP_DIR="$tmp_guard/missing" bash "$repo_root/scripts/bootstrap-automation.sh" \
  >"$tmp_guard/out.log" 2>"$tmp_guard/err.log"; then
  fail "bootstrap-automation.sh must refuse missing GitHub App files"
fi
[[ ! -e "$tmp_guard/called" ]] || fail "bootstrap-automation.sh called kubectl before validating files"

# All scripts must parse.
for script in "$repo_root"/infrastructure/automation/scripts/*.sh "$repo_root/scripts/bootstrap-automation.sh"; do
  bash -n "$script"
done

echo "[PASS] manifests"
