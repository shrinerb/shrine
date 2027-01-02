---
title: Tempfile
---

The [`tempfile`][tempfile] plugin makes it easier to reuse a single copy of an
uploaded file on disk.

```rb
Shrine.plugin :tempfile
```

The plugin provides the `UploadedFile#tempfile` method, which downloads the
uploaded file to disk on first call, and returns the same temporary file on
subsequent calls. The tempfile is deleted when the uploaded file is closed:

```rb
uploaded_file.open do
  uploaded_file.tempfile #=> #<Tempfile:...> (file is downloaded and cached)
  uploaded_file.tempfile #=> #<Tempfile:...> (cache is returned)
end # tempfile is deleted
```

You can also call it without opening the uploaded file. In that case, it's
recommended to close the uploaded file when you're done, otherwise the tempfile
is deleted only once it's garbage collected:

```rb
uploaded_file.tempfile #=> #<Tempfile:...>
# ...
uploaded_file.close # tempfile is deleted
```

This plugin also modifies `Shrine.with_file` to call `UploadedFile#tempfile`
when the given IO object is an open `UploadedFile`. If the uploaded file isn't
open, `Shrine.with_file` will download it separately. Since `Shrine.with_file`
is typically called on the `Shrine` class directly, it's recommended to load
this plugin globally.

[tempfile]: https://github.com/shrinerb/shrine/blob/master/lib/shrine/plugins/tempfile.rb
