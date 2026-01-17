# Contributing to K8s Platform

Thank you for your interest in contributing to the Production-Grade Kubernetes Platform!

## How to Contribute

### Reporting Bugs

- Use GitHub Issues to report bugs
- Include detailed steps to reproduce
- Provide environment information (K8s version, cloud provider, etc.)
- Include relevant logs and error messages

### Suggesting Enhancements

- Open a GitHub Issue with the enhancement proposal
- Clearly describe the use case and benefits
- Provide examples if possible

### Pull Requests

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Make your changes
4. Test thoroughly
5. Commit with clear messages (`git commit -m 'Add amazing feature'`)
6. Push to your fork (`git push origin feature/amazing-feature`)
7. Open a Pull Request

### Code Standards

- Follow existing code style
- Add comments for complex logic
- Update documentation for new features
- Include tests where applicable
- Ensure all scripts are idempotent

### Testing

- Test on at least one cloud provider
- Verify monitoring and logging work correctly
- Check auto-scaling functionality
- Validate security policies

### Documentation

- Update README.md for user-facing changes
- Add/update docs/ for detailed documentation
- Include examples and use cases
- Keep runbooks up to date

## Development Setup

```bash
# Clone your fork
git clone https://github.com/YOUR_USERNAME/k8s-platform.git
cd k8s-platform

# Create a branch
git checkout -b feature/my-feature

# Make changes and test
./scripts/test-platform.sh

# Commit and push
git add .
git commit -m "Description of changes"
git push origin feature/my-feature
```

## Code Review Process

1. Maintainers will review your PR
2. Address any feedback
3. Once approved, PR will be merged
4. Changes will be included in next release

## Questions?

Open a GitHub Discussion or Issue for any questions.

Thank you for contributing! 🎉
