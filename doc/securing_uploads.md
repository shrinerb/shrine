---
id: securing-uploads
title: Securing Uploads
---

This guide covers security measures that you should consider adding on the
application's side when accepting file uploads.

## Validate file type

It's a good idea to restrict uploads to a list of allowed extensions and MIME
types.

By default, Shrine stores the MIME type from the `Content-Type` header of the
upload request, which isn't guaranteed to hold the actual MIME type of the file.
You can load the [`determine_mime_type`][determine_mime_type] plugin to have it
determined from file content instead.

```rb
# Gemfile
gem "marcel", "~> 2.0"
```
```rb
class MyUploader < Shrine
  plugin :determine_mime_type, analyzer: :marcel
  plugin :validation_helpers

  Attacher.validate do
    validate_extension %w[jpg jpeg png webp]
    validate_mime_type %w[image/jpeg image/png image/webp]
  end
end
```

## Limit filesize

It's a good idea to limit the size of uploaded files, so that attackers cannot
easily flood your storage. For starters you can add a filesize validation to
prevent large files from being uploaded to permanent storage:

```rb
class MyUploader < Shrine
  plugin :validation_helpers

  Attacher.validate do
    validate_max_size 100*1024*1024 # 100 MB
  end
end
```

The following sections cover preventing large files from reaching temporary
storage and the system's temporary directory.

### Limiting filesize in direct uploads

If you're doing direct uploads with the `upload_endpoint` plugin, you can pass
in the `:max_size` option to reject files that are larger than the specified
limit:

```rb
plugin :upload_endpoint, max_size: 100*1024*1024 # 100 MB
```

If you're doing direct uploads to Amazon S3 using the `presign_endpoint`
plugin, you can pass in the `:content_length_range` presign option:

```rb
plugin :presign_endpoint, presign_options: -> (request) {
  { content_length_range: 0..(100*1024*1024) }
}
```

### Limiting filesize at application level

If files are uploaded through your app, you can limit the maximum allowed
`Content-Length` before calling `params` for the first time, to avoid Rack
parsing the request body and creating a Tempfile for uploads that are too large.

```rb
if request.content_length.to_i >= 100*1024*1024 # 100MB
  response.status = 413 # Content Too Large
  response.body = "The uploaded file was too large (maximum is 100MB)"
  request.halt
end

request.params # Rack parses the multipart request params
```

Alternatively you can allow uploads of any size to temporary Shrine storage,
but have Shrine immediately delete files that failed validation by loading the
[`remove_invalid`][remove_invalid] plugin.

```rb
plugin :remove_invalid
```

### Failsafe filesize limiting

If you want to make sure that no large files ever get to your storages, and you
don't care about the error message, you can override `Shrine#upload`:

```rb
class MyUploader < Shrine
  def upload(io, **options)
    fail FileTooLarge if io.respond_to?(:size) && io.size >= 100*1024*1024

    super
  end
end
```

## Limit image dimensions

Images can have a small filesize but very large dimensions (so-called "image
bombs"), and processing them can take a lot of time and memory. So, if you're
processing images, you should validate image dimensions as well:

```rb
# Gemfile
gem "fastimage"
```
```rb
class ImageUploader < Shrine
  plugin :store_dimensions
  plugin :validation_helpers

  Attacher.validate do
    validate_max_size 100*1024*1024

    if validate_mime_type %w[image/jpeg image/png image/webp]
      validate_max_dimensions [5000, 5000]
    end
  end
end
```

If you want to be extra safe, you can add a failsafe before performing
processing:

```rb
class ImageUploader < Shrine
  plugin :store_dimensions
  # ...
  Attacher.derivatives do |original|
    width, height = Shrine.dimensions(original)

    fail ImageBombError if width > 5000 || height > 5000

    # ...
  end
end
```

## Prevent metadata tampering

When a cached file is retained on validation errors, or was directly uploaded,
its data gets assigned to the attachment attribute, including any metadata. By
default Shrine won't re-extract this metadata, because for remote storages that
requires additional HTTP requests.

This means that an attacker can directly upload a malicious file, and then
modify the metadata hash to pass validation before submitting it to your app. To
guard against this, you can load the
[`restore_cached_data`][restore_cached_data] plugin, which will re-extract
metadata from cached files on assignment.

```rb
Shrine.plugin :restore_cached_data
```

## Limit number of files

When doing direct uploads, it's a good idea to throttle requests to the
endpoint (e.g. with [rack-attack]), because even with a filesize limit an
attacker could flood the storage with an unlimited number of files.

You can also limit the *minimum* filesize, to prevent uploading large amounts of
small files:

```rb
class MyUploader < Shrine
  plugin :validation_helpers

  Attacher.validate do
    validate_min_size 10*1024 # 10 KB
    # ...
  end
end
```

## References

* [OWASP: File Upload Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html)
* [OWASP: Unrestricted File Upload](https://community.owasp.org/vulnerabilities/Unrestricted_File_Upload)

[determine_mime_type]: https://shrinerb.com/docs/plugins/determine_mime_type
[remove_invalid]: https://shrinerb.com/docs/plugins/remove_invalid
[restore_cached_data]: https://shrinerb.com/docs/plugins/restore_cached_data
[rack-attack]: https://github.com/rack/rack-attack
