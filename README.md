# Agentic Software Factory

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

**An open engineering lab exploring how to build, orchestrate,
secure, and verify AI-powered software delivery systems.**

This repository documents the incremental development of an
Agentic Software Factory using Kubernetes, cloud-native technologies,
deterministic workflows, and AI coding agents.

The project combines hands-on experiments, architectural decisions,
reproducible tutorials, and failure analysis.

## Motivation

AI coding agents are changing how software is written.

As code generation becomes faster, engineering teams face a different
set of challenges. Reviewing changes, verifying correctness, managing
permissions, controlling costs, and maintaining production reliability
all become increasingly important.

What happens when AI agents can generate software faster than humans
can confidently review it?

This project explores how software delivery platforms can address
that problem through automation, isolation, independent verification,
and human oversight.

## Research Question

> Can we build a software delivery platform that allows AI agents
> to implement changes independently while keeping security risks,
> verification costs, and human review workload under control?

We will explore this question through incremental implementation,
controlled experiments, measurable outcomes, and documented failures.

## Project Status

**Early-stage engineering lab.**

The repository includes the architecture decisions, environment setup and the
[local cluster configuration](clusters/kind-config.yaml). Bootstrap installs Cilium
and Hubble before checking the four nodes and system workloads.

Initial experiments were conducted locally before the repository
was established. Their implementation will be introduced through
a structured sequence of commits.

The platform is experimental and is not intended for production use.

## License

Copyright © 2026 Łukasz Biel.

Unless otherwise indicated, the project's original software and technical
documentation are licensed under the [Apache License 2.0](LICENSE).
This includes infrastructure definitions, Kubernetes manifests, scripts,
agent definitions and verification tools. Łukasz Biel also grants this
license for his original software and technical documentation in `v0.1.0`.

### Publication content

Łukasz Biel reserves all rights to his original articles, drafts, LinkedIn
posts and editorial assets under `website/content/`. The Apache License
does not cover these materials. See the [publication terms](website/content/LICENSE.md)
for permissions and the exception for project code examples.

Third-party materials remain subject to their own licenses and terms.

## Author

**Łukasz Biel**

Exploring the intersection of AI, software architecture,
platform engineering, and cloud-native infrastructure.
[https://www.linkedin.com/in/%C5%82ukasz-biel-54856b93/](https://www.linkedin.com/in/%C5%82ukasz-biel-54856b93/)
