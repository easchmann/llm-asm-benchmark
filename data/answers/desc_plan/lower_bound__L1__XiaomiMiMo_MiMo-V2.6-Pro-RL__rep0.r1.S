/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * x86-64 System V AMD64 ABI, GNU assembler (AT&T syntax), AVX2 (no AVX-512).
 *
 * idx[t] = smallest i in [0, n] with i == n or sorted[i] >= keys[t].
 *
 * Corrected version.  A YMM register holds four 64-bit lanes, NOT eight, so
 * the queries are processed 8 at a time with two independent 4-lane binary
 * searches (one search chain per YMM register).  The two chains are interleaved
 * in a single step loop, so the gather of one chain is issued while the other
 * chain waits for its own gather result.  The vector part covers q & ~7
 * queries; the remaining (q & 7) queries use a scalar binary search.
 *
 * Bounds safety:
 *   mid = lo + (hi-lo)/2 always satisfies mid <= hi-1 <= n-1 for a lane that
 *   is not yet converged.  A lane converging at the answer n (i.e. key larger
 *   than every element) would compute mid == n on the remaining steps and the
 *   gather would read sorted[n].  mid is therefore clamped to n-1 before the
 *   gather.  For such a lane sorted[n-1] < key always holds, hence the update
 *   rule keeps lo == hi == n for the rest of the run.  For all other lanes the
 *   clamp is a no-op.  Every read is inside sorted[0 .. n-1].
 *
 * Register map (constants):
 *   ymm12 = n, ymm13 = n-1, ymm14 = 1, ymm15 = gather mask (rebuilt before
 *   every gather because AVX2 gathers clear the mask register).
 * Chain A: ymm0 = lo, ymm1 = hi, ymm2 = key, ymm3 = len/val/mid+1,
 *          ymm4 = mid, ymm5 = comparison mask.
 * Chain B: ymm6 = lo, ymm7 = hi, ymm8 = key, ymm9 = len/val/mid+1,
 *          ymm10 = mid, ymm11 = comparison mask.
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

        /* n == 0 is not in the contract; handle it safely anyway */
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
        andq    $7, %r15                /* r15 = q & 7 (scalar tail) */
        shrq    $3, %rdx
        movq    %rdx, %r14              /* r14 = q >> 3 (batches of 8) */

        /* k = floor(log2 n) + 1 search steps reduce the interval to 0 */
        bsrq    %rdi, %r10
        incq    %r10

        /* ------------ loop constants ------------------------------- */
        movl    $1, %eax
        vmovq   %rax, %xmm14
        vpbroadcastq %xmm14, %ymm14             /* ymm14 = 1 */
        vmovq   %rdi, %xmm12
        vpbroadcastq %xmm12, %ymm12             /* ymm12 = n */
        vpsubq  %ymm14, %ymm12, %ymm13          /* ymm13 = n - 1 */

        testq   %r14, %r14
        jz      .Ltail

        .p2align 4
.Lbatch:
        /* chain A covers queries 8b..8b+3, chain B 8b+4..8b+7        */
        vpxor   %ymm0, %ymm0, %ymm0             /* loA = 0 */
        vpxor   %ymm6, %ymm6, %ymm6             /* loB = 0 */
        vmovdqa %ymm12, %ymm1                   /* hiA = n */
        vmovdqa %ymm12, %ymm7                   /* hiB = n */
        vmovdqu (%r12), %ymm2                   /* keyA = keys[8b+0..3] */
        vmovdqu 32(%r12), %ymm8                 /* keyB = keys[8b+4..7] */
        movq    %r10, %rdx                      /* k steps */

        .p2align 4
.Lstep:
        /* ---------------- chain A ---------------- */
        vpsubq      %ymm0, %ymm1, %ymm3         /* len   = hi - lo    */
        vpsrlq      $1, %ymm3, %ymm3            /* half  = len >> 1   */
        vpaddq      %ymm0, %ymm3, %ymm4         /* mid   = lo + half  */
        vpcmpgtq    %ymm13, %ymm4, %ymm5        /* mid > n-1 ?        */
        vpblendvb   %ymm5, %ymm13, %ymm4, %ymm4 /* mid = min(mid,n-1) */
        vpcmpeqd    %ymm15, %ymm15, %ymm15      /* gather mask        */
        vpgatherqq  %ymm15, (%rbx,%ymm4,8), %ymm3 /* val = sorted[mid]*/
        vpcmpgtq    %ymm3, %ymm2, %ymm5         /* m = (key > val)    */
        vpaddq      %ymm14, %ymm4, %ymm3        /* mid + 1            */
        vpblendvb   %ymm5, %ymm3, %ymm0, %ymm0  /* lo = m ? mid+1: lo */
        vpblendvb   %ymm5, %ymm1, %ymm4, %ymm1  /* hi = m ? hi  : mid */

        /* ---------------- chain B ---------------- */
        vpsubq      %ymm6, %ymm7, %ymm9
        vpsrlq      $1, %ymm9, %ymm9
        vpaddq      %ymm6, %ymm9, %ymm10
        vpcmpgtq    %ymm13, %ymm10, %ymm11
        vpblendvb   %ymm11, %ymm13, %ymm10, %ymm10
        vpcmpeqd    %ymm15, %ymm15, %ymm15
        vpgatherqq  %ymm15, (%rbx,%ymm10,8), %ymm9
        vpcmpgtq    %ymm9, %ymm8, %ymm11
        vpaddq      %ymm14, %ymm10, %ymm9
        vpblendvb   %ymm11, %ymm9, %ymm6, %ymm6
        vpblendvb   %ymm11, %ymm7, %ymm10, %ymm7

        decq        %rdx
        jnz         .Lstep

        /* after exactly k steps lo == hi == answer in every lane      */
        vmovdqu     %ymm0, (%r13)               /* answers 8b .. 8b+3 */
        vmovdqu     %ymm6, 32(%r13)             /* answers 8b+4 .. +7 */
        addq        $64, %r12
        addq        $64, %r13
        decq        %r14
        jnz         .Lbatch

        /* ------------- scalar tail: q & 7 queries ------------------ */
.Ltail:
        testq     %r15, %r15
        jz        .Lepilogue
.Ltail_query:
        movq      (%r12), %rax                  /* key */
        addq      $8, %r12
        xorl      %esi, %esi                    /* lo = 0 */
        movq      %rdi, %rcx                    /* hi = n  */
.Ltail_search:
        cmpq      %rsi, %rcx
        jbe       .Ltail_store                  /* lo >= hi -> done */
        movq      %rcx, %r9                     /* len = hi - lo */
        subq      %rsi, %r9
        shrq      %r9                           /* half */
        addq      %rsi, %r9                     /* mid in [lo, hi-1] */
        movq      (%rbx,%r9,8), %r11            /* val = sorted[mid] */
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
