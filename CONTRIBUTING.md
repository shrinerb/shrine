Issue Guidelines
================

1. Issues should only be created for things that are definitely bugs. If you
   are not sure that the behavior is a bug, ask about it on [GitHub
   Discussions].

2. If you are sure it is a bug, then post a complete description of the issue,
   the simplest possible [self-contained example] showing the problem (please
   do review the link), and the full backtrace of any exception.

Pull Request Guidelines
=======================

1. Try to include tests for all new features and substantial bug
   fixes.

2. Try to include documentation for all new features. In most cases this means
   updating the relevant guide or plugin page in `doc/`, along with RDoc method
   documentation.

3. Follow the style conventions of the surrounding code.

Understanding the codebase
==========================

* The [Design of Shrine] guide gives a general overview of Shrine's core
  classes.

* The [Creating a New Plugin] guide and the [Plugin system of Sequel and Roda]
  article explain how Shrine's plugin system works.

* The [Notes on study of shrine implementation] article gives an in-depth
  walkthrough of the Shrine codebase.

Running tests
=============

The test suite requires that you have the following installed:

* [ImageMagick]
* [SQLite]
* [libvips]

With Homebrew this would be:

```sh
$ brew install imagemagick sqlite vips
```

The test suite is best run using Rake:

```sh
$ bundle exec rake test
```

Code of Conduct
===============

Everyone interacting in the Shrine project’s codebases, issue trackers, and
discussions is expected to follow the [Shrine code of conduct].

[GitHub Discussions]: https://github.com/shrinerb/shrine/discussions
[Shrine code of conduct]: https://github.com/shrinerb/shrine/blob/master/CODE_OF_CONDUCT.md
[ImageMagick]: https://imagemagick.org
[libvips]: https://www.libvips.org/install.html
[SQLite]: https://www.sqlite.org
[Design of Shrine]: /doc/design.md#readme
[Creating a New Plugin]: /doc/creating_plugins.md#readme
[Plugin system of Sequel and Roda]: https://janko.io/the-plugin-system-of-sequel-and-roda/
[Notes on study of shrine implementation]: https://bibwild.wordpress.com/2018/09/12/notes-on-study-of-shrine-implementation/
[self-contained example]: https://github.com/shrinerb/shrine/blob/master/SELF_CONTAINED_EXAMPLE.md
