---
id: direct-s3
title: Direct Uploads to S3
---

Shrine gives you the ability to upload files directly to Amazon S3 (or any
other storage service that accepts direct uploads). This is beneficial for
several reasons:

* Your app doesn't spend resources on accepting uploads, and large uploads
  aren't subject to request timeouts.

* If both temporary and permanent storage are S3, promoting a file to permanent
  storage will simply issue an S3 copy request, without any downloading and
  reuploading.

* It works with multiple servers and with hosts that have an ephemeral
  filesystem (such as Heroku), where caching files to disk isn't an option.

## Storage

To start, let's set both temporary and permanent storage to S3, with the
temporary storage uploading to the `cache/` prefix:

```rb
# Gemfile
gem "shrine", "~> 3.0"
gem "aws-sdk-s3", "~> 1.14"
```
```rb
require "shrine/storage/s3"

s3_options = {
  bucket:            "<YOUR BUCKET>", # required
  access_key_id:     "<YOUR KEY>",
  secret_access_key: "<YOUR SECRET>",
  region:            "<REGION>",
}

Shrine.storages = {
  cache: Shrine::Storage::S3.new(prefix: "cache", **s3_options),
  store: Shrine::Storage::S3.new(**s3_options),
}
```

## Bucket CORS configuration

In order to be able to upload files directly to your S3 bucket from the browser,
you'll need to update your bucket's [CORS configuration][CORS guide]. You can do
that from the AWS S3 Console, under the "Permissions" tab of your bucket.

If you're using [Uppy], this is the recommended CORS configuration for the
[AWS S3 plugin][uppy aws-s3] that should work for both POST and PUT uploads:

```json
[
    {
        "AllowedOrigins": [ "https://my-app.com" ],
        "AllowedMethods": [ "GET", "POST", "PUT" ],
        "MaxAgeSeconds": 3000,
        "AllowedHeaders": [
            "Authorization",
            "x-amz-date",
            "x-amz-content-sha256",
            "Content-Type",
            "Content-Disposition"
        ],
        "ExposeHeaders": [ "ETag" ]
    },
    {
        "AllowedOrigins": [ "*" ],
        "AllowedMethods": [ "GET" ],
        "MaxAgeSeconds": 3000
    }
]
```

Replace `https://my-app.com` with the URL to your app (in development you can
set this to `*`).

## Strategy A (dynamic)

* Best user experience
* Single or multiple file uploads
* Some JavaScript needed

When the user selects a file in the form, on the client side we asynchronously
fetch the upload parameters from the server, and use it to upload the file to
S3. It's recommended to use [Uppy] for client side uploads.

The `presign_endpoint` plugin provides a Rack application that generates these
upload parameters, which we can just mount in our application. We'll make our
presign endpoint also use the additional `type` and `filename` query parameters
to set `Content-Type` header, `Content-Disposition` header (using the
[content_disposition] gem), as well as limit the upload size to 10 MB (see
[`Shrine::Storage::S3#presign`] for the list of available options).

```rb
Shrine.plugin :presign_endpoint, presign_options: -> (request) {
  # Uppy will send the "filename" and "type" query parameters
  filename = request.params["filename"]
  type     = request.params["type"]

  {
    content_disposition:    ContentDisposition.inline(filename), # set download filename
    content_type:           type,                                # set content type (required if using DigitalOcean Spaces)
    content_length_range:   0..(10*1024*1024),                   # limit upload size to 10 MB
  }
}
```
```rb
# config/routes.rb (Rails)
Rails.application.routes.draw do
  mount Shrine.presign_endpoint(:cache) => "/s3/params"
end
```

The above will create a `GET /s3/params` route, which internally calls
[`Shrine::Storage::S3#presign`] to return the HTTP verb (POST) and the S3 URL
to which the file should be uploaded, along with the required POST parameters
and request headers.

```json
{
  "method": "post",
  "url": "https://my-bucket.s3-eu-west-1.amazonaws.com",
  "fields": {
    "key": "b7d575850ba61b44c8a9ff889dfdb14d88cdc25f8dd121004c8",
    "policy": "eyJleHBpcmF0aW9uIjoiMjAxNS0QwMToxMToyOVoiLCJjb25kaXRpb25zIjpbeyJidWNrZXQiOiJ...",
    "x-amz-credential": "AKIAIJF55TMZYT6Q/20151024/eu-west-1/s3/aws4_request",
    "x-amz-algorithm": "AWS4-HMAC-SHA256",
    "x-amz-date": "20151024T001129Z",
    "x-amz-signature": "c1eb634f83f96b69bd675f535b3ff15ae184b102fcba51e4db5f4959b4ae26f4"
  },
  "headers": {}
}
```

Uppy's [AWS S3][uppy aws-s3] plugin in Companion mode will then fetch these
parameters from `<companionEndpoint>/s3/params` and use them to upload the file
directly to S3:

```js
uppy.use(AwsS3, {
  companionEndpoint: '', // relative to the current host
  shouldUseMultipart: false, // Shrine's presign endpoint only signs single-request uploads
})
```

Once the file has been uploaded, you can generate a JSON representation of the
uploaded file on the client side (the S3 object key is available as
`response.body.key` in the `upload-success` event), and write it to the hidden
attachment field (or send it directly in an AJAX request).

```json
{
  "id": "302858ldg9agjad7f3ls.jpg",
  "storage": "cache",
  "metadata": {
    "size": 943483,
    "filename": "nature.jpg",
    "mime_type": "image/jpeg"
  }
}
```

* `id` – location of the file on S3 (minus the `:prefix`)
* `storage` – direct uploads typically use the `:cache` storage
* `metadata` – hash of metadata extracted from the file

Once the form is submitted, this JSON data will then be assigned to the
attachment attribute instead of the raw file. See [this walkthrough][direct S3
upload walkthrough] for adding dynamic direct S3 uploads from scratch, as well
as the [Roda][roda demo] / [Rails][rails demo] demo app for a complete example
of multiple direct S3 uploads.

If you're dealing with larger files, you may want to make the uploads resumable
by using Uppy's [AWS S3][uppy aws-s3-multipart] plugin in multipart mode, with
the [uppy-s3_multipart] gem on the backend. The setup is similar, just using
`Shrine.uppy_s3_multipart` in place of `Shrine.presign_endpoint`. Instructions
can be found in the [gem docs][uppy-s3_multipart shrine].

## Strategy B (static)

* Basic user experience
* Only for single uploads
* No JavaScript needed

An alternative to the previous strategy is to generate an S3 upload form on
page render. The user can then select a file and submit it directly to S3. To
generate the form you can use [`Shrine::Storage::S3#presign`], which returns the
URL and form fields that should be used for the upload.

```rb
presign_data = Shrine.storages[:cache].presign(
  SecureRandom.hex,
  success_action_redirect: new_album_url
)

form action: presign_data[:url], method: "post", enctype: "multipart/form-data" do |f|
  presign_data[:fields].each do |name, value|
    f.input :hidden, name: name, value: value
  end
  f.input :file, name: "file"
  f.button "Submit"
end
```

Note the additional `:success_action_redirect` option which tells S3 where to
redirect to after the file has been uploaded. If you're using the Rails form
builder to generate this form, you might need to also tell S3 to ignore the
additional `utf8` and `authenticity_token` fields that Rails generates:

```rb
presign_data = Shrine.storages[:cache].presign(
  SecureRandom.hex,
  allow_any: ["utf8", "authenticity_token"],
  success_action_redirect: new_album_url
)

# ...
```

Let's assume we specified the redirect URL to be a page which renders the form
for a new record. S3 will include some information about the upload in form of
GET parameters in the URL, out of which we only need the `key` parameter:

```rb
cached_file = {
  storage: "cache",
  id: params["key"][/^cache\/(.+)/, 1], # we subtract the storage prefix
  metadata: {},
}

form @album, action: "/albums" do |f|
  f.input :image, type: :hidden, value: cached_file.to_json
  f.button "Save"
end
```

## Shrine metadata

When attaching a file that was uploaded directly to S3, by default Shrine will
not extract metadata from the file, instead it will simply copy over any
metadata assigned on the client side. This is because extracting metadata
requires retrieving file content, which means additional HTTP requests.

See [this section][metadata direct uploads] for instructions on how to opt in.

## Clearing cache

Directly uploaded files won't automatically be deleted from your temporary
storage, so you'll want to periodically clear them. One way to do that is
by setting up a recurring script which calls `Shrine::Storage::S3#clear!`:

```rb
s3 = Shrine.storages[:cache]
s3.clear! { |object| object.last_modified < Time.now - 7*24*60*60 } # delete files older than 1 week
```

Alternatively you can add a bucket lifecycle rule to do this for you. This can
be done either from the [AWS Console][lifecycle Console] or via an [API
call][lifecycle API]:

```rb
require "aws-sdk-s3"

client = Aws::S3::Client.new(
  access_key_id:     "<YOUR KEY>",
  secret_access_key: "<YOUR SECRET>",
  region:            "<REGION>",
)

client.put_bucket_lifecycle_configuration(
  bucket: "<YOUR BUCKET>",
  lifecycle_configuration: {
    rules: [{
      expiration: { days: 7 },
      filter: { prefix: "cache/" },
      id: "cache-clear",
      status: "Enabled"
    }]
  }
)
```

## Checksums

You can have AWS S3 verify the integrity of the uploaded data by including a
checksum generated on the client side in the upload request. For that we'll
need to include the checksum in the presign request, e.g. via a `checksum` query
parameter. The `:content_md5` parameter is not supported in POST presigns, so
for this we'll need to switch to PUT.

```rb
Shrine.plugin :presign_endpoint, presign_options: -> (request) do
  {
    method: :put,
    content_md5: request.params["checksum"],
  }
end
```

See [this walkthrough][checksum walkthrough] for a complete JavaScript
implementation of checksums.

Note that PUT presigns don't support the `:content_length_range` option, but
they support `:content_length` instead. So, if you want to limit the upload
size during direct uploads, you can pass an additional `size` query parameter
to the presign request on the client side, and require it when generating
presign options:

```rb
Shrine.plugin :presign_endpoint, presign_options: -> (request) do
  {
    method: :put,
    content_length: request.params.fetch("size"),
    content_md5: request.params["checksum"],
  }
end
```

## Testing

To avoid network requests in your test and development environment, you can run
an S3-compatible server such as MinIO locally. See how to set it up in the
[Testing][minio setup] guide.

[`Shrine::Storage::S3#presign`]: https://shrinerb.com/rdoc/Shrine/Storage/S3.html#method-i-presign
[direct S3 upload walkthrough]: https://github.com/shrinerb/shrine/wiki/Adding-Direct-S3-Uploads
[checksum walkthrough]: https://github.com/shrinerb/shrine/wiki/Using-Checksums-in-Direct-Uploads
[roda demo]: https://github.com/shrinerb/shrine/tree/master/demo
[rails demo]: https://github.com/erikdahlstrand/shrine-rails-example
[Uppy]: https://uppy.io
[uppy aws-s3]: https://uppy.io/docs/aws-s3/
[uppy aws-s3-multipart]: https://uppy.io/docs/aws-s3/#shouldusemultipartfile
[uppy-s3_multipart]: https://github.com/janko/uppy-s3_multipart
[uppy-s3_multipart shrine]: https://github.com/janko/uppy-s3_multipart#shrine
[CORS guide]: https://docs.aws.amazon.com/AmazonS3/latest/userguide/cors.html
[lifecycle Console]: https://docs.aws.amazon.com/AmazonS3/latest/userguide/how-to-set-lifecycle-configuration-intro.html
[lifecycle API]: https://docs.aws.amazon.com/sdk-for-ruby/v3/api/Aws/S3/Client.html#put_bucket_lifecycle_configuration-instance_method
[minio setup]: https://shrinerb.com/docs/testing#minio
[metadata direct uploads]: https://shrinerb.com/docs/metadata#direct-uploads
[content_disposition]: https://github.com/shrinerb/content_disposition
