# frozen_string_literal: true

require "fileutils"
require "pathname"

class Shrine
  module Storage
    class FileSystem
      attr_reader :directory, :prefix, :permissions, :directory_permissions

      # Initializes a storage for uploading to the filesystem.
      #
      # :prefix
      # :  The directory relative to `directory` to which files will be stored,
      #    and it is included in the URL.
      #
      # :permissions
      # :  The UNIX permissions applied to created files. Can be set to `nil`,
      #    in which case the default permissions will be applied. Defaults to
      #    `0644`.
      #
      # :directory_permissions
      # :  The UNIX permissions applied to created directories. Can be set to
      #    `nil`, in which case the default permissions will be applied. Defaults
      #    to `0755`.
      #
      # :clean
      # :  By default empty folders inside the directory are automatically
      #    deleted, but if it happens that it causes too much load on the
      #    filesystem, you can set this option to `false`.
      def initialize(directory, prefix: nil, clean: true, permissions: 0644, directory_permissions: 0755)
        if prefix
          @prefix = Pathname(relative(prefix))
          @directory = Pathname(directory).join(@prefix).expand_path
        else
          @directory = Pathname(directory).expand_path
        end

        @permissions = permissions
        @directory_permissions = directory_permissions
        @clean = clean

        unless @directory.exist?
          @directory.mkpath
          @directory.chmod(directory_permissions) if directory_permissions
        end
      end

      # Copies the file into the given location.
      def upload(io, id, move: false, **)
        if move && movable?(io)
          move(io, path!(id))
        else
          IO.copy_stream(io, path!(id))
        end

        path(id).chmod(permissions) if permissions
      end

      # Opens the file on the given location in read mode. Accepts additional
      # `File.open` arguments.
      def open(id, **)
        path(id).open(binmode: true, **)
      rescue Errno::ENOENT
        raise Shrine::FileNotFound, "file #{id.inspect} not found on storage"
      end

      # Returns true if the file exists on the filesystem.
      def exists?(id)
        path(id).exist?
      end

      # If #prefix is not present, returns a path composed of #directory and
      # the given `id`. If #prefix is present, it excludes the #directory part
      # from the returned path (e.g. #directory can be set to "public" folder).
      # Both cases accept a `:host` value which will be prefixed to the
      # generated path.
      def url(id, host: nil, **)
        path = (prefix ? relative_path(id) : path(id)).to_s
        host ? host + path : path
      end

      # Delets the file, and by default deletes the containing directory if
      # it's empty.
      def delete(id)
        path = path(id)
        raise Shrine::Error, "cannot delete #{id.inspect}, it's a directory" if path.directory?

        path.delete
        clean(path) if clean?
      rescue Errno::ENOENT
      end

      # Deletes the specified directory on the filesystem.
      #
      #    file_system.delete_prefixed("somekey/derivatives/")
      def delete_prefixed(delete_prefix)
        FileUtils.rm_rf path(delete_prefix)
      end

      # Deletes all files from the #directory. If a block is passed in, deletes
      # only the files for which the block evaluates to true.
      #
      #     file_system.clear! # deletes all files and subdirectories in the storage directory
      #     file_system.clear! { |path| path.mtime < Time.now - 7*24*60*60 } # deletes only files older than 1 week
      def clear!(&condition)
        if condition
          list_files(directory) do |path|
            next unless condition.call(path)
            path.delete
            clean(path) if clean?
          end
        else
          directory.children.each(&:rmtree)
        end
      end

      # Returns the full path to the file. Raises Shrine::Error if the id would
      # resolve to a location outside of the storage #directory (e.g. an id
      # containing `../` path traversal sequences in attacker-controlled data),
      # or to the storage #directory itself (e.g. an id of `""` or `"."`).
      def path(id)
        path = directory.join(id.gsub("/", File::SEPARATOR))
        expanded = path.expand_path

        unless expanded.to_s.start_with?("#{directory}#{File::SEPARATOR}")
          raise Shrine::Error, "path #{id.inspect} doesn't resolve to a location inside the storage directory"
        end

        path
      end

      protected

      # Cleans all empty subdirectories up the hierarchy.
      def clean(path)
        path.dirname.ascend do |pathname|
          break unless pathname.to_s.start_with?("#{directory}#{File::SEPARATOR}")

          if Dir.empty?(pathname)
            pathname.rmdir
          else
            break
          end
        end
      end

      def clean?
        @clean
      end

      private

      # Moves the file to the given location. This gets called by the `moving`
      # plugin.
      def move(io, path)
        if io.respond_to?(:path)
          FileUtils.mv io.path, path
        else
          source = io.storage.path(io.id)
          raise Shrine::Error, "cannot move #{io.id.inspect}, it's not a file" unless source.file?

          FileUtils.mv source, path
          io.storage.clean(source) if io.storage.clean?
        end
      end

      # Returns true if the file is a `File` or a UploadedFile uploaded by the
      # FileSystem storage. Unlinked tempfiles don't have a path to move.
      def movable?(io)
        (io.respond_to?(:path) && io.path) ||
          (io.is_a?(UploadedFile) && io.storage.is_a?(Storage::FileSystem))
      end

      # Creates all intermediate directories for that location.
      def path!(id)
        path = path(id)
        FileUtils.mkdir_p(path.dirname, mode: directory_permissions)
        path
      end

      def relative_path(id)
        "/" + prefix.join(id.gsub("/", File::SEPARATOR)).to_s
      end

      def relative(path)
        path.sub(%r{^/}, "")
      end

      def list_files(directory)
        Pathname("#{directory}/") # add trailing slash to make it work with symlinks
          .find
          .each { |path| yield path if path.file? }
      end
    end
  end
end
