# Contributing

First off, thank you for considering contributing to this project.

As part of the open source community, this project thrives thanks to the help
and contributions of its users. There are many ways to contribute — from
submitting bug reports and feature requests, to improving the documentation, or
writing code that can be incorporated into the codebase.

This project is intended to be a safe, welcoming space for collaboration,
and contributors are expected to adhere to the [Code of Conduct](CODE_OF_CONDUCT.md).

## Opening an issue

Opening an issue on GitHub is the fastest way to get in touch with the maintainers
of the project and start a discussion about a problem you're experiencing or a
missing feature you'd like to suggest.

Security vulnerabilities are a special case — please do not report them through
public issues. See [SECURITY.md](SECURITY.md) for how to reach out responsibly.

## Contributing with code

If you'd like to contribute by writing code, you can open a Pull Request on
GitHub with your changes and ask a maintainer for a review.

### Tools and integrations

We use [RSpec](https://rspec.info/) as the testing framework. The test suite
lives in the `spec/` directory and can be run with `bundle exec rake spec`.

Consistent code style is enforced with [RuboCop](https://rubocop.org/).
You can check your changes against the project's configuration with
`bundle exec rake rubocop`.

The type signatures in `sig/` are validated with [RBS](https://github.com/ruby/rbs)
via `bundle exec rake rbs`.

You can run all three together with `bundle exec rake test`. These checks are
also run automatically on every push to `main` and every pull request via GitHub
Actions.

Documentation is generated with [YARD](https://yardoc.org/) and can be built
using `bundle exec rake yard`. The HTML documentation will be produced in the
gitignored `doc` directory. Live documentation is rebuilt automatically by
GitHub Actions upon every push to `main` and published to [GitHub Pages](https://epistrephein.github.io/xoshiro256/docs/).

### Reference vectors

The specs compare outputs, SplitMix64 seeding and jumps against golden vectors
in `spec/reference/vectors.json`, so they need no C compiler. The vectors are
produced by the Blackman/Vigna C reference vendored in `spec/reference/xoshiro256plusplus.c`.

To regenerate them (requires a C99 compiler, honors `CC`), run:

```sh
script/generate_reference_vectors
git diff -- spec/reference/vectors.json
```

Generation is deterministic: without changes to the C source, the file should
stay unchanged.

### Submitting a PR

This project follows the [GitHub flow](https://docs.github.com/en/get-started/using-github/github-flow)
for Pull Request submissions.

To submit a PR with your proposed changes, follow these steps:

1. [Fork the repo](https://github.com/epistrephein/xoshiro256/fork) in your
   GitHub userspace and clone it locally.
2. Install the dependencies with `bin/setup` or `bundle install`.
3. Create a feature branch (`git checkout -b my-new-feature`).
4. Add your code and commit the changes (`git commit -am 'Add some feature'`).
5. Run the test, lint and type-check suite (`bundle exec rake test`) and make
   sure all existing and newly introduced tests pass.
6. Push your branch to GitHub (`git push origin my-new-feature`).
7. Open a [new pull request](https://github.com/epistrephein/xoshiro256/pulls)
   against the upstream repository.
