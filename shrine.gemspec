require File.expand_path("../lib/shrine/version", __FILE__)

Gem::Specification.new do |gem|
  gem.name         = "shrine"
  gem.version      = Shrine.version

  gem.required_ruby_version = ">= 3.3"

  gem.summary      = "Toolkit for file attachments in Ruby applications"
  gem.description  = <<-END
Shrine is a toolkit for file attachments in Ruby applications. It supports
uploading, downloading, processing and deleting IO objects, backed by various
storage engines. It uses efficient streaming for low memory usage.

Shrine comes with a high-level interface for attaching uploaded files to
database records, saving their location and metadata to a database column, and
tying them to record's lifecycle. It natively supports background jobs and
direct uploads for fully asynchronous user experience.
  END

  gem.homepage     = "https://shrinerb.com"
  gem.authors      = ["Janko Marohnić"]
  gem.email        = ["janko.marohnic@gmail.com"]
  gem.license      = "MIT"
  gem.metadata     = {
    "bug_tracker_uri"   => "https://github.com/shrinerb/shrine/issues",
    "changelog_uri"     => "https://github.com/shrinerb/shrine/blob/master/CHANGELOG.md",
    "documentation_uri" => "https://shrinerb.com",
    "mailing_list_uri"  => "https://github.com/shrinerb/shrine/discussions",
    "source_code_uri"   => "https://github.com/shrinerb/shrine",
  }

  gem.files        = Dir["README.md", "LICENSE.txt", "CHANGELOG.md", "lib/**/*.rb", "shrine.gemspec", "doc/**/*.md"]
  gem.require_path = "lib"

  gem.add_dependency "down", ">= 6.1.2", "< 7"
  gem.add_dependency "content_disposition", "~> 1.0"
  gem.add_dependency "logger", "~> 1.0"

  gem.add_development_dependency "rdoc", "~> 8.0" unless RUBY_ENGINE == "jruby"

  # general testing helpers
  gem.add_development_dependency "rake", ">= 11.1"
  gem.add_development_dependency "minitest", "~> 6.0"
  gem.add_development_dependency "mocha", "~> 4.0"
  gem.add_development_dependency "warning", "~> 1.5"

  # for endpoint plugins
  gem.add_development_dependency "rack", ">= 2", "< 4"
  gem.add_development_dependency "http-form_data", "~> 2.2"
  gem.add_development_dependency "rack-test", "~> 2.1"

  # for determine_mime_type plugin
  gem.add_development_dependency "mimemagic", ">= 0.3.2"
  gem.add_development_dependency "marcel"

  # for determine_mime_type and infer_extension plugins
  gem.add_development_dependency "mime-types"
  gem.add_development_dependency "mini_mime", "~> 1.0"

  # for store_dimensions plugin
  gem.add_development_dependency "fastimage"
  gem.add_development_dependency "mini_magick", "~> 5.0" unless ENV["CI"]
  gem.add_development_dependency "ruby-vips", "~> 2.0" unless ENV["CI"]

  # for S3 storage
  gem.add_development_dependency "aws-sdk-s3", "~> 1.69"
  gem.add_development_dependency "aws-sdk-core", "~> 3.23"
  gem.add_development_dependency "rexml"

  # for instrumentation plugin
  gem.add_development_dependency "dry-monitor"

  # for remote_url plugin
  gem.add_development_dependency "http"
  gem.add_development_dependency "httpx"
  gem.add_development_dependency "activesupport", RUBY_ENGINE == "jruby" ? "~> 8.0.0" : "~> 8.1"

  # for ORM plugins
  gem.add_development_dependency "sequel"
  gem.add_development_dependency "activerecord", RUBY_ENGINE == "jruby" ? "~> 8.0.0" : "~> 8.1"
  gem.add_development_dependency "sqlite3", "~> 2.1" unless RUBY_ENGINE == "jruby"
end
