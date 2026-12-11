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
