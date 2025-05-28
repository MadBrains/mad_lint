## 1.3.0
### New rules:
- stream_subscription_must_be_disposed — ensures all stream subscriptions are properly disposed. 
- required_full_props — ensures all final fields are included in props when using Equatable.

### Fixes:
-Fixed the full_copy_with_for_state fix: removed the extra ? in the second level of nesting.
- Improved EnsureDisposeCalled rule: now correctly detects .dispose() calls inside nested blocks like if, try, etc.

## 1.2.0
- Bump analyzer to 7.0.0
- Bump custom_lint to 0.7.5-stable
- 
## 1.1.0
- Refactor code
- New rules: no_magic_number, ensure_dispose_called, new_line_before_return
- 
## 1.0.0
- Initial version.
