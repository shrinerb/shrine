require "test_helper"
require "shrine/plugins/download_endpoint"
require "rack/test"
require "uri"
require "down/chunked_io"
require "base64"

describe Shrine::Plugins::DownloadEndpoint do
  def app
    Rack::Test::Session.new(Rack::Lint.new(endpoint))
  end

  def endpoint
    @shrine.download_endpoint
  end

  before do
    @uploader = uploader { plugin :download_endpoint, secret_key: "secret" }
    @shrine = @uploader.class
    @uploaded_file = @uploader.upload(fakeio)
  end

  it "returns a file response" do
    io = fakeio("a" * 16*1024 + "b" * 16*1024 + "c" * 4*1024, content_type: "text/plain", filename: "content.txt")
    @uploaded_file = @uploader.upload(io)
    response = app.get(@uploaded_file.download_url)
    assert_equal 200, response.status
    assert_equal @uploaded_file.read, response.body
    assert_equal @uploaded_file.size.to_s, response.headers["Content-Length"]
    assert_equal @uploaded_file.mime_type, response.headers["Content-Type"]
    assert_equal ContentDisposition.inline(@uploaded_file.original_filename), response.headers["Content-Disposition"]
  end

  it "requires :secret_key for generating URLs" do
    @uploader = uploader { plugin :download_endpoint }
    @uploaded_file = @uploader.upload(fakeio)
    error = assert_raises(Shrine::Error) { @uploaded_file.download_url }
    assert_equal "download_endpoint plugin requires :secret_key option", error.message
  end

  it "requires :secret_key for creating the endpoint" do
    @shrine = uploader { plugin :download_endpoint }.class
    error = assert_raises(Shrine::Error) { @shrine.download_endpoint }
    assert_equal "download_endpoint plugin requires :secret_key option", error.message
  end

  it "accepts :secret_key as ad-hoc option for the endpoint" do
    @shrine = uploader { plugin :download_endpoint }.class
    @shrine.download_endpoint(secret_key: "secret")
  end

  it "returns 403 on missing signature" do
    uri = URI(@uploaded_file.download_url)
    response = app.get(uri.path)
    assert_equal 403,                        response.status
    assert_equal "Signature does not match", response.body
  end

  it "returns 403 on invalid signature" do
    uri = URI(@uploaded_file.download_url)
    response = app.get("#{uri.path}?signature=foo")
    assert_equal 403, response.status

    response = app.get("#{uri.path}?signature[]=foo")
    assert_equal 403, response.status
  end

  it "returns 403 on forged serialized file" do
    @shrine.storages[:other_store] = Shrine::Storage::Memory.new
    @shrine.storages[:other_store].upload(fakeio("private"), "private.txt")

    query = URI(@uploaded_file.download_url).query
    serialized = Base64.urlsafe_encode64(JSON.generate("id" => "private.txt", "storage" => "other_store", "metadata" => { "mime_type" => "text/html" }))

    response = app.get("/#{serialized}?#{query}")
    assert_equal 403, response.status
  end

  it "returns 403 on tampered expiration" do
    uri = URI(@uploaded_file.download_url(expires_in: 1000))
    query = URI.decode_www_form(uri.query).to_h
    query["expires_at"] = (query["expires_at"].to_i + 1000).to_s

    response = app.get("#{uri.path}?#{URI.encode_www_form(query)}")
    assert_equal 403, response.status
  end

  it "signs URLs without expiration" do
    uri = URI(@uploaded_file.download_url)
    query = URI.decode_www_form(uri.query).to_h
    assert_equal ["signature"], query.keys

    response = app.get(@uploaded_file.download_url)
    assert_equal 200, response.status
  end

  it "uses :expires_in plugin option as default" do
    @shrine.plugin :download_endpoint, expires_in: 1000
    uri = URI(@uploaded_file.download_url)
    query = URI.decode_www_form(uri.query).to_h
    assert_in_delta Time.now.to_i + 1000, query["expires_at"].to_i, 5
  end

  it "returns X-Content-Type-Options header" do
    response = app.get(@uploaded_file.download_url)
    assert_equal "nosniff", response.headers["X-Content-Type-Options"]
  end

  it "returns a file response with expiring url" do
    @uploader = uploader { plugin :download_endpoint, secret_key: SecureRandom.hex(64) }
    @shrine = @uploader.class
    io = fakeio("a" * 16*1024 + "b" * 16*1024 + "c" * 4*1024, content_type: "text/plain", filename: "content.txt")
    @uploaded_file = @uploader.upload(io)
    response = app.get(@uploaded_file.download_url(expires_in: 1000))

    assert_equal 200, response.status
    assert_equal @uploaded_file.read, response.body
    assert_equal @uploaded_file.size.to_s, response.headers["Content-Length"]
    assert_equal @uploaded_file.mime_type, response.headers["Content-Type"]
    assert_equal ContentDisposition.inline(@uploaded_file.original_filename), response.headers["Content-Disposition"]
  end

  it "does not return a file if expired" do
    @uploader = uploader { plugin :download_endpoint, secret_key: SecureRandom.hex(64) }
    @shrine = @uploader.class
    io = fakeio("a" * 16*1024 + "b" * 16*1024 + "c" * 4*1024, content_type: "text/plain", filename: "content.txt")
    @uploaded_file = @uploader.upload(io)
    response = app.get(@uploaded_file.download_url(expires_in: -1))

    assert_equal 400, response.status
  end

  it "applies :download_options hash" do
    @shrine.plugin :download_endpoint, download_options: { foo: "bar" }
    @uploaded_file.storage.expects(:open).with(@uploaded_file.id, foo: "bar").returns(StringIO.new("options"))
    response = app.get(@uploaded_file.download_url)
    assert_equal "options", response.body
  end

  it "applies :download_options proc" do
    @shrine.plugin :download_endpoint, download_options: -> (uploaded_file, request) { { foo: "bar" } }
    @uploaded_file.storage.expects(:open).with(@uploaded_file.id, foo: "bar").returns(StringIO.new("options"))
    response = app.get(@uploaded_file.download_url)
    assert_equal "options", response.body
  end

  it "omits Content-Length when file size is unknown" do
    @uploaded_file = @shrine.uploaded_file(id: @uploaded_file.id, storage: @uploaded_file.storage_key, metadata: {})
    io = Down::ChunkedIO.new(chunks: ["con", "tent"].each, rewindable: false)
    @uploaded_file.storage.expects(:open).returns(io)
    status, headers, body = endpoint.call(Rack::MockRequest.env_for(@uploaded_file.download_url))
    assert_equal 200, status
    refute headers.key?("Content-Length")
    assert_equal ["con", "tent"], body.each.to_a
  end

  it "applies :disposition to response" do
    @shrine.plugin :download_endpoint, disposition: "attachment"
    response = app.get(@uploaded_file.download_url)
    assert_equal ContentDisposition.attachment(@uploaded_file.id), response.headers["Content-Disposition"]
  end

  it "returns Cache-Control" do
    response = app.get(@uploaded_file.download_url)
    assert_equal "max-age=31536000", response.headers["Cache-Control"]
  end

  it "accepts :redirect with true" do
    @shrine.plugin :download_endpoint, redirect: true
    response = app.get(@uploaded_file.download_url)
    assert_equal 302, response.status
    assert_match %r{^memory://\w+$}, response.headers["Location"]
  end

  it "accepts :redirect with proc" do
    @shrine.plugin :download_endpoint, redirect: -> (uploaded_file, request) { "/foo" }
    response = app.get(@uploaded_file.download_url)
    assert_equal 302, response.status
    assert_equal "/foo", response.headers["Location"]
  end

  it "returns Accept-Ranges" do
    response = app.get(@uploaded_file.download_url)
    assert_equal "bytes", response.headers["Accept-Ranges"]
  end

  it "supports ranged requests" do
    @uploaded_file = @uploader.upload(fakeio("content"))
    response = app.get(@uploaded_file.download_url, nil, { "HTTP_RANGE" => "bytes=2-4" })
    assert_equal 206,           response.status
    assert_equal "bytes 2-4/7", response.headers["Content-Range"]
    assert_equal "3",           response.headers["Content-Length"]
    assert_equal "nte",         response.body
  end

  it "returns ETag" do
    response = app.get(@uploaded_file.download_url)
    assert_instance_of String,    response.headers["ETag"]
    assert_match(/^W\/"\w{32}"$/, response.headers["ETag"])
  end

  it "returns 404 for nonexisting file" do
    @uploaded_file.delete
    response = app.get(@uploaded_file.download_url)
    assert_equal 404,              response.status
    assert_equal "File Not Found", response.body
    assert_equal "text/plain",     response.content_type
  end

  it "returns 404 for nonexisting storage" do
    url = @uploaded_file.download_url
    @shrine.storages.delete(@uploaded_file.storage_key)
    response = app.get(url)
    assert_equal 404,              response.status
    assert_equal "File Not Found", response.body
    assert_equal "text/plain",     response.content_type
  end

  it "adds :host to the URL" do
    @shrine.plugin :download_endpoint, host: "http://example.com"
    assert_match %r{http://example\.com/\S+}, @uploaded_file.download_url
  end

  it "adds :prefix to the URL" do
    @shrine.plugin :download_endpoint, prefix: "attachments"
    assert_match %r{/attachments/\S+}, @uploaded_file.download_url
  end

  it "adds :host and :prefix to the URL" do
    @shrine.plugin :download_endpoint, host: "http://example.com", prefix: "attachments"
    assert_match %r{http://example\.com/attachments/\S+}, @uploaded_file.download_url
  end

  it "allows specifying :host per URL" do
    @shrine.plugin :download_endpoint, host: "http://foo.com"
    assert_match %r{http://bar\.com/\S+}, @uploaded_file.download_url(host: "http://bar.com")
  end

  it "accepts ad-hoc options" do
    app = Rack::Test::Session.new(@shrine.download_endpoint(disposition: "attachment"))
    response = app.get(@uploaded_file.download_url)
    assert_match(/^attachment; /, response.headers["Content-Disposition"])
  end

  it "returns same URL regardless of metadata order" do
    @uploaded_file.data["metadata"] = { "filename" => "a", "mime_type" => "b", "size" => "c" }
    url1 = @uploaded_file.url
    @uploaded_file.data["metadata"] = { "mime_type" => "b", "size" => "c", "filename" => "a" }
    url2 = @uploaded_file.url
    assert_equal url1, url2
  end
  it "returns same download_url regardless of metadata order" do
    @uploaded_file.data["metadata"] = { "filename" => "a", "mime_type" => "b", "size" => "c" }
    url1 = @uploaded_file.download_url
    @uploaded_file.data["metadata"] = { "mime_type" => "b", "size" => "c", "filename" => "a" }
    url2 = @uploaded_file.download_url
    assert_equal url1, url2
  end

  it "returns signature and expires_at when configured" do
    secret = "A" * 64
    @uploader = uploader { plugin :download_endpoint, secret_key: secret }
    @shrine = @uploader.class
    @uploaded_file = @uploader.upload(fakeio)

    url = @uploaded_file.download_url(expires_in: 1000)

    uri = URI.parse(url)
    path = uri.path.split("/").last
    query = URI.decode_www_form(uri.query).to_h
    signature, expires_at = query.values_at("signature", "expires_at")

    calculated_signature = OpenSSL::HMAC.digest(
      OpenSSL::Digest::SHA256.new,
      secret,
      "#{path}--#{expires_at}"
    )
    assert_equal Base64.urlsafe_decode64(signature), calculated_signature
  end

  it "returns 403 on invalid serialized file" do
    response = app.get("/dontwork")
    assert_equal 403, response.status
    assert_equal "Signature does not match", response.body

    response = app.get("/dont%20work")
    assert_equal 403, response.status
    assert_equal "Signature does not match", response.body
  end

  describe "Shrine.download_response" do
    it "works in the main app" do
      @shrine.plugin :download_endpoint, prefix: "attachments"

      download_uri = URI.parse(@uploaded_file.download_url)

      env = {
        "REQUEST_METHOD" => "GET",
        "SCRIPT_NAME"    => "",
        "PATH_INFO"      => download_uri.path,
        "QUERY_STRING"   => download_uri.query,
        "rack.input"     => StringIO.new,
      }

      status, headers, body = @shrine.download_response(env)

      assert_equal 200,                      status
      assert_equal @uploaded_file.size.to_s, headers["Content-Length"]
      assert_equal @uploaded_file.read,      body.enum_for(:each).to_a.join

      assert_equal "",                env["SCRIPT_NAME"]
      assert_equal download_uri.path, env["PATH_INFO"]
    end

    it "works in a mounted app" do
      @shrine.plugin :download_endpoint, prefix: "attachments"

      download_uri = URI.parse(@uploaded_file.download_url)

      env = {
        "REQUEST_METHOD" => "GET",
        "SCRIPT_NAME"    => "/foo",
        "PATH_INFO"      => download_uri.path,
        "QUERY_STRING"   => download_uri.query,
        "rack.input"     => StringIO.new,
      }

      status, _headers, _body = @shrine.download_response(env)

      assert_equal 200,    status
      assert_equal "/foo", env["SCRIPT_NAME"]
    end

    it "accepts additional options" do
      @shrine.plugin :download_endpoint, prefix: "attachments"

      download_uri = URI.parse(@uploaded_file.download_url)

      env = {
        "REQUEST_METHOD" => "GET",
        "SCRIPT_NAME"    => "",
        "PATH_INFO"      => download_uri.path,
        "QUERY_STRING"   => download_uri.query,
        "rack.input"     => StringIO.new,
      }

      status, headers, _body = @shrine.download_response(env, disposition: "attachment")

      assert_equal 200,             status
      assert_match(/^attachment; /, headers["Content-Disposition"])
    end

    it "fails when request path doesn't start with prefix" do
      @shrine.plugin :download_endpoint, prefix: "attachments"

      download_uri = URI.parse(@uploaded_file.download_url)

      env = {
        "REQUEST_METHOD" => "GET",
        "SCRIPT_NAME"    => "",
        "PATH_INFO"      => download_uri.path.sub(/^\/attachments/, ""),
        "QUERY_STRING"   => download_uri.query,
        "rack.input"     => StringIO.new,
      }

      assert_raises(Shrine::Error) do
        @shrine.download_response(env)
      end
    end
  end

  it "defines #inspect and #to_s" do
    assert_equal "#<#{@shrine}::DownloadEndpoint>", endpoint.inspect
    assert_equal "#<#{@shrine}::DownloadEndpoint>", endpoint.to_s
  end
end
