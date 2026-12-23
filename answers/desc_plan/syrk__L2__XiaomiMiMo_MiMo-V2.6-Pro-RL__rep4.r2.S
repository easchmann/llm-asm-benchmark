/*
 * syrk: C = alpha * A * A^T + beta * C  on the lower triangle of C (j <= i).
 *       The strictly upper triangle of C is left untouched.
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * System V AMD64: n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx
 * C is n x n row-major, A is n x m row-major, 8 bytes per double.
 *
 * AVX2 only (no AVX-512, no FMA), unaligned loads/stores, no calls.
 *
 * NOTE on the k-tail: a VEX-encoded scalar op (vaddsd / vmulsd) zeroes
 * lanes 1..3 of its destination YMM register.  Therefore the vector
 * accumulators are folded and horizontally reduced to a scalar in lane 0
 * *before* the scalar tail adds anything into them.
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4,,15
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* register set-up (see plan) */
        movq    %rdx, %r12              /* r12 = C  = &C[0][0]             */
        movq    %rcx, %r13              /* r13 = A  = &A[0][0]             */
        leaq    (,%rdi,8), %r14         /* r14 = SC = 8*n (C row stride)   */
        leaq    (,%rsi,8), %r15         /* r15 = SA = 8*m (A row stride)   */
        movq    %r15, %rsi              /* rsi = Kbytes = 8*(m & ~7)       */
        andq    $-64, %rsi
        vmovapd %xmm0, %xmm14           /* alpha                           */
        vmovapd %xmm1, %xmm15           /* beta                            */

        xorl    %ebx, %ebx              /* i = 0                           */
        movq    %r13, %rcx              /* rcx = PAI = &A[i][0]            */

/*
 * outer loop: i = 0 .. n-1
 */
.Lrow:
        leaq    (%r12,%rbx,8), %rbp     /* rbp = PCEND = &C[i][i]          */
        movq    %r13, %rax              /* rax = PA0 = &A[j0][0], j0 = 0   */
        movq    %r12, %rdx              /* rdx = PCJ = &C[i][j0]           */

        /*
         * blocks of 4 columns of row i while j0+3 <= i
         */
.Lblk_test:
        leaq    24(%rdx), %r11          /* &C[i][j0+3]                     */
        cmpq    %rbp, %r11
        ja      .Lsg_test               /* j0+3 > i -> tail columns        */

        leaq    (%rax,%r15), %r8        /* PA1 = PA0 + 1*SA                */
        leaq    (%rax,%r15,2), %r9      /* PA2 = PA0 + 2*SA                */
        leaq    (%r8,%r15,2), %r10      /* PA3 = PA0 + 3*SA                */

        /* ---- 4-output kernel: rows PAI, PA0..PA3 ------------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %ymm6, %ymm6, %ymm6
        vpxor   %ymm7, %ymm7, %ymm7
        xorl    %r11d, %r11d            /* k byte offset = 0               */

.Lbl_k:
        cmpq    %rsi, %r11
        jae     .Lbl_red
        /* chunk k = kk..kk+3 -> accumulators 0..3 */
        vmovupd (%rcx,%r11), %ymm8
        vmovupd (%rax,%r11), %ymm9
        vmovupd (%r8,%r11), %ymm10
        vmovupd (%r9,%r11), %ymm11
        vmovupd (%r10,%r11), %ymm12
        vmulpd  %ymm9, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm0, %ymm0
        vmulpd  %ymm10, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm1, %ymm1
        vmulpd  %ymm11, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm2, %ymm2
        vmulpd  %ymm12, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm3, %ymm3
        /* chunk k = kk+4..kk+7 -> accumulators 4..7 */
        vmovupd 32(%rcx,%r11), %ymm8
        vmovupd 32(%rax,%r11), %ymm9
        vmovupd 32(%r8,%r11), %ymm10
        vmovupd 32(%r9,%r11), %ymm11
        vmovupd 32(%r10,%r11), %ymm12
        vmulpd  %ymm9, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm4, %ymm4
        vmulpd  %ymm10, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm5, %ymm5
        vmulpd  %ymm11, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm6, %ymm6
        vmulpd  %ymm12, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7
        addq    $64, %r11
        jmp     .Lbl_k

        /* fold group B into group A and reduce each accumulator to a
           scalar in lane 0  (do this BEFORE the scalar tail, because VEX
           scalar ops would otherwise wipe out lanes 1..3)              */
.Lbl_red:
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        vhaddpd %ymm0, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm13
        vaddsd  %xmm13, %xmm0, %xmm0
        vhaddpd %ymm1, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm13
        vaddsd  %xmm13, %xmm1, %xmm1
        vhaddpd %ymm2, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm13
        vaddsd  %xmm13, %xmm2, %xmm2
        vhaddpd %ymm3, %ymm3, %ymm3
        vextractf128 $1, %ymm3, %xmm13
        vaddsd  %xmm13, %xmm3, %xmm3

        /* scalar tail: k = K8 .. m-1, added into lane 0 of ymm0..3 */
.Lbl_tail:
        cmpq    %r15, %r11
        jae     .Lbl_fin
        vmovsd  (%rcx,%r11), %xmm8
        vmovsd  (%rax,%r11), %xmm9
        vmovsd  (%r8,%r11), %xmm10
        vmovsd  (%r9,%r11), %xmm11
        vmovsd  (%r10,%r11), %xmm12
        vmulsd  %xmm9, %xmm8, %xmm13
        vaddsd  %xmm13, %xmm0, %xmm0
        vmulsd  %xmm10, %xmm8, %xmm13
        vaddsd  %xmm13, %xmm1, %xmm1
        vmulsd  %xmm11, %xmm8, %xmm13
        vaddsd  %xmm13, %xmm2, %xmm2
        vmulsd  %xmm12, %xmm8, %xmm13
        vaddsd  %xmm13, %xmm3, %xmm3
        addq    $8, %r11
        jmp     .Lbl_tail

.Lbl_fin:
        /* C[i][j0..j0+3] = alpha*dot + beta*C */
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  (%rdx), %xmm9
        vmulsd  %xmm15, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        vmulsd  %xmm14, %xmm1, %xmm1
        vmovsd  8(%rdx), %xmm9
        vmulsd  %xmm15, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm1, %xmm1
        vmovsd  %xmm1, 8(%rdx)
        vmulsd  %xmm14, %xmm2, %xmm2
        vmovsd  16(%rdx), %xmm9
        vmulsd  %xmm15, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm2, %xmm2
        vmovsd  %xmm2, 16(%rdx)
        vmulsd  %xmm14, %xmm3, %xmm3
        vmovsd  24(%rdx), %xmm9
        vmulsd  %xmm15, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm3, %xmm3
        vmovsd  %xmm3, 24(%rdx)

        addq    $32, %rdx               /* next 4 columns of C[i]         */
        leaq    (%rax,%r15,4), %rax     /* next 4 rows of A               */
        jmp     .Lblk_test

        /*
         * remaining columns j = 4*floor((i+1)/4) .. i  (single output)
         */
.Lsg_test:
        cmpq    %rbp, %rdx
        ja      .Lrow_next

        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm4, %ymm4, %ymm4
        xorl    %r11d, %r11d

.Lsg_k:
        cmpq    %rsi, %r11
        jae     .Lsg_red
        vmovupd (%rcx,%r11), %ymm8
        vmovupd (%rax,%r11), %ymm9
        vmulpd  %ymm9, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm0, %ymm0
        vmovupd 32(%rcx,%r11), %ymm8
        vmovupd 32(%rax,%r11), %ymm9
        vmulpd  %ymm9, %ymm8, %ymm13
        vaddpd  %ymm13, %ymm4, %ymm4
        addq    $64, %r11
        jmp     .Lsg_k

        /* fold and reduce BEFORE the scalar tail (see note above) */
.Lsg_red:
        vaddpd  %ymm4, %ymm0, %ymm0
        vhaddpd %ymm0, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm13
        vaddsd  %xmm13, %xmm0, %xmm0

.Lsg_tail:
        cmpq    %r15, %r11
        jae     .Lsg_fin
        vmovsd  (%rcx,%r11), %xmm8
        vmovsd  (%rax,%r11), %xmm9
        vmulsd  %xmm9, %xmm8, %xmm13
        vaddsd  %xmm13, %xmm0, %xmm0
        addq    $8, %r11
        jmp     .Lsg_tail

.Lsg_fin:
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  (%rdx), %xmm9
        vmulsd  %xmm15, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)

        addq    $8, %rdx                /* next column of C[i]            */
        addq    %r15, %rax              /* next row of A                  */
        jmp     .Lsg_test

.Lrow_next:
        addq    %r14, %r12              /* PCROW += SC                    */
        addq    %r15, %rcx              /* PAI   += SA                    */
        incq    %rbx                    /* i++                            */
        cmpq    %rdi, %rbx
        jl      .Lrow

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
