# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# System V x86-64, GNU/AT&T syntax.
#
# Register usage:
#   rdi = n                (preserved across the whole function)
#   rsi = sorted           (base pointer, preserved)
#   rdx = remaining keys   (counts down)
#   rcx = keys cursor      (advances 8 bytes per key)
#   r8  = idx cursor       (advances 8 bytes per key)
#   rax = hi
#   r9  = mid
#   r10 = current key
#   r11 = lo
#
# Only caller-saved registers are used; nothing is saved, nothing is
# allocated on the stack, no calls are made, no vector registers used.

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

.Lkey_loop:
    testq %rdx, %rdx
    je .Ldone                 # no keys left

    movq (%rcx), %r10         # r10 = key
    xorl  %r11d, %r11d        # lo = 0
    movq  %rdi, %rax          # hi = n

    # Binary search: first index with sorted[i] >= key.
.Lsearch:
    cmpq  %r11, %rax          # hi - lo (signed)
    jle .Lstore               # while (lo < hi)

    leaq  (%r11,%rax,1), %r9  # mid = lo + hi   (cannot overflow: both < n,
                              # n bounded by addressable memory)
    shrq  $1, %r9             # mid = (lo + hi) >> 1   (logical shift)

    cmpq  %r10, (%rsi,%r9,8)  # sorted[mid] - key  (signed compare)
    jl .Lleft                 # sorted[mid] < key  -> go right

    movq  %r9, %rax           # sorted[mid] >= key -> hi = mid
    jmp .Lsearch

.Lleft:
    leaq  1(%r9), %r11        # lo = mid + 1
    jmp .Lsearch

.Lstore:
    movq  %r11, (%r8)         # idx[i] = lo
    addq  $8, %rcx            # next key
    addq  $8, %r8             # next idx slot
    decq  %rdx
    jmp .Lkey_loop

.Ldone:
    ret

    .size lower_bound, .-lower_bound
