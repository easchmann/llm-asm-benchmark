/*
 * void lower_bound(long n, const long *sorted,
 *                  long q, const long *keys, long *idx);
 *
 * System V AMD64 ABI:
 *   rdi = n,  rsi = sorted,  rdx = q,  rcx = keys,  r8 = idx
 *
 * Result: idx[i] == first j in [0,n) with sorted[j] >= keys[i], or n.
 *
 * One (branchless, cmov based) binary search is executed per key, so the
 * only loop back-branch is perfectly predicted and there is no data
 * dependent branch in the search loop.  Only signed compares are used,
 * matching the semantics of "long" / "not smaller than".
 *
 * All registers used are caller-saved, therefore no prologue/epilogue
 * saving is needed and no external function is ever called.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        testq   %rdx, %rdx               # q == 0 -> nothing to do
        jle     .Ldone

        testq   %rdi, %rdi               # n == 0 -> every answer is 0 (= n)
        je      .Lzero_n

        .p2align 4
.Lkey_loop:
        movq    (%rcx), %r11             # r11 = keys[i]
        addq    $8, %rcx

        xorl    %r9d, %r9d               # lo = 0
        movq    %rdi, %r10               # hi = n   (answer always in [lo,hi])

        .p2align 4
.Lsearch:
        leaq    (%r9,%r10), %rax         # lo + hi  (no overflow: n fits in memory)
        shrq    $1, %rax                 # mid = (lo + hi) >> 1
        cmpq    %r11, (%rsi,%rax,8)      # flags = sorted[mid] - key
        cmovgeq %rax, %r10               # sorted[mid] >= key -> hi = mid
        leaq    1(%rax), %rax            # mid + 1 (leaves flags untouched)
        cmovlq  %rax, %r9                # sorted[mid] <  key -> lo = mid + 1
        cmpq    %r10, %r9
        jl      .Lsearch                 # while (lo < hi)

        movq    %r9, (%r8)               # idx[i] = lo (== hi == answer)
        addq    $8, %r8
        decq    %rdx
        jnz     .Lkey_loop

.Ldone:
        ret

.Lzero_n:                                # n == 0: store 0 for every key
        movq    %r8, %rdi                # rdi = idx
        movq    %rdx, %rcx               # rcx = q
        xorl    %eax, %eax               # rax = 0
        rep     stosq
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
