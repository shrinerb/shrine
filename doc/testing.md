---
title: Testing with Shrine
---

import Tabs from '@theme/Tabs';
import TabItem from '@theme/TabItem';

This guide provides some useful tips for testing file attachments in your
application.

## Callbacks

Shrine promotes and deletes attached files in "after commit" callbacks. If your
tests are wrapped inside a database transaction that's rolled back at the end,
those callbacks might never get called, in which case files won't be promoted to
permanent storage:

```rb
it "can attach images" do
  photo = Photo.create(image: file)
  photo.image.storage_key #=> :cache (we expected it to be promoted to permanent storage)
end
```

This doesn't affect Rails' built-in transactional tests
(`use_transactional_tests`), as there Active Record still triggers commit
callbacks. But if you're using Sequel, or the transaction strategy of
[DatabaseCleaner], you'll need to use truncation or deletion for these tests
instead.

## Storage

If your tests run in a single process, you can switch to
[`Shrine::Storage::Memory`][memory], which is fast and doesn't require you to
clean up any files between tests.

```rb
require "shrine/storage/memory"

Shrine.storages = {
  cache: Shrine::Storage::Memory.new,
  store: Shrine::Storage::Memory.new,
}
```

If you're using AWS S3 storage and want to keep S3 functionality such as direct
uploads, you can run an S3-compatible server locally (explained below).
Alternatively, you can [stub aws-sdk-s3 requests][aws-sdk-ruby stubs].

### MinIO

In test and development environments you can use [MinIO], or any other server
with an S3-compatible API, in place of AWS S3. (Note that the open source version
of MinIO is no longer maintained.)

Once you've started the server and created a bucket, configure
`Shrine::Storage::S3` to use it:

```rb
Shrine::Storage::S3.new(
  access_key_id:     "<ACCESS KEY>",
  secret_access_key: "<SECRET KEY>",
  endpoint:          "http://localhost:9000", # URL of the server
  bucket:            "<BUCKET>",
  region:            "us-east-1",
  force_path_style:  true,
)
```

The `:endpoint` option will make aws-sdk-s3 point all URLs to your server, and
`:force_path_style` tells it not to use subdomains for buckets.

## Test data

To keep tests fast, it's good to avoid file processing and metadata extraction
when setting up test records. You can create a helper method that generates
attached file data, and use that with your factories/fixtures.

```rb
module TestData
  module_function

  def image_data
    attacher = Shrine::Attacher.new
    attacher.set(uploaded_image)

    # if you're processing derivatives
    attacher.set_derivatives(
      large:  uploaded_image,
      medium: uploaded_image,
      small:  uploaded_image,
    )

    attacher.column_data # or attacher.data in case of postgres jsonb column
  end

  def uploaded_image
    file = File.open("test/files/image.jpg", binmode: true)

    # for performance we skip metadata extraction and assign test metadata
    uploaded_file = Shrine.upload(file, :store, metadata: false)
    uploaded_file.metadata.merge!(
      "size"      => File.size(file.path),
      "mime_type" => "image/jpeg",
      "filename"  => "test.jpg",
    )

    uploaded_file
  end
end
```

<Tabs>
<TabItem value="factory_bot" label="FactoryBot">

```rb
factory :photo do
  image_data { TestData.image_data }
end
```

</TabItem>
<TabItem value="fixtures" label="Rails YAML fixtures">

```erb
photo:
  image_data: '<%= TestData.image_data %>'
```

</TabItem>
</Tabs>

## Unit tests

In unit tests you can assign plain `File` objects:

```rb
RSpec.describe ImageUploader do
  let(:image)       { photo.image }
  let(:derivatives) { photo.image_derivatives }
  let(:photo)       { Photo.create(image: File.open("test/files/image.png", "rb")) }

  it "extracts metadata" do
    expect(image.mime_type).to eq("image/png")
    expect(image.extension).to eq("png")
    expect(image.size).to be_instance_of(Integer)
    expect(image.width).to be_instance_of(Integer)
    expect(image.height).to be_instance_of(Integer)
  end

  it "generates derivatives" do
    expect(derivatives[:small]).to  be_kind_of(Shrine::UploadedFile)
    expect(derivatives[:medium]).to be_kind_of(Shrine::UploadedFile)
    expect(derivatives[:large]).to  be_kind_of(Shrine::UploadedFile)
  end
end
```

## Acceptance tests

Here is how you can submit files in acceptance tests:

<Tabs>
<TabItem value="capybara" label="Capybara">

```rb
attach_file("photo[image]", "test/files/image.jpg")
```

</TabItem>
<TabItem value="rack-test" label="rack-test">

```rb
post "/photos", photo: {
  image: Rack::Test::UploadedFile.new("test/files/image.jpg", "image/jpeg")
}
```

</TabItem>
</Tabs>

If you want to test submitting already cached files (e.g. from direct uploads),
you can upload the file to temporary storage and submit its data:

```rb
cached_file = Shrine.upload(file, :cache)

post "/photos", photo: { image: cached_file.to_json }
```

## Background jobs

If you're using background jobs with Shrine, you probably want to make them
synchronous in tests.

<Tabs>
<TabItem value="activejob" label="Active Job">

```rb
ActiveJob::Base.queue_adapter = :inline
```

</TabItem>
<TabItem value="sidekiq" label="Sidekiq">

```rb
Sidekiq.testing!(:inline)

# on older Sidekiq versions
require "sidekiq/testing"
Sidekiq::Testing.inline!
```

</TabItem>
<TabItem value="sucker_punch" label="SuckerPunch">

```rb
require "sucker_punch/testing/inline"
```

</TabItem>
</Tabs>

## Processing

If you're testing your attachment flow which includes processing [derivatives],
you might want to disable the processing for certain tests. You can do this by
temporarily overriding the processor:

```rb
module TestMode
  module_function

  def disable_processing(attacher_class, processor_name = :default)
    original_processor = attacher_class.derivatives_processor(processor_name)
    attacher_class.derivatives_processor(processor_name) { Hash.new }
    yield
  ensure
    attacher_class.derivatives_processor(processor_name, &original_processor)
  end
end
```
```rb
TestMode.disable_processing(ImageUploader::Attacher) do
  Photo.create(image: File.open("test/files/image.png", "rb"))
end
```

[DatabaseCleaner]: https://github.com/DatabaseCleaner/database_cleaner
[aws-sdk-ruby stubs]: https://docs.aws.amazon.com/sdk-for-ruby/v3/api/Aws/ClientStubs.html
[MinIO]: https://min.io/
[memory]: https://shrinerb.com/docs/storage/memory
[derivatives]: https://shrinerb.com/docs/plugins/derivatives
