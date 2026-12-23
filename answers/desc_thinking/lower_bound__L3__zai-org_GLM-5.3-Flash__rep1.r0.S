# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each key, binary search for the first index i in [0, n) with
# sorted[i] >= key; store n if no such element exists.
#
# Register usage:
#   rdi = n
#   rsi = sorted base pointer
#   rdx = remaining query count
#   rcx = current key
#   r8  = idx output pointer (advances)
#   r9  = lo  (inclusive lower bound of search window)
#   r10 = hi  (exclusive upper bound of search window)
#   r11 = keys input pointer (advances)
#   rax = scratch (mid index)

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    mov     %rcx, %r11             # keys pointer

.Lquery_loop:
    test    %rdx, %rdx             # any queries left?
    je      .Ldone

    mov     (%r11), %rcx           # load current key
    add     $8, %r11               # advance keys pointer

    xor     %r9d, %r9d             # lo = 0
    mov     %rdi, %r10             # hi = n

.Lbinary_check:
    cmp     %r10, %r9              # lo < hi ?
    jge     .Lstore

.Lbinary_step:
    lea     (%r9,%r10,1), %rax     # rax = lo + hi
    sar     $1, %rax               # mid = (lo + hi) / 2  (both non-negative)

    cmp     %rcx, (%rsi,%rax,8)    # compare sorted[mid] with key
    jge     .Lgo_left              # sorted[mid] >= key -> first Such element is at mid or before

    lea     1(%rax), %r9           # sorted[mid] < key -> lo = mid + 1
    jmp     .Lbinary_check

.Lgo_left:
    mov     %rax, %r10             # hi = mid
    jmp     .Lbinary_check

.Lstore:
    mov     %r9, (%r8)             # idx[k] = lo (== n when not found)
    add     $8, %r8                # advance idx pointer
    dec     %rdx
    jne     .Lquery_loop

.Ldone:
    ret

    .size lower_bound, . - lower_bound
