---
title: Module Include
---

The [`module_include`][module_include] plugin allows you to extend Shrine's
core classes for the given uploader with modules/methods.

> [!WARNING]
> This plugin is deprecated and will be removed in Shrine 4. Override core
> classes directly instead, see the [upgrading guide][upgrading].

```rb
plugin :module_include
```

To add a module to a core class, call the appropriate method:

```rb
attachment_module CustomAttachmentMethods
attacher_module CustomAttacherMethods
file_module CustomFileMethods
```

Alternatively you can pass in a block (which internally creates a module):

```rb
attachment_module do
  def included(model)
    super

    name = attachment_name

    define_method(:"#{name}_size") { send(name)&.size }
  end
end
```

The above defines an additional `#<attachment>_size` method on the attachment
module, which is what is included in your model.

[module_include]: https://github.com/shrinerb/shrine/blob/master/lib/shrine/plugins/module_include.rb
[upgrading]: https://shrinerb.com/docs/upgrading-to-3#module-include
