---
title: Fallback Storage
---

The [`fallback_storage`][fallback_storage] plugin allows you to specify a
secondary (fallback) storage that Shrine will read from if a file is not found
in the primary storage.

This is especially useful in a staging or development environment, where you
want to read files from production storage without having to copy them.

```rb
Shrine.storages = {
  cache:    Shrine::Storage::S3.new(endpoint: "https://stage.example.com", prefix: "cache"),
  store:    Shrine::Storage::S3.new(endpoint: "https://stage.example.com"),
  fallback: Shrine::Storage::S3.new(endpoint: "https://production.example.com"),
}

Shrine.plugin :fallback_storage
```

By default, the plugin looks for a storage named `:fallback`. You can override
the fallback storage name by passing the `:store` option:

```rb
Shrine.plugin :fallback_storage, store: :production_store
```

## How it works

The following `Shrine::UploadedFile` methods will use the fallback storage when
the file is missing on the primary storage:

* `UploadedFile#exists?`
* `UploadedFile#url`
* `UploadedFile#open` (and methods relying on it, like `#read` and `#download`)

Uploads and deletes only affect the primary storage, the fallback storage
remains untouched:

```rb
# file exists only in fallback storage
file = Shrine.uploaded_file({ "id" => "some-id", "storage" => "store" })
file.exists? #=> true

file.delete
file.exists? #=> true (still found in fallback storage)
```

When the fallback storage points to production, it's still recommended to use
credentials with read-only permissions.

## Rails example

A common use case is a staging environment that should have access to production
files without storing its own copies:

```rb
# config/initializers/shrine.rb
if Rails.env.production?
  Shrine.storages = {
    cache: Shrine::Storage::S3.new(endpoint: "https://production.example.com", prefix: "cache"),
    store: Shrine::Storage::S3.new(endpoint: "https://production.example.com"),
  }
else
  Shrine.storages = {
    cache: Shrine::Storage::S3.new(endpoint: "https://stage.example.com", prefix: "cache"),
    store: Shrine::Storage::S3.new(endpoint: "https://stage.example.com"),
    production: Shrine::Storage::S3.new(endpoint: "https://production.example.com"),
  }

  Shrine.plugin :fallback_storage, store: :production
end
```

[fallback_storage]: https://github.com/shrinerb/shrine/blob/master/lib/shrine/plugins/fallback_storage.rb
