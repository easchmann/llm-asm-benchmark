/* ------------------------------------------------------------------
 *  lower_bound:
 *
 *      void lower_bound(long n, const long *sorted, long q,
 *                       const long *keys, long *idx);
 *
 *  System V AMD64:  rdi = n   rsi = sorted   rdx = q
 *                   rcx = keys                r8 = idx
 *
 *  For every t in 0..q-1:
 *      idx[t] = smallest i in 0..n with (i == n || sorted[i] >= keys[t])
 *
 *  Queries are processed four at a time with an AVX2 binary search
 *  (compare in SIMD, gather 4 probe values with vpgatherqq).  Less than
 *  four remaining queries are finished with a scalar branchless binary
 *  search.  SSE2 / AVX / AVX2 only, no external calls.
 *
 *  Register usage:
 *      rbx  = sorted            r12 = n
 *      r13  = keys (running)    r14 = idx (running)   r15 = queries left
 *      ymm0 = 4 keys            ymm1/l = lo           ymm2/h = hi
 *      ymm9 = (1,1,1,1)         ymm10 = (n,n,n,n)
 * ------------------------------------------------------------------ */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* n                        */
        movq    %rsi, %rbx              /* sorted                   */
        movq    %rdx, %r15              /* queries still to do      */
        movq    %rcx, %r13              /* keys                     */
        movq    %r8,  %r14              /* idx (output)             */

        /* ymm9  = 1 in every 64-bit lane,  ymm10 = n in every lane   */
        vpcmpeqq    %ymm9,  %ymm9,  %ymm9
        vpsrlq      $63,    %ymm9,  %ymm9
        vmovq       %r12,   %xmm10
        vpunpcklqdq %xmm10, %xmm10, %xmm10
        vinserti128 $1,     %xmm10, %ymm10, %ymm10

        cmpq    $4, %r15
        jb      .Ltail

        .p2align 4
.Lgroup:
        cmpq    $4, %r15
        jb      .Ltail

        /* ---- start a search for 4 queries at once ---- */
        vmovdqu (%r13), %ymm0           /* ymm0 = keys[t..t+3]       */
        vpxor   %ymm1,  %ymm1, %ymm1    /* ymm1 = lo = 0             */
        vmovdqa %ymm10, %ymm2           /* ymm2 = hi = n             */

        .p2align 4
.Lsearch:
        vpcmpgtq %ymm1, %ymm2, %ymm3    /* ymm3 = active = (hi > lo) */
        vmovmskpd %ymm3, %eax
        testl   %eax, %eax
        jz      .Lsearch_done

        vpaddq  %ymm1, %ymm2, %ymm4     /* lo + hi                   */
        vpsrlq  $1, %ymm4, %ymm4        /* mid = (lo+hi)/2           */
        vpand   %ymm3, %ymm4, %ymm4     /* mid = 0 for finished lanes*/
        vmovdqa %ymm3, %ymm8            /* save active (gather kills */
                                        /* the mask register)        */
        vpgatherqq %ymm3, (%rbx,%ymm4,8), %ymm5   /* ymm5 = sorted[mid] */

        vpcmpgtq %ymm5, %ymm0, %ymm6    /* ymm6 = (key > sorted[mid])*/
        vpand   %ymm8, %ymm6, %ymm6     /* .. restricted to active   */
        vpandn  %ymm8, %ymm6, %ymm7     /* ymm7 = active & ~lt       */
        vpaddq  %ymm9, %ymm4, %ymm11    /* mid + 1                   */
        vblendvpd %ymm6, %ymm11, %ymm1, %ymm1  /* lo = lt ? mid+1 : lo */
        vblendvpd %ymm7, %ymm4,  %ymm2, %ymm2  /* hi = ... ? mid   : hi */
        jmp     .Lsearch

.Lsearch_done:
        vmovdqu %ymm1, (%r14)           /* idx[t..t+3] = lo          */
        addq    $32, %r13
        addq    $32, %r14
        subq    $4,  %r15
        jmp     .Lgroup

        /* ---- scalar path for the remaining (< 4) queries ---- */
.Ltail:
        testq   %r15, %r15
        jz      .Lout

.Lscalar:
        movq    (%r13), %r10            /* key                       */
        xorl    %r9d, %r9d              /* lo = 0                    */
        movq    %r12, %r11              /* hi = n                    */

        .p2align 4
.Lscalar_loop:
        cmpq    %r11, %r9               /* lo ? hi                   */
        jae     .Lscalar_done
        leaq    (%r9,%r11), %rax
        shrq    $1, %rax                /* mid = (lo+hi)/2           */
        cmpq    %r10, (%rbx,%rax,8)     /* sorted[mid] ? key         */
        leaq    1(%rax), %rdx
        cmovae  %rax, %rdx              /* rdx = tight bound         */
        cmovae  %rdx, %r11              /* sorted[mid] >= key -> hi=mid   */
        cmovb   %rdx, %r9               /* sorted[mid] <  key -> lo=mid+1 */
        jmp     .Lscalar_loop

.Lscalar_done:
        movq    %r9, (%r14)             /* idx[t] = lo               */
        addq    $8, %r13
        addq    $8, %r14
        decq    %r15
        jnz     .Lscalar

.Lout:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
