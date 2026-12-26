    .text
    .globl  lower_bound
    .type   lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   %rdi = n        (elements in sorted[])
#   %rsi = sorted   (non-decreasing array of n longs)
#   %rdx = q        (elements in keys[] / idx[])
#   %rcx = keys     (q query values)
#   %r8  = idx      (output array, q longs)
#
# For each t in [0, q):  idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
#
# Registers used (all caller-saved, clobbered freely):
#   %r9  : query index t
#   %r13 : current key keys[t]
#   %r10 : lo (lower bound of binary search, inclusive)
#   %rax : hi (upper bound of binary search, exclusive)
#   %r11 : mid scratch

lower_bound:
    xor     %r9d, %r9d                  # t = 0
.Lquery_loop:
    cmp     %rdx, %r9                   # t < q ?
    jae     .Ldone
    mov     (%rcx,%r9,8), %r13          # key = keys[t]
    xor     %r10d, %r10d                # lo = 0
    mov     %rdi, %rax                  # hi = n
.Lbin_search:
    cmp     %rax, %r10                  # lo < hi ?
    jae     .Lfound
    lea     (%r10,%rax), %r11           # mid = lo + hi
    shr     $1, %r11                    # mid = (lo + hi) / 2
    cmp     %r13, (%rsi,%r11,8)         # compare sorted[mid] with key
    jl      .Lgo_right                  # sorted[mid] < key -> search right half
    mov     %r11, %rax                  # hi = mid
    jmp     .Lbin_search
.Lgo_right:
    lea     1(%r11), %r10               # lo = mid + 1
    jmp     .Lbin_search
.Lfound:
    mov     %rax, (%r8,%r9,8)           # idx[t] = lo (== hi)
    inc     %r9
    jmp     .Lquery_loop
.Ldone:
    ret
    .size   lower_bound, . - lower_bound
