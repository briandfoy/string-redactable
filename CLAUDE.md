# String::Redactable

A Perl module that wraps a sensitive string so that it doesn't show up
by accident in logs, dumps and interpolated strings. It prevents
accidents; it is not encryption. This file isn't distributed.

## Layout

* `lib/String/Redactable.pm` is the main module.
* `lib/Tie/String/Redactable.pm` is the tied version. It holds a
  String::Redactable object; it isn't a subclass.
* Both files have a `$VERSION`. Keep them the same.
* `Makefile.PL` is a modulino. The tests `require` it to get the name of
  the main module.
* `t/` has the tests and `xt/` has the author test for `Changes`.
* `MANIFEST` lists the files in the distribution. Add new files to it.
* `Changes` is written at release time.
* The GitHub workflows come from https://github.com/briandfoy/github_workflows.

## Perl and prerequisites

* The minimum perl is v5.20, with signatures through `experimental`.
* In a file with signatures, `use warnings` goes before
  `use experimental`, or perls before v5.36 warn.
* The tests need JSON and YAML::XS.

## Tests

* `prove -l t` runs everything in `t`. `make test` uses Test::Manifest,
  so it runs only what `t/test_manifest` lists, in that order. Add new
  tests there.
* Run the tests from the root of the repo; they load `./Makefile.PL`.

## How it works

* The object is a blessed scalar with the UTF-8 encoded string XOR-ed
  with a random key. The key is in the file lexical `%keys`, never in
  the object, and `DESTROY` removes it.
* The key must be at least as long as the encoded string. XOR leaves
  anything past the end of the key in plaintext.
* `%keys` is indexed by `overload::StrVal`. A plain `"$self"` gives the
  placeholder, which is the same for every object.
* Using the object as a string warns in the `String::Redactable`
  warnings category. Nothing in that warning may show the secret.
* `new` warns and returns nothing for a zero-length string.
* Objects can't be serialized and restored. That's intentional.
