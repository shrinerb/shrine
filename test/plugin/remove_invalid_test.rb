require "test_helper"
require "shrine/plugins/remove_invalid"

describe Shrine::Plugins::RemoveInvalid do
  before do
    @attacher = attacher { plugin :remove_invalid }
    @shrine   = @attacher.shrine_class
  end

  describe "Attacher" do
    describe "#validate" do
      it "deletes and removes invalid cached files" do
        @attacher.class.validate { errors << "error" }
        file = @attacher.attach_cached(fakeio)

        refute file.exists?
        assert_nil @attacher.file
      end

      it "deletes and removes invalid stored files" do
        @attacher.class.validate { errors << "error" }
        file = @attacher.attach(fakeio)

        refute file.exists?
        assert_nil @attacher.file
      end

      it "doesn't delete invalid cached files assigned from data" do
        cached_file = @attacher.upload(fakeio, :cache)
        @attacher.class.validate { errors << "error" }
        @attacher = @attacher.class.new
        @attacher.assign(cached_file.to_json)

        assert cached_file.exists?
        assert_nil @attacher.file
        refute @attacher.changed?
      end

      it "deletes invalid files uploaded by the attacher after assigning data" do
        cached_file = @attacher.upload(fakeio, :cache)
        @attacher = @attacher.class.new
        @attacher.assign(cached_file.to_json)
        @attacher.class.validate { errors << "error" }
        file = @attacher.assign(fakeio)

        refute file.exists?
        assert cached_file.exists?
        assert_equal cached_file, @attacher.file
      end

      it "assigns back the previous file" do
        previous_file = @attacher.attach(fakeio)
        @attacher.class.validate { errors << "error" }
        @attacher.attach(fakeio)

        assert_equal previous_file, @attacher.file
      end

      it "removes dirty state from attacher" do
        @attacher.class.validate { errors << "error" }
        @attacher.attach(fakeio)

        refute @attacher.changed?
      end

      it "doesn't deassign when validations have passed" do
        file = @attacher.attach(fakeio)

        assert_equal file, @attacher.file
        assert @attacher.file.exists?
        assert @attacher.changed?
      end

      it "passes options to the validation block" do
        validate_options = nil
        @attacher.class.validate { |**options| validate_options = options }
        @attacher.attach_cached(fakeio, validate: { foo: "bar" })

        assert_equal({ foo: "bar" }, validate_options)
      end

      describe "with derivatives plugin" do
        before do
          @shrine.plugin :derivatives
          @attacher = @shrine::Attacher.new
        end

        it "assigns back derivatives" do
          file        = @attacher.set @attacher.upload(fakeio)
          derivatives = @attacher.add_derivatives({ one: fakeio })

          @attacher.class.validate { errors << "error" }
          @attacher.assign(fakeio)

          assert_equal file,        @attacher.file
          assert_equal derivatives, @attacher.derivatives

          assert derivatives[:one].exists?
        end

        it "destroys derivatives" do
          file        = @attacher.set @attacher.upload(fakeio)
          derivatives = @attacher.add_derivatives({ one: fakeio })

          @attacher.class.validate { errors << "error" }
          @attacher.validate

          refute file.exists?
          refute derivatives[:one].exists?
        end

        it "deassigns dirty" do
          @attacher.attach(fakeio)
          @attacher.add_derivatives({ one: fakeio })

          @attacher.class.validate { errors << "error" }
          @attacher.validate

          assert_nil   @attacher.file
          assert_empty @attacher.derivatives
        end

        it "deassign clean" do
          @attacher.set(@attacher.upload(fakeio))
          @attacher.add_derivatives({ one: fakeio })

          @attacher.class.validate { errors << "error" }
          @attacher.validate

          assert_nil   @attacher.file
          assert_empty @attacher.derivatives
        end
      end

      describe "with versions plugin" do
        before do
          @shrine.plugin :versions
        end

        it "destroys versions" do
          @attacher.class.validate { errors << "error" }
          files = @attacher.attach({ thumb: fakeio })

          assert_nil @attacher.file
          refute files[:thumb].exists?
        end
      end

      describe "with model plugin" do
        before do
          @shrine.plugin :model
          @model_class = model_class(:file_data)
          @model_class.include @shrine::Attachment.new(:file)
        end

        it "clears the model attribute when the file is invalid" do
          @shrine::Attacher.validate { errors << "error" }
          model      = @model_class.new
          model.file = fakeio

          assert_nil model.file
          assert_nil model.file_data
        end

        it "restores previous data into the model attribute when dirty" do
          model      = @model_class.new
          model.file = fakeio
          previous_data = model.file_data

          @shrine::Attacher.validate { errors << "error" }
          model.file = fakeio

          assert_equal previous_data, model.file_data
        end

        it "works when attacher has no record" do
          @shrine::Attacher.validate { errors << "error" }
          attacher = @shrine::Attacher.new
          attacher.assign(fakeio)

          assert_nil attacher.file
          assert_equal ["error"], attacher.errors
        end
      end
    end
  end
end
