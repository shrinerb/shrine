---
id: retrieving-uploads
title: Retrieving Uploads
---

Uploaded file content is typically retrieved from the storage using a
`Shrine::UploadedFile` object, which is returned by the attachment reader method
on the model instance (e.g. `photo.image`), `Shrine::Attacher#file`, or
`Shrine#upload`. This guide explains the various methods of retrieving file
content and how they work.

## IO-like interface

`Shrine::UploadedFile` objects conform to Shrine's IO-like interface, meaning
they implement `#read`, `#rewind`, `#eof?`, and `#close` matching the behaviour
of the same methods on Ruby's IO class. This also makes them uploadable to other
storages.

```rb
uploaded_file.eof?   #=> false
uploaded_file.read   #=> "..."
uploaded_file.eof?   #=> true
uploaded_file.rewind # rewinds the underlying IO object
uploaded_file.eof?   #=> false
uploaded_file.close  # closes the underlying IO object (this should be called when you're done)
```

These methods are delegated to the IO object returned by the
`Storage#open` method of the underlying Shrine storage. `Storage#open` is
implicitly called when any of these IO methods are called for the first time.

```rb
uploaded_file.read(10) # calls `Storage#open` and assigns result to an instance variable
uploaded_file.read(10)
# ...
```

You can retrieve the underlying IO object returned by `Storage#open` with
`#to_io`:

```rb
uploaded_file.to_io # the underlying IO object returned by `Storage#open`
```

## `Storage#open`

The underlying IO object that `Shrine::UploadedFile` will use depends on the
storage. The `FileSystem` storage will return a `File` object, while `S3` and
most other remote storages will return [`Down::ChunkedIO`] that downloads file
content on-demand.

```rb
Shrine.storages = {
  file_system: Shrine::Storage::FileSystem.new(...),
  s3:          Shrine::Storage::S3.new(...),
}

local_file = Shrine.upload(file, :file_system)
local_file.to_io #=> #<File:/path/to/file>

remote_file = Shrine.upload(file, :s3)
remote_file.to_io #=> #<Down::ChunkedIO> (opens HTTP connection)
remote_file.read(1*1024*1024) # downloads first 1MB
remote_file.read(1*1024*1024) # downloads next 1MB
remote_file.close # closes HTTP connection
```

The `Down::ChunkedIO` object will cache downloaded content to disk in order to
be rewindable, which is used in places such as metadata extraction.

```rb
remote_file.read(1*1024*1024) # downloads and caches first 1MB
remote_file.rewind
remote_file.read(1*1024*1024) # reads first 1MB from the cache
remote_file.read(1*1024*1024) # downloads and caches next 1MB
```

If you want to turn off caching to disk, most storages allow you to pass
`:rewindable` to `Storage#open`:

```rb
remote_file.open(rewindable: false)
remote_file.read(1*1024*1024) # downloads first 1MB (no caching to disk)
remote_file.rewind #~> IOError: this Down::ChunkedIO is not rewindable
```

## Opening

The `Shrine::UploadedFile#open` method can be used to open the uploaded file
explicitly:

```rb
uploaded_file.open # calls `Storage#open` and assigns result to an instance variable
uploaded_file.read
uploaded_file.close
```

This is useful if you want to control where `Storage#open` will be called, or if
you want to pass additional storage-specific options to it. For example, with S3
storage you can pass server-side encryption parameters:

```rb
uploaded_file.open(
  sse_customer_algorithm: "AES256",
  sse_customer_key:       "secret_key",
  sse_customer_key_md5:   "secret_key_md5",
)
```

`Shrine::UploadedFile#open` also accepts a block, which will ensure that the
underlying IO object is closed at the end of the block.

```rb
uploaded_file.open do
  uploaded_file.read(1000)
  # ...
end # underlying IO object is closed
```

The return value of the block is returned, which you can use to safely retrieve
the whole content of a file, without leaving any temporary files lying around.

```rb
content = uploaded_file.open(&:read) # open, read, and close
content # uploaded file content
```

## Streaming

The `Shrine::UploadedFile#stream` method can be used to stream uploaded file
content to a writable destination object.

```rb
destination = StringIO.new # from the "stringio" standard library
uploaded_file.stream(destination)
destination.rewind

destination # holds the file content
```

The destination can be any object that responds to `#write` and returns the
number of bytes written, or a path string.

`Shrine::UploadedFile#stream` will play nicely with
`Shrine::UploadedFile#open`, meaning it will not re-open the uploaded file if
it's already opened.

```rb
uploaded_file.open do
  uploaded_file.stream(destination)
end
```

Any additional options are forwarded to `Storage#open`:

```rb
uploaded_file.stream(destination, rewindable: false) # skip caching content to disk
```

If you want to stream uploaded file content to the response body in a Rack
application (Rails, Sinatra, Roda etc), see the [`rack_response`][rack_response]
plugin.

## Downloading

The `Shrine::UploadedFile#download` method can be used to download uploaded
file content to disk. It streams the content into a temporary file, and returns
an open `Tempfile` object.

```rb
tempfile = uploaded_file.download
tempfile #=> #<Tempfile:...>

tempfile.path   #=> "/var/folders/k7/6zx6dx6x7ys3rv3srh0nyfj00000gn/T/20181227-2915-m2l6c1"
tempfile.read   #=> "..."
tempfile.close! # close and unlink
```

If a block is given, the `Tempfile` object is yielded to it, and after the block
finishes it's automatically closed and deleted.

```rb
uploaded_file.download do |tempfile|
  tempfile.path   #=> "/var/folders/k7/6zx6dx6x7ys3rv3srh0nyfj00000gn/T/20181227-2915-m2l6c1"
  tempfile.read   #=> "..."
  # ...
end # tempfile is closed and deleted
```

Like `Shrine::UploadedFile#stream`, it will only open the uploaded file if it's
not already opened.

```rb
uploaded_file.open do
  tempfile = uploaded_file.download
  # ...
end
```

Any options are forwarded to `Storage#open` (unless the uploaded file was
already opened, in which case `Storage#open` was already called).

Every time `Shrine::UploadedFile#download` is called, it will make a new copy
of the uploaded file content. If you plan to retrieve uploaded file content
multiple times for the same `Shrine::UploadedFile` instance, consider using the
[`tempfile`][tempfile] plugin.

[`Down::ChunkedIO`]: https://github.com/janko/down#streaming
[rack_response]: https://shrinerb.com/docs/plugins/rack_response
[tempfile]: https://shrinerb.com/docs/plugins/tempfile
