# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# n      -> rdi
# sorted -> rsi
# q      -> rdx
# keys   -> rcx
# idx    -> r8
#
# For each key, binary search sorted[0..n-1] (signed comparison) for the first
# position whose element is not smaller than the key, or n if there is none.

    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Nothing is saved: only caller-saved registers (rdi,rsi,rdx,rcx,r8,r9,
    # r10,r11,rax) are used and none of them is expected to survive the call.

    testq   %rdx, %rdx          # q <= 0 (defensive; q >= 1 by contract)
    jle     .Ldone

.Lkey:
    movq    (%rcx), %r10        # r10 = key
    xorl    %r11d, %r11d        # lo = 0
    movq    %rdi, %rax          # hi = n

.Lbs:                           # invariant: 0 <= lo <= hi <= n
    cmpq    %rax, %r11          # while (lo < hi)
    jae     .Lstore

    movq    %rax, %r9
    subq    %r11, %r9           # hi - lo  (never overflows)
    shrq    %r9                 # (hi - lo) / 2
    leaq    (%r11, %r9), %r9    # mid = lo + (hi - lo) / 2

    cmpq    %r10, (%rsi, %r9, 8)   # flags = sorted[mid] - key
    jge     .Lhi                # sorted[mid] >= key  -> hi = mid
    leaq    1(%r9), %r11        # sorted[mid] < key   -> lo = mid + 1
    jmp     .Lbs

.Lhi:
    movq    %r9, %rax           # hi = mid
    jmp     .Lbs

.Lstore:
    movq    %r11, (%r8)         # idx[i] = lo
    addq    $8, %rcx            # advance keys
    addq    $8, %r8             # advance idx
    decq    %rdx                # --remaining keys
    jnz     .Lkey

.Ldone:
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
