# Agent instructions

## Changelog

Add a `CHANGELOG.md` entry for every change that affects users of the gem, such as bug fixes, new features, deprecations and dependency changes. Skip it for changes only to documentation, tests, CI or the website.

* Add the entry at the end of the `## HEAD` section. If the latest section is a released version, add a `## HEAD` section above it.
* Start with the plugin or storage name in backticks when the change is specific to one, and describe the effect on users rather than the implementation.
* Credit the author's GitHub username at the end. When applying someone else's pull request, credit its author.
* Link the advisory when fixing a published security advisory.

```md
* `remove_invalid` – Fix `ArgumentError` when passing validation options (@username)
```
