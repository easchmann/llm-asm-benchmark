# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each query t in [0, q):
#   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
#
# Uses a standard binary search per query (signed comparisons, since
# the elements are C `long` values, which may be negative).
#
# System V ABI:
#   %rdi = n
#   %rsi = sorted
#   %rdx = q
#   %rcx = keys
#   %r8  = idx

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    test    %rdx, %rdx
    jz      .Ldone                  # nothing to do if q == 0 ( defensive )

.Lquery_loop:
    mov     (%rcx), %rax            # %rax = keys[t], advance keys pointer
    add     $8, %rcx

    xor     %r9d, %r9d              # lo = 0
    mov     %rdi, %r10              # hi = n

.Lbinsearch:
    cmp     %r10, %r9               # lo vs hi (signed)
    jge     .Lfound                 # lo >= hi  ->  lo == hi == answer

    lea     (%r9, %r10), %r11       # %r11 = lo + hi   (both >= 0)
    shr     $1, %r11               # mid = (lo + hi) / 2

    cmp     %rax, (%rsi, %r11, 8)   # compare sorted[mid] with key (signed)
    jge     .Lgo_left               # sorted[mid] >= key  ->  search left half

    lea     1(%r11), %r9            # lo = mid + 1
    jmp     .Lbinsearch

.Lgo_left:
    mov     %r11, %r10              # hi = mid
    jmp     .Lbinsearch

.Lfound:
    mov     %r9, (%r8)              # idx[t] = lo
    add     $8, %r8                 # advance idx pointer
    dec     %rdx                    # --q
    jnz     .Lquery_loop

.Ldone:
    ret
    .size   lower_bound, . - lower_bound
