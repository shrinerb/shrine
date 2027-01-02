---
id: file-system
title: File System
---

The FileSystem storage handles uploads to the filesystem, and it is most
commonly initialized with a "base" folder and a "prefix":

```rb
require "shrine/storage/file_system"

storage = Shrine::Storage::FileSystem.new("public", prefix: "uploads")
storage.url("image.jpg") #=> "/uploads/image.jpg"
```

This storage will upload all files to "public/uploads", and the URLs of the
uploaded files will start with "/uploads/". If you're uploading files to the
`public` directory itself, you need to set `:prefix` to `"/"`:

```rb
storage = Shrine::Storage::FileSystem.new("public", prefix: "/") # no prefix
storage.url("image.jpg") #=> "/image.jpg"
```

You can also initialize the storage just with the "base" directory, in which
case URLs will be absolute paths to files on disk:

```rb
storage = Shrine::Storage::FileSystem.new(Dir.tmpdir)
storage.url("image.jpg") #=> "/var/folders/k7/6zx6dx6x7ys3rv3srh0nyfj00000gn/T/image.jpg"
```

## Host

If you're serving files via a CDN, or need absolute URLs, you can pass the
`:host` option to `#url`:

```rb
storage = Shrine::Storage::FileSystem.new("public", prefix: "uploads")
storage.url("image.jpg", host: "https://abc123.cloudfront.net")
#=> "https://abc123.cloudfront.net/uploads/image.jpg"
```

To have the `:host` option passed automatically for every URL, use the
[`url_options`][url_options] plugin:

```rb
Shrine.plugin :url_options, store: { host: "https://abc123.cloudfront.net" }
```

## Moving

If you're uploading files on disk and want to improve performance, you can tell
the `FileSystem#upload` method to **move** files instead of copying them:

```rb
storage.upload(file, "path/to/destination", move: true) # performs the `mv` command

File.exist?(file.path) #=> false
```

If both temporary and permanent storage are `FileSystem`, you can make this
option default with the [`upload_options`][upload_options] plugin:

```rb
Shrine.plugin :upload_options, cache: { move: true }, store: { move: true }
```

## Path

You can retrieve the path to the file using `#path`:

```rb
storage.path("image.jpg") #=> #<Pathname:/path/to/app/public/uploads/image.jpg>
```

## Deleting prefixed

If you want to delete all files in some directory, you can use
`FileSystem#delete_prefixed`:

```rb
storage.delete_prefixed("some_directory/") # deletes all files in "some_directory/"
```

## Clearing cache

If you're using FileSystem as temporary storage, you will probably want to
periodically delete old files which aren't used anymore:

```rb
file_system = Shrine.storages[:cache]
file_system.clear! { |path| path.mtime < Time.now - 7*24*60*60 } # delete files older than 1 week
```

## Permissions

The storage sets the default UNIX permissions to 0644 for files and 0755 for
directories, but you can change that:

```rb
Shrine::Storage::FileSystem.new("directory", permissions: 0600, directory_permissions: 0700)
```

## Heroku

Heroku has an ephemeral filesystem, which isn't shared between dynos and gets
wiped on each restart or deploy. This makes FileSystem storage unsuitable for
permanent storage there, and for temporary storage as well if you're promoting
files in a background job.

[upload_options]: https://shrinerb.com/docs/plugins/upload_options
[url_options]: https://shrinerb.com/docs/plugins/url_options
