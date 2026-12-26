/*  void trmv(long n, const double *L, const double *x, double *y)
 *
 *  y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]      (L row-major, lower triangle)
 *
 *  ABI: rdi = n, rsi = L, rdx = x, rcx = y
 *
 *  Only caller-saved registers are used; nothing is pushed on the stack.
 *  The plan is followed, with one performance improvement: two independent
 *  accumulators (ymm0/ymm3) are used in the vector loop so that the
 *  dependent add chain is not the bottleneck.  The vector part still stops at
 *  (i+1) & -4, i.e. it never touches columns j > i.
 */
        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        testq   %rdi, %rdi
        jle     .Lreturn            /* n >= 1 by specification, guard anyway */
        xorq    %r8, %r8            /* i = 0 */

.Lrow:
        leaq    1(%r8), %r10                /* r10 = i+1 = # of used columns  */
        movq    %r10, %r11
        andq    $-4, %r11                   /* r11 = (i+1) & -4               */
        vxorpd  %ymm0, %ymm0, %ymm0         /* accumulator 0                  */
        vxorpd  %ymm3, %ymm3, %ymm3         /* accumulator 1                  */
        xorq    %r9, %r9                    /* j = 0                          */

        /* main vector loop: 8 doubles per iteration */
        movq    %r11, %rax
        subq    $8, %rax                    /* last legal 8-block start index */
.Lloop8:
        cmpq    %rax, %r9
        jg      .Lloop8_end                 /* signed: rax may be negative    */
        vmovupd (%rsi,%r9,8),   %ymm2
        vmulpd  (%rdx,%r9,8),   %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rsi,%r9,8), %ymm1
        vmulpd  32(%rdx,%r9,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        addq    $8, %r9
        jmp     .Lloop8
.Lloop8_end:

        /* possible leftover block of 4 doubles */
        cmpq    %r11, %r9
        jae     .Lvec_end
        vmovupd (%rsi,%r9,8), %ymm2
        vmulpd  (%rdx,%r9,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r9
.Lvec_end:

        /* horizontal reduction -> scalar sum in xmm0[0] */
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0

        /* scalar tail: columns j = vector_len .. i */
.Lscalar:
        cmpq    %r10, %r9
        jae     .Lscalar_end
        vmovsd  (%rsi,%r9,8), %xmm1
        vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r9
        jmp     .Lscalar
.Lscalar_end:

        vmovsd  %xmm0, (%rcx,%r8,8)         /* y[i] = sum                     */
        leaq    (%rsi,%rdi,8), %rsi         /* advance to the next row of L   */
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lrow

.Lreturn:
        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
