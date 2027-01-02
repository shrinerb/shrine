---
title: Processing
---

The [`processing`][processing] plugin allows you to declaratively define file
processing for specified actions. The block is given the original file, and is
expected to return the processed file.

> [!WARNING]
> This plugin is deprecated and will be removed in Shrine 4. Use the
> [`derivatives`][derivatives] plugin instead, see the [upgrading
> guide][upgrading].

```rb
plugin :processing

process(:store) do |io, context|
  # ...
end
```

An example of resizing an image using the [image_processing] library:

```rb
require "image_processing/mini_magick"

process(:store) do |io, context|
  io.download do |original|
    ImageProcessing::MiniMagick
      .source(original)
      .resize_to_limit!(800, 800)
  end
end
```

The declarations are additive and inheritable, so for the same action you can
declare multiple blocks, and they will be performed in the same order, with
output from previous block being the input to next.

## Running processing manually

You can manually trigger the defined processing by calling `#upload` on the
uploader and setting `:action` to the name of your processing block:

```rb
uploader.upload(file, action: :store) # process and upload
```

If you want the result of processing to be multiple files, use the `versions`
plugin.

[processing]: https://github.com/shrinerb/shrine/blob/master/lib/shrine/plugins/processing.rb
[derivatives]: https://shrinerb.com/docs/plugins/derivatives
[upgrading]: https://shrinerb.com/docs/upgrading-to-3
[image_processing]: https://github.com/janko/image_processing
