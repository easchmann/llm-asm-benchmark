# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Binary search (lower_bound): for each key, find smallest i with
# sorted[i] >= key, or n if none.
#
# System V AMD64 ABI:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Register usage (all caller-saved):
#   rdx : remaining query count
#   rcx : pointer into keys (advances 8 bytes/query)
#   r8  : pointer into idx  (advances 8 bytes/query)
#   r10 : current key
#   r11 : lo
#   rax : hi
#   r9  : mid
#
# Uses no stack, makes no calls, no vector instructions, AT&T syntax.

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
.Lkey_loop:
    testq   %rdx, %rdx
    je      .Ldone                    # all queries processed

    movq    (%rcx), %r10              # r10 = keys[t]

    xorl    %r11d, %r11d              # lo = 0
    movq    %rdi, %rax                # hi = n  (invariant: sorted[lo-1] < key <= sorted[hi])

.Lsearch:
    cmpq    %rax, %r11
    jae     .Lstore                   # lo >= hi -> answer is lo

    leaq    (%r11,%rax), %r9          # mid = lo + hi   (no overflow: lo,hi <= n <= 2^62-ish)
    shrq    $1, %r9                   # mid = (lo + hi) >> 1 (values are non-negative)

    cmpq    %r10, (%rsi,%r9,8)        # compare sorted[mid] with key (signed)
    jge     .Lgt                      # sorted[mid] >= key -> hi = mid
    leaq    1(%r9), %r11              # sorted[mid] < key  -> lo = mid + 1
    jmp     .Lsearch

.Lgt:
    movq    %r9, %rax                 # hi = mid
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)               # idx[t] = lo
    addq    $8, %rcx                  # next key
    addq    $8, %r8                   # next idx slot
    decq    %rdx
    jmp     .Lkey_loop

.Ldone:
    ret

    .size   lower_bound, . - lower_bound
