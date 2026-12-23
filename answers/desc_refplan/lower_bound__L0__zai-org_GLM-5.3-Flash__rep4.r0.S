# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each key, perform a scalar binary search over sorted[0..n-1]
# and store the first index whose element is >= key (lower bound).

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # r10 = current key, r11 = lo, rax = hi, r9 = mid
    # rdi (n), rsi (sorted) stay untouched throughout.
    xorl    %r11d, %r11d            # (not needed; lo is set per key, keeps asm clean)

.Lkey_loop:
    testq   %rdx, %rdx
    jz      .Ldone
    movq    (%rcx), %r10            # r10 = keys[t]
    xorl    %r11d, %r11d            # lo = 0
    movq    %rdi, %rax              # hi = n

.Lsearch:
    cmpq    %rax, %r11              # lo < hi ?
    jae     .Lstore
    movq    %rax, %r9               # mid = hi - lo
    subq    %r11, %r9
    shrq    $1, %r9                 # (hi - lo) >> 1  (hi > lo, so value is non-negative)
    addq    %r11, %r9               # mid = lo + (hi - lo) / 2

    cmpq    %r10, (%rsi,%r9,8)      # sorted[mid] - key (signed)
    jge     .Ltake_left             # sorted[mid] >= key  ->  hi = mid
    leaq    1(%r9), %r11            # sorted[mid] <  key  ->  lo = mid + 1
    jmp     .Lsearch

.Ltake_left:
    movq    %r9, %rax               # hi = mid
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)             # idx[t] = lo
    addq    $8, %rcx                # advance keys pointer
    addq    $8, %r8                 # advance idx pointer
    decq    %rdx                    # t++, one key less to do
    jnz     .Lkey_loop

.Ldone:
    ret
    .size   lower_bound, .-lower_bound
