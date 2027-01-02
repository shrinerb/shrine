---
id: creating-storages
title: Writing a Storage
---

Shrine ships with FileSystem, S3 and Memory storages, but you can also create
your own. A storage is a class which needs to implement `#upload`, `#open`,
`#url`, `#exists?`, and `#delete` methods.

```rb
class Shrine
  module Storage
    class MyStorage
      def upload(io, id, shrine_metadata: {}, **upload_options)
        # uploads `io` to the location `id`, can accept upload options
      end

      def open(id, **options)
        # returns the remote file as an IO-like object
      end

      def url(id, **options)
        # returns URL to the remote file, can accept URL options
      end

      def exists?(id)
        # returns whether the file exists on storage
      end

      def delete(id)
        # deletes the file from the storage
      end
    end
  end
end
```

## Upload

The `#upload` storage method is called by `Shrine#upload`, it accepts an IO
object (`io`) and upload location (`id`) and is expected to upload the IO
content to the specified location. It's also given `:shrine_metadata` that was
extracted from the IO, which can be used for specifying request headers on
upload. The storage can also support custom upload options (which users can set
with the [`upload_options`][upload_options] plugin).

```rb
class MyStorage
  # ...
  def upload(io, id, shrine_metadata: {}, **upload_options)
    # uploads `io` to the location `id`, can accept upload options
  end
  # ...
end
```

Received IO objects won't always be file objects, they're only guaranteed to
respond to `#read`, `#rewind`, `#eof?` and `#close`. So, if you're uploading over
HTTP, make sure that your HTTP client supports streaming arbitrary IO objects
(e.g. [HTTP.rb]), and test the storage with a [fake IO] object.

If your storage doesn't control which id the uploaded file will have, you
can modify the `id` variable before returning:

```rb
def upload(io, id, shrine_metadata: {}, **upload_options)
  # ...
  id.replace(actual_id)
end
```

Likewise, if you need to save some information into the metadata after upload
(e.g. if the MIME type of the file changes on upload), you can modify the
metadata hash:

```rb
def upload(io, id, shrine_metadata: {}, **upload_options)
  # ...
  shrine_metadata.merge!(returned_metadata)
end
```

## Open

The `#open` storage method is called by various `Shrine::UploadedFile` methods
that retrieve uploaded file content. It accepts the file location and is
expected to return an IO-like object (that implements `#read`, `#rewind`,
`#eof?`, `#close`, and ideally `#size`) that represents the uploaded file.

```rb
class MyStorage
  # ...
  def open(id, **options)
    # returns the remote file as an IO-like object
  end
  # ...
end
```

Ideally, the returned IO object should lazily retrieve uploaded content, so
that in cases where metadata needs to be extracted from an uploaded file, only
a small portion of the file will be downloaded.

It's recommended to use the [Down] gem for this. If the storage exposes its
files over HTTP, you can use `Down.open`, otherwise if it's possible to stream
chunks of content from the storage, that can be wrapped in a `Down::ChunkedIO`.

The storage can support additional options to customize how the file will be
opened, `Shrine::UploadedFile#open` and `Shrine::UploadedFile#download` will
forward any given options to `#open`.

When the file is not found, a `Shrine::FileNotFound` exception should be raised.

## Url

The `#url` storage method is called by `Shrine::UploadedFile#url`, it accepts a
file location and is expected to return a resolvable URL to the uploaded file.
Custom URL options can be supported if needed, `Shrine::UploadedFile#url` will
forward any given options to `#url`.

```rb
class MyStorage
  # ...
  def url(id, **options)
    # returns URL to the remote file, can accept URL options
  end
  # ...
end
```

If the storage does not have uploaded files accessible via HTTP, the `#url`
method should return `nil`. Note that in this case users can use the
[`download_endpoint`][download_endpoint] or [`rack_response`][rack_response]
plugins to create a downloadable link, which are implemented in terms of
`#open`.

## Exists

The `#exists?` storage method is called by `Shrine::UploadedFile#exists?`, it
accepts a file location and should return `true` if the file exists on the
storage and `false` otherwise.

```rb
class MyStorage
  # ...
  def exists?(id)
    # returns whether the file exists on storage
  end
  # ...
end
```

## Delete

The `#delete` storage method is called by `Shrine::UploadedFile#delete`, it
accepts a file location and is expected to delete the file from the storage.

```rb
class MyStorage
  # ...
  def delete(id)
    # deletes the file from the storage
  end
  # ...
end
```

This method should not raise an exception if the file doesn't exist.

## Presign

If the storage service supports direct uploads, and requires fetching
additional information from the server, you can implement a `#presign` method,
which will be called by the [`presign_endpoint`][presign_endpoint] plugin. It
should return a Hash with the following keys:

* `:method` – HTTP verb that should be used
* `:url` – URL to which the file should be uploaded
* `:fields` – Hash of request parameters that should be used for the upload (optional)
* `:headers` – Hash of request headers that should be used for the upload (optional)

```rb
class MyStorage
  # ...
  def presign(id, **options)
    # returns a Hash with :method, :url, :fields, and :headers keys
  end
  # ...
end
```

The storage can support additional options to customize how the presign will be
generated, those can be forwarded via the `:presign_options` option on the
`presign_endpoint` plugin.

## Delete Prefixed and Clear

The following methods aren't called by Shrine itself, but it's good for storages
to provide them, so that users can delete files using a consistent API:

* `#delete_prefixed` – deletes all files in a given directory/prefix
* `#clear!` – deletes all files from the storage

```rb
class MyStorage
  # ...
  def delete_prefixed(delete_prefix)
    # deletes all files under the given prefix
  end

  def clear!
    # deletes all files in the storage
  end
  # ...
end
```

## Update

If your storage supports updating data of existing files (e.g. some metadata),
the convention is to create an `#update` method:

```rb
class MyStorage
  # ...
  def update(id, **options)
    # update data of the file
  end
  # ...
end
```

## Linter

To check that your storage implements all these methods correctly, you can use
`Shrine::Storage::Linter`:

```rb
require "shrine/storage/linter"

storage = Shrine::Storage::MyStorage.new(*args)
linter = Shrine::Storage::Linter.new(storage)
linter.call
```

The linter will test your methods with fake IO objects, and raise a
`Shrine::LintError` if any part of the contract isn't satisfied.

If you want to specify the IO object to use for testing (e.g. you need the IO
to be an actual image), you can pass in a lambda which returns the IO when
called:

```rb
linter.call(-> { File.open("test/fixtures/image.jpg") })
```

If you want warnings to be printed instead of errors being raised, you can pass
`action: :warn` when initializing:

```rb
linter = Shrine::Storage::Linter.new(storage, action: :warn)
```

Note that the linter doesn't cover edge cases specific to your storage, so you
should still write your own tests.

[HTTP.rb]: https://github.com/httprb/http
[fake IO]: https://github.com/shrinerb/shrine/blob/master/test/support/fakeio.rb
[Down]: https://github.com/janko/down
[upload_options]: https://shrinerb.com/docs/plugins/upload_options
[download_endpoint]: https://shrinerb.com/docs/plugins/download_endpoint
[rack_response]: https://shrinerb.com/docs/plugins/rack_response
[presign_endpoint]: https://shrinerb.com/docs/plugins/presign_endpoint
