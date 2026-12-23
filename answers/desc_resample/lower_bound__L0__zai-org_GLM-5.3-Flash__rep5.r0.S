# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each key t in [0, q), performs a binary search over the sorted
# (non-decreasing) array 'sorted' of n elements and stores the index of the
# first element that is >= keys[t] into idx[t].
#
# System V AMD64 ABI:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# Register usage in the hot loops:
#   rax : lo
#   r9  : hi
#   r10 : mid / mid+1 scratch
#   r11 : current key
#   rdx : query counter (decremented to zero)
#   rcx : keys cursor
#   r8  : idx cursor
#   r12 : mid+1 (for the branchless cmov form)

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    # q >= 1 is guaranteed, but handle q == 0 gracefully anyway.
    test    %rdx, %rdx
    je      .Ldone

    .p2align 4
.Lquery_loop:
    mov     (%rcx), %r11            # r11 = keys[t]
    xor     %eax, %eax              # lo = 0
    mov     %rdi, %r9               # hi = n

    .p2align 4
.Lbsearch:
    cmp     %r9, %rax               # lo vs hi
    jae     .Lstore                 # lo >= hi -> done with this key

    # mid = lo + (hi - lo) / 2
    mov     %r9, %r10
    sub     %rax, %r10
    shr     $1, %r10
    add     %rax, %r10              # r10 = mid

    # Branchless update:
    #   if (sorted[mid] < key)  lo = mid + 1;   (key > sorted[mid])
    #   else                    hi = mid;       (key <= sorted[mid])
    lea     1(%r10), %r12           # mid + 1
    cmp     (%rsi,%r10,8), %r11     # flags: key - sorted[mid]
    cmovg   %r12, %rax              # key > sorted[mid]  -> lo = mid + 1
    cmovle  %r10, %r9               # key <= sorted[mid] -> hi = mid
    jmp     .Lbsearch

    .p2align 4
.Lstore:
    mov     %rax, (%r8)             # idx[t] = lo
    add     $8, %rcx                # advance keys cursor
    add     $8, %r8                 # advance idx cursor
    dec     %rdx
    jne     .Lquery_loop

.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
