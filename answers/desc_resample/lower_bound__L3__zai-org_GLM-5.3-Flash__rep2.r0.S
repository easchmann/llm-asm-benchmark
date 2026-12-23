# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64:
#   rdi = n        (number of elements in sorted)
#   rsi = sorted   (non-decreasing array of longs, may contain duplicates)
#   rdx = q        (number of keys)
#   rcx = keys     (array of longs)
#   r8  = idx      (output array of longs)
#
# For each key: binary search for the first index i such that sorted[i] >= key,
# storing n in idx if no such element exists.
#
# Invariant maintained throughout the binary search:
#   sorted[lo-1] < key   (or lo == 0)
#   sorted[hi]   >= key  (or hi == n)
# So when lo == hi, lo is the lower bound.

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push %rbx                       # rbx is callee-saved; used as scratch below

    xor  %r9d, %r9d                 # r9 = key index i = 0

.Lkey_loop:
    cmp  %rdx, %r9                  # while (i < q)
    jae  .Ldone

    mov  (%rcx,%r9,8), %r10         # r10 = keys[i]  (the key)

    xor  %r11d, %r11d               # lo = 0
    mov  %rdi, %rax                 # hi = n

.Lbinsearch:
    cmp  %rax, %r11                 # while (lo < hi)
    jae  .Lstore                    # lo == hi -> answer found

    lea  (%r11,%rax), %rbx          # rbx = lo + hi
    shr  $1, %rbx                   # mid = (lo + hi) / 2
                                    # (logical shift: cannot exceed n even in the
                                    #  extreme case, since lo,hi < 2^63)

    cmp  %r10, (%rsi,%rbx,8)        # compare sorted[mid] with key
    jl   .Lless                     # sorted[mid] < key  -> go right
    mov  %rbx, %rax                 # sorted[mid] >= key -> hi = mid
    jmp  .Lbinsearch

.Lless:
    lea  1(%rbx), %r11              # lo = mid + 1
    jmp  .Lbinsearch

.Lstore:
    mov  %rax, (%r8,%r9,8)          # idx[i] = lo (== hi)
    inc  %r9                        # i++
    jmp  .Lkey_loop

.Ldone:
    pop  %rbx
    ret

    .size lower_bound, . - lower_bound

    .section .note.GNU-stack,"",@progbits
