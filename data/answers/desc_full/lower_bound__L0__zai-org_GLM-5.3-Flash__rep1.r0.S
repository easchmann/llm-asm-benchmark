    .text
    .globl  lower_bound
    .type   lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each key, binary search for the first index i such that sorted[i] >= key.
lower_bound:
    movq    %rdx, %r9               # r9 = remaining query count (t)
    jmp     .Lcheck queries

.Lquery_loop:
    movq    (%rcx), %r10            # r10 = keys[t]
    xorl    %r11d, %r11d            # lo = 0
    movq    %rdi, %rax              # hi = n

.Lbin_loop:
    cmpq    %rax, %r11              # lo < hi ?
    jae     .Lstore

    movq    %rax, %rdx              # mid computation
    subq    %r11, %rdx              # rdx = hi - lo
    shrq    $1, %rdx                # rdx = (hi - lo) / 2
    addq    %r11, %rdx              # rdx = mid = lo + (hi - lo) / 2

    cmpq    %r10, (%rsi,%rdx,8)     # compare sorted[mid] with key
    jge     .Lhi_set                # sorted[mid] >= key -> hi = mid
    leaq    1(%rdx), %r11           # sorted[mid] < key -> lo = mid + 1
    jmp     .Lbin_loop

.Lhi_set:
    movq    %rdx, %rax              # hi = mid
    jmp     .Lbin_loop

.Lstore:
    movq    %r11, (%r8)             # idx[t] = lo
    addq    $8, %rcx                # advance keys
    addq    $8, %r8                 # advance idx
    decq    %r9

.Lcheckqueries:
    testq   %r9, %r9
    jne     .Lquery_loop

    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
