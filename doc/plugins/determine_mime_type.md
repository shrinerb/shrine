---
title: Determine MIME Type
---

The [`determine_mime_type`][determine_mime_type] plugin allows you to determine
and store the actual MIME type of the file analyzed from file content.

```rb
plugin :determine_mime_type
```

By default the UNIX [file] utility is used to determine the MIME type, and the
result is automatically written to the `mime_type` metadata field. You can
choose a different built-in MIME type analyzer, for example:

```rb
plugin :determine_mime_type, analyzer: :marcel
```

## Analyzers

The following analyzers are accepted:

| Name            | Description                                                                                                                         |
| :-------------- | :---------------------------------------------------------------------------------------------------------------------------------- |
| `:file`         | (**Default**). Uses the [file] utility to determine the MIME type from file contents.                                               |
| `:fastimage`    | Uses the [fastimage] gem to determine the MIME type from file contents. Only recognizes images.                                     |
| `:filemagic`    | (**Deprecated**, will be removed in Shrine 4). Uses the [ruby-filemagic] gem to determine the MIME type from file contents, using a similar MIME database as the `file` utility. The gem is unmaintained and doesn't compile on Ruby 4.1 or later. |
| `:mimemagic`    | Uses the [mimemagic] gem to determine the MIME type from file contents.                                                             |
| `:marcel`       | Uses the [marcel] gem to determine the MIME type from file contents.                                                                |
| `:mime_types`   | Uses the [mime-types] gem to determine the MIME type from the file extension.                                                       |
| `:mini_mime`    | Uses the [mini_mime] gem to determine the MIME type from the file extension.                                                        |
| `:content_type` | Retrieves the value of the `#content_type` attribute of the IO object, which normally comes from the `Content-Type` request header. |

The `:mime_types`, `:mini_mime` and `:content_type` analyzers don't look at file
contents, so they're not guaranteed to return the actual MIME type of the file.

You'll need to ensure the corresponding utility or gem is installed.

## Analyzer options

Currently, Marcel is the only analyzer that accepts options. They can be set in
one of two ways:

```rb
plugin :determine_mime_type, analyzer: :marcel, analyzer_options: { filename_fallback: true }

# or

plugin :determine_mime_type, analyzer: -> (io, analyzers) do
  analyzers[:marcel].call(io, filename_fallback: true)
end
```

When `:filename_fallback` is set to `true`, the filename will be used when the
MIME type couldn't be determined from the file content (defaults to `false`).

## Custom analyzer

If a single analyzer isn't able to recognize all of the file types in your
application, you can combine the built-in analyzers. For example, if you want to
correctly determine MIME type of .css, .js, .json, .csv, .xml, or similar
text-based files, you can combine `file` and `mime_types` analyzers:

```rb
plugin :determine_mime_type, analyzer: -> (io, analyzers) do
  mime_type = analyzers[:file].call(io)
  mime_type = analyzers[:mime_types].call(io) if mime_type == "text/plain"
  mime_type
end
```

## API

You can also use the methods for determining the MIME type directly:

```rb
# or YourUploader.determine_mime_type(io)
Shrine.determine_mime_type(io) #=> "image/jpeg" (calls the defined analyzer)
# or just
Shrine.mime_type(io) #=> "image/jpeg" (calls the defined analyzer)

# or YourUploader.mime_type_analyzers
Shrine.mime_type_analyzers[:file].call(io) #=> "image/jpeg" (calls a built-in analyzer)
```

## Instrumentation

If the `instrumentation` plugin has been loaded, the `determine_mime_type` plugin
adds instrumentation around determining MIME type.

```rb
# instrumentation plugin needs to be loaded *before* determine_mime_type
plugin :instrumentation
plugin :determine_mime_type
```

Analyzing MIME type will trigger a `mime_type.shrine` event with the following
payload:

| Key         | Description                            |
| :---------- | :------------------------------------- |
| `:io`       | The IO object                          |
| `:uploader` | The uploader class that sent the event |

A default log subscriber is added as well which logs these events:

```
MIME Type (33ms) – {io: StringIO, uploader: Shrine}
```

You can also use your own log subscriber:

```rb
plugin :determine_mime_type, log_subscriber: -> (event) {
  Shrine.logger.info JSON.generate(name: event.name, duration: event.duration, **event.payload)
}
```
```
{"name":"mime_type","duration":24,"io":"#<StringIO:0x00007fb7c5b08b80>","uploader":"Shrine"}
```

Or disable logging altogether:

```rb
plugin :determine_mime_type, log_subscriber: nil
```

[determine_mime_type]: https://github.com/shrinerb/shrine/blob/master/lib/shrine/plugins/determine_mime_type.rb
[file]: https://linux.die.net/man/1/file
[ruby-filemagic]: https://github.com/blackwinter/ruby-filemagic
[mimemagic]: https://github.com/mimemagicrb/mimemagic
[marcel]: https://github.com/rails/marcel
[mime-types]: https://github.com/mime-types/ruby-mime-types
[mini_mime]: https://github.com/discourse/mini_mime
[fastimage]: https://github.com/sdsykes/fastimage
