# kagent and Agent Substrate

The lab was exercised with kagent CLI and charts v1.1.0 on kind ARM64.
Use the dedicated lab kubeconfig and check that the cluster serves
`clustertrustbundles` and `podcertificaterequests` before installing.
See the [installation guide](https://kagent.dev/docs/kagent/latest/setup/installation/).

## Install the runtime

From the repository root, activate the lab and use the pinned kagent CLI.
The installer provisions Agent Substrate and its local dependencies.
The placeholder bootstraps the installer's default model configuration.
The demo agent selects the separate OpenRouter configuration.

```bash
source ./activate.sh
./scripts/doctor.sh
test "$(kubectl config current-context)" = kind-ai-factory
OPENAI_API_KEY=bootstrap-placeholder \
  kagent --config infrastructure/kagent/install.yaml install --provider OpenAI
```

## Configure the model and sandbox

On a fresh install, create the referenced Secret from an existing key file
outside the repository. The ModelConfig and agent contain only references.

```bash
kubectl --context kind-ai-factory -n kagent create secret generic openrouter \
  --from-file=OPENROUTER_API_KEY="$HOME/.config/asf/openrouter.key"

for name in openrouter python-sandbox payment-demo-sandbox code-runner; do
  kubectl --context kind-ai-factory apply -f "infrastructure/kagent/$name.yaml"
done

kubectl --context kind-ai-factory -n kagent wait --for=condition=Ready \
  sandboxtemplate/payment-demo agent/code-runner --timeout=180s
```

The Python scratch template uses a slim image. The payment demo uses the
full Python image because workspace preparation requires Git. Its
[demo repository](https://github.com/biellukasz/factory-payment-demo)
is checked out at the full SHA specified in the template.

## Replay the test

Open a fresh code-runner session and ask it to create a sandbox from
`payment-demo`. Ask it to run these commands inside that sandbox, report
their output and exit codes, and delete the sandbox after collecting results.

```bash
git -C /data/workspace rev-parse HEAD
python3 -m unittest discover -s /data/workspace -v
```

Expect SHA `aa2895abf31e2fed05e084787f513867f084d227`, three passing tests
and exit code 0. An invocation uses the configured OpenRouter credentials
and may incur provider charges. Keep session IDs and logs in local artifacts.
