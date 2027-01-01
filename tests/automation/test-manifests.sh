#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"

ruby -ryaml -e '
def load_yaml(path)
  abort "FAIL: missing #{path}" unless File.file?(path)
  YAML.load_stream(File.read(path)).compact.first
end

def check(condition, message)
  abort "FAIL: #{message}" unless condition
end

root = ARGV[0]
template = load_yaml(File.join(root, "infrastructure/automation/spec-writer-agenttemplate.yaml"))
check(template["kind"] == "AgentTemplate", "template kind")
check(template.dig("metadata", "name") == "spec-writer", "template name")
check(template.dig("metadata", "namespace") == "kagent", "template namespace")
check(template.dig("spec", "modelConfig", "name") == "openrouter-via-gateway", "template modelConfig")
skill = template.dig("spec", "skills", 0) || {}
check(skill["name"] == "brainstorming", "template brainstoring skill name")
check(skill.dig("source", "git", "url") == "https://github.com/obra/superpowers.git", "skill git url")
check(skill.dig("source", "git", "commit") == "522986dabe61efd8bee711a6ffe30df679cf6195", "skill pinned commit")
check(skill.dig("source", "path") == "skills/brainstorming", "skill path")
prompt = template.dig("spec", "systemPrompt").to_s
down = prompt.downcase
check(down.include?("brainstorming"), "template prompt mentions brainstorming")
check(down.include?("never ask"), "template prompt forbids asking")
check(down.include?("open questions"), "template prompt requires Open questions")
check(!down.include?("ask a focused question"), "template prompt must not stay interactive")

agent = load_yaml(File.join(root, "infrastructure/kagent/spec-writer.yaml"))
check(agent["kind"] == "Agent", "agent kind")
check(agent.dig("metadata", "name") == "spec-writer", "agent name")
check(agent.dig("spec", "harnessRef", "name") == "kagent-default", "agent harnessRef")
check(agent.dig("spec", "template", "ref", "name") == "spec-writer", "agent references template")
check(agent.dig("spec", "template", "inline").nil?, "agent has no inline template")
check(agent.dig("spec", "workspace", "repositories", 0, "ref") == "aa2895abf31e2fed05e084787f513867f084d227", "agent workspace pin")
puts "template checks passed"
' "$repo_root"

echo "[PASS] manifests-template"
