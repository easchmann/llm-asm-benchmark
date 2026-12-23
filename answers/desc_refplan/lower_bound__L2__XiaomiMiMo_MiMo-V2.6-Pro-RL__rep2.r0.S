/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 * Only caller-saved registers are used; no stack frame, no calls.
 *
 * For each key t: idx_t = min { i in [0,n] : i == n or sorted[i] >= keys[t] }.
 */
        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        /* outer loop: process one key per iteration ------------------- */
.Lkeys:
        testq   %rdx, %rdx
        jz      .Ldone                  /* no keys left -> return      */
        movq    (%rcx), %r10            /* r10 = key                   */
        xorl    %r11d, %r11d            /* r11 = lo = 0                */
        movq    %rdi, %rax              /* rax = hi = n                */

        /* binary search over sorted[lo .. hi-1] ----------------------- */
.Lsearch:
        cmpq    %rax, %r11
        jae     .Lfound                 /* lo >= hi : done             */
        movq    %r11, %r9
        addq    %rax, %r9               /* r9 = lo + hi (< 2^64)       */
        shrq    $1, %r9                 /* r9 = mid = (lo + hi) >> 1   */
        /* flags = sorted[mid] - key  (signed)                         */
        cmpq    %r10, (%rsi,%r9,8)
        jl      .Lless                  /* sorted[mid] <  key : lo=mid+1 */
        movq    %r9, %rax               /* sorted[mid] >= key : hi=mid */
        jmp     .Lsearch
.Lless:
        leaq    1(%r9), %r11            /* lo = mid + 1                */
        jmp     .Lsearch

        /* store result and advance to the next key ------------------- */
.Lfound:
        movq    %r11, (%r8)             /* idx[t] = lo                 */
        addq    $8, %rcx                /* ++keys                      */
        addq    $8, %r8                 /* ++idx                       */
        decq    %rdx                    /* --q (does not rely on prior flags) */
        jnz     .Lkeys

.Ldone:
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
