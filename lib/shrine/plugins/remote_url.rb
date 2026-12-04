# frozen_string_literal: true

require "down"

class Shrine
  module Plugins
    # Documentation can be found on https://shrinerb.com/docs/plugins/remote_url
    module RemoteUrl
      class DownloadError < Error; end

      LOG_SUBSCRIBER = -> (event) do
        Shrine.logger.info "Remote URL (#{event.duration}ms) – #{{
          remote_url:       event[:remote_url],
          download_options: event[:download_options],
          uploader:         event[:uploader],
        }.inspect}"
      end

      DOWNLOADER = -> (url, **options) { Down.download(url, **options) }

      # Down backends that can be passed to the :downloader option.
      BACKENDS = { net_http: :NetHttp, http: :Http, httpx: :Httpx }

      def self.load_dependencies(uploader, **)
        uploader.plugin :validation
      end

      def self.configure(uploader, log_subscriber: LOG_SUBSCRIBER, **opts)
        uploader.opts[:remote_url] ||= { downloader: :net_http, allow_private: false }
        uploader.opts[:remote_url].merge!(opts)

        unless uploader.opts[:remote_url].key?(:max_size)
          fail Error, "The :max_size option is required for remote_url plugin"
        end

        downloader = uploader.opts[:remote_url][:downloader]

        if downloader.is_a?(Symbol)
          unless BACKENDS.key?(downloader)
            fail Error, "unknown :downloader #{downloader.inspect} for remote_url plugin, supported values are: #{BACKENDS.keys.map(&:inspect).join(", ")}"
          end

          require "down/#{downloader}"
        end

        # instrumentation plugin integration
        uploader.subscribe(:remote_url, &log_subscriber) if uploader.respond_to?(:subscribe)
      end

      module AttachmentMethods
        def define_model_methods(name)
          super if defined?(super)

          define_method :"#{name}_remote_url=" do |url|
            send(:"#{name}_attacher").remote_url = url
          end

          define_method :"#{name}_remote_url" do
            send(:"#{name}_attacher").remote_url
          end
        end
      end

      module ClassMethods
        # Downloads the file using the "down" gem or a custom downloader.
        # Checks the file size and terminates the download early if the file
        # is too big.
        def remote_url(url, **options)
          options = opts[:remote_url].slice(:max_size, :allow_private).merge(options)

          instrument_remote_url(url, options) do
            download_remote_url(url, options)
          end
        end

        private

        def download_remote_url(url, options)
          remote_url_downloader.call(url, **options)
        rescue Down::TooLarge
          fail DownloadError, "remote file too large"
        rescue Down::Error
          fail DownloadError, "remote file not found"
        rescue DownloadError
          fail # re-raise
        end

        # Returns the Down backend for symbol downloaders, otherwise the
        # custom downloader.
        def remote_url_downloader
          downloader = opts[:remote_url][:downloader]
          downloader = Down.const_get(BACKENDS.fetch(downloader)).method(:download) if downloader.is_a?(Symbol)
          downloader
        end

        # Sends a `remote_url.shrine` event for instrumentation plugin.
        def instrument_remote_url(url, options, &block)
          return yield unless respond_to?(:instrument)

          instrument(:remote_url, remote_url: url, download_options: options, &block)
        end
      end

      module AttacherMethods
        # Downloads the remote file and assigns it. If download failed, sets
        # the error message and assigns the url to an instance variable so that
        # it shows up in the form.
        def assign_remote_url(url, downloader: {}, **)
          return if url == "" || url.nil?

          downloaded_file = shrine_class.remote_url(url, **downloader)
          attach_cached(downloaded_file, **)
        rescue DownloadError => error
          errors.clear << remote_url_error_message(url, error)
          false
        end

        # Used by `<name>_data_uri=` attachment method.
        def remote_url=(url)
          assign_remote_url(url)
          @remote_url = url
        end

        # Used by `<name>_data_uri` attachment method.
        def remote_url
          @remote_url
        end

        private

        # Generates an error message for failed remote URL download.
        def remote_url_error_message(url, error)
          message = shrine_class.opts[:remote_url][:error_message]
          message = message.call(*[url, error].take(message.arity.abs)) if message.respond_to?(:call)
          message || "download failed: #{error.message}"
        end
      end
    end

    register_plugin(:remote_url, RemoteUrl)
  end
end
