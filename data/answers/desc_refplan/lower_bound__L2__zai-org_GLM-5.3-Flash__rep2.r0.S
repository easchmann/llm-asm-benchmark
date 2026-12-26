# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64, GNU assembler, AT&T syntax, x86-64 Linux.
#
# For each key t (0 <= t < q):
#   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
#
# All comparisons are signed (handles negative values).
# lo + hi cannot overflow: 0 <= lo < hi <= n and sorted occupies
# 8*n bytes of addressable memory, so n < 2^59 << 2^62; the logical
# right shift by one therefore computes floor((lo+hi)/2) exactly
# as required. Repeated values are handled naturally: on equality
# (sorted[mid] >= key) hi drops to mid, converging on the first
# position whose element is not smaller than the key.
#
# Only caller-saved registers are used; nothing needs saving.
#
#   rdi : n
#   rsi : sorted
#   rdx : remaining key count, counts down from q
#   rcx : pointer to current key, +8 per key
#   r8  : pointer to current idx slot, +8 per key
#   r10 : current key
#   r11 : lo
#   rax : hi
#   r9  : mid (also holds loaded sorted[mid] transiently via (%rsi,%r9,8))

        .text
        .globl lower_bound
        .p2align 4
lower_bound:
        testq   %rdx, %rdx          # q == 0 -> nothing to do (q >= 1
        je      .Ldone              # guaranteed, but this is safe)

.Lkey_loop:
        movq    (%rcx), %r10        # r10 = keys[t]
        xorl    %r11d, %r11d        # lo = 0
        movq    %rdi, %rax          # hi = n

.Lsearch:
        cmpq    %rax, %r11          # while (lo < hi)
        jge     .Lstore

        leaq    (%r11, %rax), %r9   # mid = lo + hi  (no overflow, see header)
        shrq    %r9                 # mid = (lo + hi) >> 1  (logical shift)

        cmpq    %r10, (%rsi, %r9, 8) # signed compare sorted[mid] vs key
        jge     .Ltake_hi           # sorted[mid] >= key -> hi = mid
        leaq    1(%r9), %r11        # sorted[mid] <  key -> lo = mid + 1
        jmp     .Lsearch

.Ltake_hi:
        movq    %r9, %rax           # hi = mid
        jmp     .Lsearch

.Lstore:
        movq    %r11, (%r8)         # idx[t] = lo
        addq    $8, %rcx            # next key
        addq    $8, %r8             # next output slot
        decq    %rdx
        jne     .Lkey_loop

.Ldone:
        ret
        .size   lower_bound, . - lower_bound

        .section .note.GNU-stack,"",@progbits
