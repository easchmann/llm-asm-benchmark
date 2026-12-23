/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T), AVX2 (no AVX-512).
 *
 * Queries are processed 8 at a time.  All 8 lower-bound binary searches are
 * run in lock-step in the 8 lanes of a YMM register; the array reads are done
 * with vpgatherqq, so the whole "log n" chain is executed once per batch.
 * The last (q & 7) queries are finished by a plain scalar search.
 *
 * Corrections with respect to the sketch:
 *  - The update rule in the sketch ("hi <- mask ? mid : hi") was reversed with
 *    respect to the usual lower-bound rule.  With mask = (val < key) the rule
 *    that makes the interval close after the prescribed number of steps is
 *        lo <- mask ? mid+1 : lo
 *        hi <- mask ? hi   : mid          (mid is the new *exclusive* bound
 *                                          exactly when val >= key)
 *    which is what is implemented here.
 *  - lo may legally end at n, and a lane that has converged earlier would
 *    then gather at sorted[n] on the remaining steps (out of bounds).  This
 *    is removed at the root: a query whose answer is n is exactly one with
 *    key > sorted[n-1].  Such lanes are searched with the key clamped to
 *    sorted[n-1] (answer <= n-1, so every gather is inside sorted[0..n-1]),
 *    and the value n is written back for them with a single blend at the end
 *    of the batch.  Every gather therefore touches only sorted[0 .. n-1].
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx              /* rbx = sorted (fixed base) */
        movq    %rcx, %r12              /* r12 = read  cursor in keys */
        movq    %r8,  %r13              /* r13 = write cursor in idx  */

        /* n == 0 is not in the contract; guard it so that the load of
           sorted[n-1] below and all gathers stay in bounds.            */
        testq   %rdi, %rdi
        jnz     .Lhave_n
        xorl    %eax, %eax
.Lzero_n:
        movq    %rax, (%r13)
        addq    $8, %r13
        decq    %rdx
        jnz     .Lzero_n
        jmp     .Lepilogue

.Lhave_n:
        movq    %rdx, %r15
        andq    $7, %r15                /* r15 = q & 7  (tail queries) */
        shrq    $3, %rdx
        movq    %rdx, %r14              /* r14 = q >> 3 (full batches) */

        /* k = floor(log2 n) + 1 search steps (n >= 1, so bsr is defined) */
        bsrq    %rdi, %r10
        incq    %r10

        /* ---- broadcast the loop constants --------------------------- */
        movl    $1, %eax
        vmovq   %rax, %xmm8
        vpbroadcastq %xmm8, %ymm8       /* ymm8  = 1 */
        vmovq   %rdi, %xmm12
        vpbroadcastq %xmm12, %ymm12     /* ymm12 = n */
        leaq    -8(%rbx,%rdi,8), %rax   /* &sorted[n-1] */
        vmovq   (%rax), %xmm13
        vpbroadcastq %xmm13, %ymm13     /* ymm13 = sorted[n-1] */

        testq   %r14, %r14
        jz      .Ltail

        .p2align 4
.Lbatch:                                /* ---- one batch of 8 queries --- */
        vpxor     %ymm1, %ymm1, %ymm1           /* lo = 0 */
        vmovdqa   %ymm12, %ymm2                 /* hi = n */
        vmovdqu   (%r12), %ymm5                 /* keys[8b .. 8b+7] */
        /* lanes whose answer is n: key > sorted[n-1] */
        vpcmpgtq  %ymm13, %ymm5, %ymm10         /* t */
        vpblendvb %ymm10, %ymm13, %ymm5, %ymm5  /* key' = min(key, sorted[n-1]) */
        movq      %r10, %rdx

        .p2align 4
.Lstep:
        vpsubq    %ymm1, %ymm2, %ymm3           /* len = hi - lo   */
        vpsrlq    $1, %ymm3, %ymm3              /* half = len >> 1 */
        vpaddq    %ymm1, %ymm3, %ymm4            /* mid = lo + half */
        vmovdqa   %ymm4, %ymm7                   /* keep mid (index is cleared) */
        vpcmpeqd  %ymm9, %ymm9, %ymm9            /* gather mask = all ones */
        /* AT&T order: mask, memory, dest */
        vpgatherqq %ymm9, (%rbx,%ymm4,8), %ymm3  /* val = sorted[mid] */
        vpcmpgtq  %ymm3, %ymm5, %ymm6            /* mask = (val < key) */
        vpaddq    %ymm8, %ymm7, %ymm4            /* mid + 1 */
        vpblendvb %ymm6, %ymm4, %ymm1, %ymm1     /* lo = mask ? mid+1 : lo */
        vpblendvb %ymm6, %ymm2, %ymm7, %ymm2     /* hi = mask ? hi    : mid */
        decq      %rdx
        jnz       .Lstep

        /* after exactly k steps lo == hi == answer of key' */
        vpblendvb %ymm10, %ymm12, %ymm1, %ymm1   /* clamped lanes answer n */
        vmovdqu   %ymm1, (%r13)
        addq      $64, %r12
        addq      $64, %r13
        decq      %r14
        jnz       .Lbatch

        /* ---- tail: the remaining (q & 7) queries, scalar ------------- */
.Ltail:
        testq     %r15, %r15
        jz        .Lepilogue
.Ltail_query:
        movq      (%r12), %rax                  /* key */
        addq      $8, %r12
        xorl      %esi, %esi                    /* lo = 0 */
        movq      %rdi, %rcx                    /* hi = n */
.Ltail_search:
        cmpq      %rsi, %rcx
        jbe       .Ltail_store                  /* lo >= hi -> done */
        movq      %rcx, %r9
        subq      %rsi, %r9                     /* len */
        shrq      %r9                           /* half */
        addq      %rsi, %r9                     /* mid in [lo, hi-1] */
        movq      (%rbx,%r9,8), %r11            /* val */
        cmpq      %rax, %r11
        jge       .Ltail_high                   /* val >= key */
        leaq      1(%r9), %rsi                  /* lo = mid + 1 */
        jmp       .Ltail_search
.Ltail_high:
        movq      %r9, %rcx                     /* hi = mid */
        jmp       .Ltail_search
.Ltail_store:
        movq      %rsi, (%r13)                  /* idx[t] = lo */
        addq      $8, %r13
        decq      %r15
        jnz       .Ltail_query

.Lepilogue:
        vzeroupper
        popq      %r15
        popq      %r14
        popq      %r13
        popq      %r12
        popq      %rbx
        ret
        .size     lower_bound, .-lower_bound

        .section  .note.GNU-stack,"",@progbits
