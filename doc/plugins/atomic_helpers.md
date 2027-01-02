---
title: Atomic Helpers
---

The [`atomic_helpers`][atomic_helpers] plugin provides API for retrieving and
persisting attachments in a concurrency-safe way, which is especially useful
when using the [`backgrounding`][backgrounding] plugin. The database plugins
([`activerecord`][activerecord] and [`sequel`][sequel]) implement atomic
promotion and atomic persistence on top of this plugin.

```rb
plugin :atomic_helpers
```

## Problem statement

When multiple processes (web workers, background jobs etc) are changing the same
attachment concurrently – promoting it, adding derivatives or updating metadata
– there are two types of race conditions that can happen:

1. The attachment gets *replaced* in the meantime. In this case you don't want to
   overwrite the new attachment with the promoted version of the old one, or
   add derivatives and metadata that belong to the old file.

2. Processes overwrite each other's changes. All attachment data is stored in a
   single JSON column, so if two processes load the data, each changes a
   different part of it, and both write it back, the last one wins.

The atomic helpers give you tools to avoid both.

## High-level ORM helpers

If you're using the `activerecord` or `sequel` plugin, you can use the
higher-level `Attacher#atomic_promote` and `Attacher#atomic_persist` methods,
see the [`persistence`][persistence] plugin docs. The rest of this page describes
the lower-level methods they're built on.

## Retrieving

The `Attacher.retrieve` method provided by the plugin instantiates an attacher
from a record instance, attachment name and attachment data, asserting that the
given attachment data matches the attached file on the record.

```rb
# with a model instance
Shrine::Attacher.retrieve(
  model: photo,
  name:  :image,
  file:  { "id" => "abc123", "storage" => "cache" },
)
#=> #<Shrine::Attacher ...>

# with an entity instance
Shrine::Attacher.retrieve(
  entity: photo,
  name:   :image,
  file:   { "id" => "abc123", "storage" => "cache" },
)
#=> #<Shrine::Attacher ...>
```

If the record has `Shrine::Attachment` included, the `#<name>_attacher` method
will be called on the record, which will return the correct attacher class.

```rb
class Photo
  include ImageUploader::Attachment(:image)
end
```
```rb
Shrine::Attacher.retrieve(model: photo, name: :image, file: { ... })
#=> #<ImageUploader::Attacher ...>
```

Otherwise it will call `Attacher.from_model`/`Attacher.from_entity` from the
`model`/`entity` plugin, in which case you need to make sure to call
`Attacher.retrieve` on the appropriate attacher class.

```rb
ImageUploader::Attacher.retrieve(entity: photo, name: :image, file: { ... })
#=> #<ImageUploader::Attacher ...>
```

If the attached file on the record doesn't match the provided attachment data,
a `Shrine::AttachmentChanged` exception is raised. Note that metadata is
allowed to differ, Shrine will only compare location and storage of the file.

```rb
photo.image_data #=> '{"id":"foo","storage":"store","metadata":{...}}'

Shrine::Attacher.retrieve(
  model: photo,
  name:  :image,
  file:  { "id" => "bar", "storage" => "store" },
)
# ~> Shrine::AttachmentChanged: attachment has changed
```

### File data

The `Attacher#file_data` method can be used for sending the attached file data
into a background job. It returns only location and storage of the attached
file, leaving out any metadata or derivatives data that `Attacher#data` would
return. This way the background job payload is kept light.

```rb
attacher.file_data #=> { "id" => "abc123", "storage" => "store" }
```

This value can then be passed as the `:file` argument to
`Shrine::Attacher.retrieve`.

## Promoting

The `Attacher#abstract_atomic_promote` method provided by the plugin promotes
the cached file to permanent storage, reloads the record to check whether the
attachment has changed, and if not persists the promoted file.

Internally it calls `Attacher#abstract_atomic_persist` to do the persistence,
forwarding `:reload` and `:persist` options as well as a given block to it (see
the next section for more details).

```rb
# in the controller
attacher.attach_cached(io)
attacher.cached? #=> true
```
```rb
# in a background job
attacher.abstract_atomic_promote(reload: -> (&block) { ... }, persist: -> { ... })
attacher.stored? #=> true
```

If the attachment has changed during promotion, the promoted file is deleted and
a `Shrine::AttachmentChanged` exception is raised.

If you want to execute some code after the attachment change check but before
persistence, you can pass a block:

```rb
attacher.abstract_atomic_promote(**options) do |reloaded_attacher|
  # this will be executed before persistence
end
```

Any additional options to `Attacher#abstract_atomic_promote` are forwarded to
`Attacher#promote`.

## Persisting

The `Attacher#abstract_atomic_persist` method reloads the record to check
whether the attachment has changed, and if not persists the attachment.

It requires reloader and persister to be passed in, as they will be specific to
the database library you're using. The reloader needs to call the given block
with the reloaded record, while the persister needs to save the record.

```rb
attacher.abstract_atomic_persist(
  reload:  -> (&block) { ... }, # call the block with reloaded record
  persist: -> { ... },          # save the record
)
```

To illustrate, this is how the `Attacher#atomic_persist` method provided by the
`sequel` plugin is implemented:

```rb
attacher.abstract_atomic_persist(
  reload: -> (&block) {
    attacher.record.db.transaction do
      block.call attacher.record.dup.lock! # the DB lock ensures no changes
    end
  },
  persist: -> {
    attacher.record.save_changes(validate: false)
  }
)
```

By default, the file currently set on the attacher will be considered the
original file, and will be compared to the reloaded record. You can specify a
different original file:

```rb
original_file = attacher.file

attacher.set(new_file)

attacher.abstract_atomic_persist(original_file, **options)
```

If you want to execute some code after the attachment change check but before
persistence, you can pass a block:

```rb
attacher.abstract_atomic_persist(**options) do |reloaded_attacher|
  # this will be executed before persistence
end
```

[atomic_helpers]: https://github.com/shrinerb/shrine/blob/master/lib/shrine/plugins/atomic_helpers.rb
[activerecord]: https://shrinerb.com/docs/plugins/activerecord
[sequel]: https://shrinerb.com/docs/plugins/sequel
[persistence]: https://shrinerb.com/docs/plugins/persistence
[backgrounding]: https://shrinerb.com/docs/plugins/backgrounding
