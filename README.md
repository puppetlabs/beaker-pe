# beaker-pe

The Puppet Enterprise (PE) Beaker Library

- [beaker-pe](#beaker-pe)
  - [What is This Thing?](#what-is-this-thing)
  - [Documentation](#documentation)
  - [Upgrading from 0.y to 1.y?](#upgrading-from-0y-to-1y)
  - [Gem Installing](#gem-installing)
  - [Spec Testing](#spec-testing)
    - [Acceptance Testing](#acceptance-testing)
  - [Releasing](#releasing)
  - [Questions](#questions)

## What is This Thing?

The PE Beaker library contains all PE-specific

1. installation methods
2. helpers

that help someone acceptance test PE easier with Beaker.

## Documentation

- [Rubydocs](http://www.rubydoc.info/github/puppetlabs/beaker-pe) contain the
technical reference for APIs and other aspects of beaker-pe. They describe
how it works and how to use it but assume that you have a basic understanding
of key concepts.
- [How-to guides](docs/how_to) are recipes. They guide you through the steps
involved in addressing key problems and use-cases. For instance, checkout our
[How-to Install Puppet Enterprise doc](docs/how_to/install_puppet_enterprise.md).

## Configuration

### Running install/upgrade steps serially (`pe_run_in_parallel`)

Several PE install/upgrade steps act on many hosts at once by `fork()`ing a child
process per host, each with its own SSH connection. **On macOS, forking a Ruby
process that has already used `Net::SSH` deadlocks the child**, so these steps hang
until beaker's watchdog kills them (`RuntimeError: Child process ran longer than
timeout of 1800`). This does not happen on Linux/CI.

Because of this, beaker-pe defaults to running these steps **serially on macOS** and
**in parallel on every other platform**. You can override the default either way:

- Option: set `pe_run_in_parallel: true` (or `false`) in your beaker options.
- Env var: `export BEAKER_PE_RUN_IN_PARALLEL=1` (or `0`) before running beaker.

Precedence, highest first: the `BEAKER_PE_RUN_IN_PARALLEL` env var, then the
`pe_run_in_parallel` option, then the platform default (`false` on macOS, `true`
elsewhere). For the env var, `1`, `true`, or `yes` force parallel; `0`, `false`, or
`no` force serial.

### Skipping the services.conf agent run (`pe_skip_services_conf_agent_run`)

After installing or upgrading PE, beaker-pe runs an extra `puppet agent -t` on the
primary to populate services.conf (PE-19054). It does this on two install paths:

- fresh installs (PE 2016.4 or later) of a monolithic primary whose other hosts
  are all frictionless agents, not from a `-preload` image;
- installs and upgrades with a `pe_postgres` node (beaker-pe's PE-managed
  external PostgreSQL path), with the primary roles on one host or split across
  hosts.

All other installs and upgrades use paths with no such separate run; upgrades
without a `pe_postgres` node always use the generic path. The switch has no
effect there: the generic path (which split installs without a `pe_postgres`
node also use) already runs puppet twice on each installed host unless
masterless, and the preload path has no post-install run of its own on the
primary. When installing through `install_pe_on`/`upgrade_pe_on`, beaker-pe
logs a warning if the switch is set to skip the run on one of those other paths.

PE versions that include PE-49346 build services.conf during `puppet
infrastructure configure`, so on those versions the run isn't needed, and running
it would hide any regression where configure leaves services.conf incomplete. On
older PE, skipping it can leave services.conf incomplete.

Skipping it still leaves one post-install agent run on the primary ("Run puppet
to setup mcollective and pxp-agent" on a monolithic install, "First puppet run
on infrastructure + postgres node" on a `pe_postgres` layout), and other steps
can add more: installing agents can run puppet there (to add a `pe_repo`
platform class for an agent on another platform, or, on PE older than 2023.8.1
with any Debian, Ubuntu or SLES host, to refresh the `pe_repo` GPG key), and a
`pe_postgres` layout with any other hosts runs puppet on the primary to set up
mcollective/pxp-agent. Those extra runs can still fill in services.conf. For the
strictest check, use a layout that adds none: a monolithic install with no
agents (or, on PE 2023.8.1 or later, only agents on the primary's packaging
platform), or a `pe_postgres` layout with only the infrastructure hosts.

To set it:

- Option: set `pe_skip_services_conf_agent_run: true` in your global beaker
  options (the per-call `opts` passed to `install_pe_on`/`upgrade_pe_on` are
  not read).
- Env var: `export BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN=1` before running beaker.

Precedence, highest first: the env var, then the option, then the default
(`false`: the run still happens). A blank env var, or a blank option, counts as
unset. An option of `true` or `false` is used as is. Other values (the env var,
or an option given as a string, number or symbol) ignore case and surrounding
whitespace: `1`, `true`, `yes`, or `on` skip the run; `0`, `false`, `no`, or
`off` keep it. Any other value raises an error before any host work, so a typo
can't silently bring the run back. On the two paths that have the run, whenever
a setting is given, beaker-pe logs whether the run was skipped or kept and which
setting decided it, so an env var overriding the option is visible in the log.
On other paths only a skip setting is logged (as the warning above).

## Upgrading from 0.y to 1.y?

If you've used beaker-pe previously (during the 0.y versions), you'll
have to change the way that you include beaker-pe for 1.y versions &
beyond.

Before, you could just include beaker itself and you'd get beaker-pe
because beaker required beaker-pe. With beaker 3.0, this dependency has
been taken out of beaker. Now to use beaker-pe, you'll have to do two
things:

1. add a beaker-pe requirement as a sibling to your current beaker gem
  requirement
2. put a `require 'beaker-pe'` statement in your tests/code that need
  beaker-pe-specific functionality

## Gem Installing

Spec tests require a version of scooter that is private. Execute
`export GEM_SOURCE=https://artifactory.delivery.puppetlabs.net/artifactory/api/gems/rubygems/` prior to running
`bundle install --path .bundle/gems/`.

## Spec Testing

Spec tests all live under the `spec` folder.  These are the default rake task, &
so can be run with a simple `bundle exec rake`, as well as being fully specified
by running `bundle exec rake test:spec:run` or using the `test:spec` task.

There are also code coverage tests built into the template, which can be run
with spec testing by running the `test:spec:coverage` rake task.

### Acceptance Testing

Acceptance tests live in the `acceptance/tests` folder.  These are Beaker tests,
& are dependent on having Beaker installed. Note that this will happen with a
`bundle install` execution, but can be avoided if you're not looking to run
acceptance tests by ignoring the `acceptance_testing` gem group.

You can run the acceptance testing suite by invoking the `test:acceptance` rake
task. It should be noted that this is a shortcut for the `test:acceptance:quick`
task, which is named as such because it uses no pre-suite.  This uses a default
provided hosts file for acceptance under the `acceptance/config` directory. If
you'd like to provide your own hosts file, set the `CONFIG` environment variable.

## Releasing

Prerequisites (without these steps you will almost certainly hit API rate limits):

1. Generate [an API token](https://github.com/settings/tokens) with repository permissions and authorize the Puppet organization after generating.
2. Export that token as `CHANGELOG_GITHUB_TOKEN`

Open a release prep PR and run the release action:

1. Bump the "version" parameter in `lib/beaker-pe/version.rb` appropriately based merged pull requests since the last release.
2. Run `./release-prep` to update `CHANGELOG.md`.
3. Commit and push changes to a new branch, then open a pull request against `main` and be sure to add the "maintenance" label.
4. After the pull request is approved and merged, run the "Tag Release & Push Gem" workflow on `main`: Actions --> Tag Release & Push Gem --> Run workflow --> Branch: main --> Run workflow, or `gh workflow run "Tag Release & Push Gem" -R puppetlabs/beaker-pe`.

## Questions

If you have questions, please reach out to our
[MAINTAINERS](MAINTAINERS).
