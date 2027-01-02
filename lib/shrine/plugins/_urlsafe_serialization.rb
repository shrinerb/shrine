# frozen_string_literal: true

require "json"

class Shrine
  module Plugins
    # This is an internal plugin used by download_endpoint and
    # derivation_endpoint plugins.
    module UrlsafeSerialization
      module ClassMethods
        def urlsafe_serialize(hash)
          urlsafe_serializer.encode(hash)
        end

        def urlsafe_deserialize(string)
          urlsafe_serializer.decode(string)
        end

        def urlsafe_serializer
          Serializer.new
        end
      end

      module FileMethods
        def urlsafe_dump(**)
          self.class.urlsafe_dump(self, **)
        end

        def urlsafe_data(metadata: [])
          data = self.data.dup

          if metadata.any?
            # order metadata in the specified order
            data["metadata"] = metadata
              .map { |name| [name, self.metadata[name]] }
              .to_h
          else
            # save precious characters
            data.delete("metadata")
          end

          data
        end
      end

      module FileClassMethods
        def urlsafe_dump(file, **)
          data = file.urlsafe_data(**)

          shrine_class.urlsafe_serialize(data)
        end

        def urlsafe_load(string)
          data = shrine_class.urlsafe_deserialize(string)

          new(data)
        end
      end

      class Serializer
        def encode(data)
          base64_encode(json_encode(data))
        end

        def decode(data)
          json_decode(base64_decode(data))
        end

        private

        def json_encode(data)
          JSON.generate(data)
        end

        def base64_encode(data)
          [data].pack("m0").tr("+/", "-_").delete("=")
        end

        def base64_decode(data)
          data = data.tr("-_", "+/")
          data = data.ljust((data.length + 3) & ~3, "=") unless data.end_with?("=") # add padding
          data.unpack1("m0")
        end

        def json_decode(data)
          JSON.parse(data)
        end
      end
    end

    register_plugin(:_urlsafe_serialization, UrlsafeSerialization)
  end
end
