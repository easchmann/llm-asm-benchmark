        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4

/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64 ABI
 *   %rdi = n      %rsi = sorted   %rdx = q
 *   %rcx = keys   %r8  = idx
 *
 * idx[t] = smallest i in [0, n] with i == n or sorted[i] >= keys[t]
 *
 * Strategy
 * --------
 * The n searches are independent, so queries are processed four at a
 * time with an AVX2 vector binary search: each 64-bit lane holds one
 * query with its current (lo, span).  The four random elements of
 * sorted are fetched with one vpgatherqq, which gives plenty of
 * memory-level parallelism.
 *
 * Per lane invariant:  0 <= lo,  0 <= span,  lo + span <= n
 * Per iteration (per lane):
 *      half  = span >> 1
 *      mid   = lo + half              (always < n while span > 0)
 *      if (span > 0 && sorted[mid] < key) {
 *          lo   += half + 1;   span = span - half - 1;
 *      } else {
 *          span  = half;                  /* span == 0 stays 0 */
 *      }
 * The span of every lane becomes 0 after at most
 *      K = floor(log2(n)) + 1 = 64 - lzcnt(n)   (n >= 1)
 * iterations, so the inner loop runs a fixed K times.  Lanes that are
 * already finished are masked (their gather is masked out as well, so
 * no out-of-bounds access can ever happen) and keep their result.
 *
 * The tail (q & 3 remaining queries) is done with ordinary scalar
 * binary searches that stop as soon as span becomes 0.
 *
 * Everything is branch-free inside the hot loops.
 */

lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = n                     */
        movq    %rcx, %r12              /* r12 = &keys  (walking)      */
        movq    %r8,  %r13              /* r13 = &idx   (walking)      */

        bsrq    %rbx, %r14              /* r14 = floor(log2 n)  (n>=1) */
        incq    %r14                    /* r14 = K = iterations        */

        movq    %rdx, %r15
        andq    $3, %r15                /* r15 = q & 3                 */
        shrq    $2, %rdx                /* rdx = q >> 2 (groups)       */
        jz      .Ltail

/* ---- constants used by the vector binary search ------------------ */
        vpxor       %ymm13, %ymm13, %ymm13     /* zeros                    */
        vpcmpeqd    %ymm11, %ymm11, %ymm11     /* ones                     */
        vpsrlq      $63, %ymm11, %ymm11        /* 1 in every 64-bit lane    */

/* ---- vector main loop: 4 queries per iteration of the outer loop -- */
.Lgroup:
        vmovdqu     (%r12), %ymm0              /* 4 keys                   */
        vpxor       %ymm1, %ymm1, %ymm1        /* lo   = 0                 */
        vmovq       %rbx, %xmm2
        vpbroadcastq %xmm2, %ymm2              /* span = (n,n,n,n)         */
        movq        %r14, %rax                 /* inner loop counter = K   */

.Liter:
        vpsrlq      $1, %ymm2, %ymm3           /* half = span>>1           */
        vpaddq      %ymm3, %ymm1, %ymm4        /* mid  = lo + half         */

        vpcmpgtq    %ymm13, %ymm2, %ymm5       /* act  = span > 0          */
        vmovdqa     %ymm5, %ymm6               /* gather mask              */
        vpgatherqq  (%rsi,%ymm4,8), %ymm6, %ymm7 /* 4 sorted values        */

        vpcmpgtq    %ymm7, %ymm0, %ymm8        /* cond = keys > vals       */
        vpand       %ymm8, %ymm5, %ymm8        /* cond &= act              */

        vpaddq      %ymm11, %ymm3, %ymm9       /* half + 1                 */
        vpand       %ymm8, %ymm9, %ymm6        /* cond ? half+1 : 0        */
        vpaddq      %ymm6, %ymm1, %ymm1        /* lo  += that              */

        vpsubq      %ymm9, %ymm2, %ymm10       /* span - half - 1          */
        vpblendvb   %ymm8, %ymm10, %ymm3, %ymm2 /* span update            */

        decq        %rax
        jnz         .Liter

        vmovdqu     %ymm1, (%r13)              /* store 4 results          */
        addq        $32, %r12
        addq        $32, %r13
        decq        %rdx
        jnz         .Lgroup

/* ---- scalar tail: q & 3 remaining queries ------------------------ */
.Ltail:
        testq       %r15, %r15
        jz          .Ldone

.Ltail_loop:
        movq        (%r12), %rax               /* key                      */
        xorl        %edx, %edx                 /* lo   = 0                 */
        movq        %rbx, %rcx                 /* span = n                 */

.Lbs:
        testq       %rcx, %rcx
        jz          .Lbs_done

        movq        %rcx, %r9
        shrq        %r9                        /* half = span>>1           */
        leaq        (%rdx,%r9), %rdi           /* mid  = lo + half         */
        movq        (%rsi,%rdi,8), %rdi        /* val                      */

        movq        %rcx, %r10                 /* span' = span - half - 1  */
        subq        %r9, %r10
        decq        %r10
        leaq        1(%rdx,%r9), %r11          /* lo'   = lo + half + 1    */

        cmpq        %rax, %rdi                 /* val - key (signed)       */
        cmovl       %r11, %rdx                 /* lo   = lo'   if val<key  */
        cmovl       %r10, %r9                  /* half = span' if val<key  */
        movq        %r9, %rcx                  /* span = half              */
        jmp         .Lbs

.Lbs_done:
        movq        %rdx, (%r13)               /* idx[t] = lo              */
        addq        $8, %r12
        addq        $8, %r13
        decq        %r15
        jnz         .Ltail_loop

.Ldone:
        vzeroupper
        popq        %r15
        popq        %r14
        popq        %r13
        popq        %r12
        popq        %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
