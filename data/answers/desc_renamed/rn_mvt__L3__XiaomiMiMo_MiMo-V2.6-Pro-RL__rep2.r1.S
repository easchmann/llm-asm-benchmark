/*
 * cross_accumulate
 *
 *   void cross_accumulate(const double *b, double *v, long n,
 *                         const double *K, double *u, const double *c);
 *
 *   u[i] += sum_j K[j*n + i] * b[j]     --  u += K * b
 *   v[j] += sum_i K[j*n + i] * c[i]     --  v += K^T * c
 *
 * K is stored column-major, so column j, i.e. the n consecutive elements
 * K[j*n + 0 .. j*n + n-1], is contiguous in memory.  The outer loop runs
 * over columns; for a single column the code performs
 *
 *      u[0..n-1] += b[j] * column_j      (AXPY, streaming over u and c)
 *      v[j]      += dot(c, column_j)     (dot product)
 *
 * so every column of K is streamed exactly once while both results are
 * computed from it.
 *
 * Register allocation inside the column loop:
 *      rdi = &b[j]      rsi = &v[j]     rcx = &K[j*n]    rdx = j
 *      r12 = n          r13 = base of u  r14 = base of c  rax = i
 *      ymm0 = b[j] (broadcast)   ymm1/ymm6 = dot accumulators
 *      xmm7 = scalar tail dot accumulator
 *
 * ALL dot accumulators (ymm1, ymm6, xmm7) are folded into the final sum at
 * .Lsum before writing v[j].
 */

        .text
        .globl  cross_accumulate
        .type   cross_accumulate, @function
        .p2align 4
cross_accumulate:
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdx, %r12              /* n                       */
        movq    %r8,  %r13              /* base of u               */
        movq    %r9,  %r14              /* base of c               */
        xorq    %rdx, %rdx              /* j = 0                   */

/* ------------------------------------------------------------------ */
.Lcolumn:
        cmpq    %r12, %rdx
        jge     .Ldone

        vbroadcastsd (%rdi), %ymm0      /* ymm0 = b[j] x 4         */
        vpxor   %ymm1, %ymm1, %ymm1     /* dot accumulator A       */
        vpxor   %ymm6, %ymm6, %ymm6     /* dot accumulator B       */
        vpxor   %xmm7, %xmm7, %xmm7     /* tail dot accumulator    */

        xorq    %rax, %rax              /* i = 0                   */
        movq    %r12, %r10
        shrq    $2, %r10                /* r10 = n / 4  (4-blocks) */
        cmpq    $2, %r10
        jb      .Lsingle

/*
 * Main kernel: 8 elements of the column per iteration (two AVX blocks),
 * two independent accumulator chains for the dot product.
 */
        .p2align 4
.Lpairs:
        vmovupd (%rcx,%rax,8), %ymm2            /* K[i..i+3]        */
        vmovupd 32(%rcx,%rax,8), %ymm3          /* K[i+4..i+7]      */

        vmulpd  %ymm0, %ymm2, %ymm4             /* b[j]*K           */
        vmulpd  %ymm0, %ymm3, %ymm5
        vaddpd  (%r13,%rax,8), %ymm4, %ymm4     /* u += b[j]*K      */
        vaddpd  32(%r13,%rax,8), %ymm5, %ymm5
        vmovupd %ymm4, (%r13,%rax,8)
        vmovupd %ymm5, 32(%r13,%rax,8)

        vmulpd  (%r14,%rax,8), %ymm2, %ymm4     /* c[i]*K           */
        vmulpd  32(%r14,%rax,8), %ymm3, %ymm5
        vaddpd  %ymm4, %ymm1, %ymm1             /* accumulate dot   */
        vaddpd  %ymm5, %ymm6, %ymm6

        addq    $8, %rax
        subq    $2, %r10
        cmpq    $2, %r10
        jae     .Lpairs

/* leftover AVX block of 4 elements, if the number of blocks was odd */
.Lsingle:
        testq   %r10, %r10
        jz      .Ltail

        vmovupd (%rcx,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm4
        vaddpd  (%r13,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        vmulpd  (%r14,%rax,8), %ymm2, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $4, %rax

/* scalar tail: 0..3 remaining elements */
.Ltail:
        cmpq    %r12, %rax
        jge     .Lsum
        .p2align 4
.Lscalar:
        vmovsd  (%rcx,%rax,8), %xmm2             /* k                */
        vmovsd  (%r13,%rax,8), %xmm4             /* u[i]             */
        vmulsd  %xmm0, %xmm2, %xmm5              /* k * b[j]         */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        vmulsd  (%r14,%rax,8), %xmm2, %xmm2      /* k * c[i]         */
        vaddsd  %xmm2, %xmm7, %xmm7
        incq    %rax
        cmpq    %r12, %rax
        jl      .Lscalar

/*
 * Horizontal reduction of the dot product.  Both AVX accumulator chains
 * (ymm1 and ymm6) plus the scalar tail (xmm7) contribute here.
 */
.Lsum:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1              /* ymm1 halves      */
        vextractf128 $1, %ymm6, %xmm3
        vaddpd  %xmm3, %xmm6, %xmm6              /* ymm6 halves      */
        vaddpd  %xmm6, %xmm1, %xmm1              /* both chains      */
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1              /* lane0 = sum      */
        vaddsd  %xmm7, %xmm1, %xmm1              /* + tail sum       */
        vaddsd  (%rsi), %xmm1, %xmm1             /* + v[j]           */
        vmovsd  %xmm1, (%rsi)

        incq    %rdx                             /* next column      */
        addq    $8, %rdi
        addq    $8, %rsi
        leaq    (%rcx,%r12,8), %rcx              /* K += n elements  */
        jmp     .Lcolumn

/* ------------------------------------------------------------------ */
.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   cross_accumulate, .-cross_accumulate

        .section        .note.GNU-stack,"",@progbits
