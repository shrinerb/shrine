# frozen_string_literal: true

class Shrine
  module Plugins
    # Documentation can be found on https://shrinerb.com/docs/plugins/remove_invalid
    module RemoveInvalid
      def self.load_dependencies(uploader)
        uploader.plugin :validation
      end

      module AttacherMethods
        def validate(**)
          super
        ensure
          deassign if errors.any?
        end

        # Remembers files uploaded by this attacher, so that only those are
        # deleted when invalid.
        def upload(...)
          uploaded_file = super
          (@remove_invalid_uploaded ||= []) << uploaded_file
          uploaded_file
        end

        private

        def deassign
          # Only delete files that this attacher uploaded. Cached files
          # assigned from data (e.g. form submissions) could belong to other
          # users, so we only deassign them.
          destroy if remove_invalid_uploaded?(file)

          if changed?
            load_data @previous.data
            @previous = nil
          else
            load_data nil
          end

          # `load_data` bypasses `Attacher#set`, so when the model plugin is
          # loaded the record attribute needs to be synced manually.
          write if respond_to?(:write)
        end

        def remove_invalid_uploaded?(file)
          @remove_invalid_uploaded&.include?(file)
        end
      end
    end

    register_plugin(:remove_invalid, RemoveInvalid)
  end
end
