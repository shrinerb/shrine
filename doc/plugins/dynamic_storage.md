---
title: Dynamic Storage
---

The [`dynamic_storage`][dynamic_storage] plugin allows you to register a
storage using a regex, and evaluate the storage class dynamically depending on
the regex.

```rb
plugin :dynamic_storage

storage /store_(\w+)/ do |match|
  Shrine::Storage::S3.new(bucket: match[1])
end
```

The above example uses S3 storage where the bucket name depends on the storage
name suffix. For example, `:store_foo` will use S3 storage which saves files to
the bucket "foo". The block is yielded an instance of `MatchData`.

This can be useful in combination with the [`default_storage`][default_storage]
plugin.

If the resolver block returns `nil` (e.g. it looks up a record that no longer
exists), `Shrine.find_storage` raises `Shrine::MissingStorage`, which can be
rescued separately from other `Shrine::Error` subclasses:

```rb
storage /store_(\w+)/ do |match|
  Library.find_by(id: match[1])&.storage
end
```
```rb
attacher.file.storage # raises Shrine::MissingStorage if the Library record was deleted
```

[dynamic_storage]: https://github.com/shrinerb/shrine/blob/master/lib/shrine/plugins/dynamic_storage.rb
[default_storage]: https://shrinerb.com/docs/plugins/default_storage
