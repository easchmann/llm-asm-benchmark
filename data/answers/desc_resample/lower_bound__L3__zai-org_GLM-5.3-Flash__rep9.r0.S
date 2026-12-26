# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each key k (out of q keys), finds the index of the first element of
# sorted[] that is >= k (i.e., the lower bound), or n if all elements are < k,
# and stores that index in idx[i].
#
# Uses a standard binary search per key:
#   lo = 0, hi = n
#   while lo < hi:
#       mid = (lo + hi) / 2
#       if sorted[mid] < key: lo = mid + 1
#       else:                 hi = mid
#   idx[i] = lo
#
# Register usage (System V):
#   rdi = n (kept for the whole function: lower bound for hi per key)
#   rsi = pointer to sorted[]
#   rdx = key currently being searched
#   rcx = pointer to keys[] (advances by 8 per key)
#   r8  = pointer to idx[]  (advances by 8 per key)
#   r9  = lo
#   r10 = remaining key count
#   r11 = hi
#   rax = mid
#
# Only caller-saved registers are used, so no callee needs to be preserved.

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    movq    %rdx, %r10              # r10 = q (number of keys)

.Lkey_loop:
    movq    (%rcx), %rdx            # rdx = key
    xorl    %r9d, %r9d              # lo = 0
    movq    %rdi, %r11              # hi = n

.Lsearch:
    cmpq    %r11, %r9               # lo vs hi (both unsigned non-negative)
    jae     .Lstore                 # if lo >= hi, search finished: lo is the answer

    movq    %r9, %rax
    addq    %r11, %rax
    shrq    $1, %rax                # rax = mid = (lo + hi) / 2

    cmpq    %rdx, (%rsi,%rax,8)     # flags = sorted[mid] - key (signed)
    jge     .Lhi                    # sorted[mid] >= key  ->  hi = mid
    leaq    1(%rax), %r9            # sorted[mid] <  key  ->  lo = mid + 1
    jmp     .Lsearch

.Lhi:
    movq    %rax, %r11              # hi = mid
    jmp     .Lsearch

.Lstore:
    movq    %r9, (%r8)              # idx[i] = lo
    addq    $8, %rcx                # next key
    addq    $8, %r8                 # next output slot
    decq    %r10
    jne     .Lkey_loop              # loop while keys remain

    ret

    .size lower_bound, . - lower_bound

    # Mark the stack as non-executable for linking.
    .section .note.GNU-stack,"",@progbits
