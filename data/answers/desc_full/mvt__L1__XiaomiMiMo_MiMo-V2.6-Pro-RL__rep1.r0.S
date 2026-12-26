        .text
        .globl  mvt
        .type   mvt, @function

/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)   */
/* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A          */

mvt:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n (element count)      */
        movq    %rdi, %r13
        shlq    $3, %r13                /* r13 = 8*n (row stride bytes) */

/* =====================================================================
   Part 1:  x1[i] += sum_j A[i][j] * y_1[j]      (row-wise dot product)
   ===================================================================== */
        movq    %r9, %r15               /* r15 = pointer to current row */
        xorq    %r14, %r14              /* r14 = i                      */

        .p2align 4
.Lp1row:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm12, %xmm12, %xmm12 /* scalar remainder accumulator  */
        xorq    %rax, %rax              /* j = 0                        */
        movq    %r12, %r10              /* remaining elements           */

.Lp1v16:
        cmpq    $16, %r10
        jb      .Lp1v4
        vmovupd (%r15,%rax,8),     %ymm4
        vmovupd 32(%r15,%rax,8),   %ymm5
        vmovupd 64(%r15,%rax,8),   %ymm6
        vmovupd 96(%r15,%rax,8),   %ymm7
        vmovupd (%rcx,%rax,8),     %ymm8
        vmovupd 32(%rcx,%rax,8),   %ymm9
        vmovupd 64(%rcx,%rax,8),   %ymm10
        vmovupd 96(%rcx,%rax,8),   %ymm11
        vmulpd  %ymm8,  %ymm4, %ymm4
        vmulpd  %ymm9,  %ymm5, %ymm5
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $16, %rax
        subq    $16, %r10
        jmp     .Lp1v16

.Lp1v4:
        cmpq    $4, %r10
        jb      .Lp1v1
        vmovupd (%r15,%rax,8), %ymm4
        vmovupd (%rcx,%rax,8), %ymm8
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        subq    $4, %r10
        jmp     .Lp1v4

.Lp1v1:
        testq   %r10, %r10
        jz      .Lp1reduce
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  (%rcx,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm12, %xmm12
        incq    %rax
        decq    %r10
        jmp     .Lp1v1

.Lp1reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm1, %xmm0, %xmm0     /* xmm0[0] = full vector sum    */
        vaddsd  %xmm12, %xmm0, %xmm0
        vaddsd  (%rsi,%r14,8), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi,%r14,8)    /* x1[i] += sum                 */

        addq    %r13, %r15              /* next row of A                */
        incq    %r14
        cmpq    %r12, %r14
        jb      .Lp1row

/* =====================================================================
   Part 2:  x2[i] += sum_j A[j][i] * y_2[j]
   Accumulate 48 output columns at a time (12 ymm accumulators), walking
   the rows of A row-wise.  The accumulators live in registers for the
   whole row loop, so x2 is only touched once per block.
   ===================================================================== */
        xorq    %r14, %r14              /* i0 = first column of block   */

        .p2align 4
.Lp2block:
        movq    %r12, %r10
        subq    %r14, %r10              /* remaining columns            */
        cmpq    $48, %r10
        jae     .Lp2full
        cmpq    $4, %r10
        jae     .Lp2vec4
        testq   %r10, %r10
        jne     .Lp2scalar
        jmp     .Lp2done

        .p2align 4
.Lp2full:
        leaq    (%r9,%r14,8), %r15      /* A(0, i0)                     */
        vxorpd  %ymm0,  %ymm0,  %ymm0
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm4,  %ymm4,  %ymm4
        vxorpd  %ymm5,  %ymm5,  %ymm5
        vxorpd  %ymm6,  %ymm6,  %ymm6
        vxorpd  %ymm7,  %ymm7,  %ymm7
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        xorq    %rax, %rax

        .p2align 4
.Lp2fullrow:
        vbroadcastsd (%r8,%rax,8), %ymm12
        vmulpd  (%r15),   %ymm12, %ymm15
        vaddpd  %ymm15,   %ymm0,  %ymm0
        vmulpd  32(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,   %ymm1,  %ymm1
        vmulpd  64(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,   %ymm2,  %ymm2
        vmulpd  96(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,   %ymm3,  %ymm3
        vmulpd  128(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,    %ymm4,  %ymm4
        vmulpd  160(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,    %ymm5,  %ymm5
        vmulpd  192(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,    %ymm6,  %ymm6
        vmulpd  224(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,    %ymm7,  %ymm7
        vmulpd  256(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,    %ymm8,  %ymm8
        vmulpd  288(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,    %ymm9,  %ymm9
        vmulpd  320(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,    %ymm10, %ymm10
        vmulpd  352(%r15), %ymm12, %ymm15
        vaddpd  %ymm15,    %ymm11, %ymm11
        addq    %r13, %r15
        incq    %rax
        cmpq    %r12, %rax
        jb      .Lp2fullrow

        vaddpd  (%rdx,%r14,8),   %ymm0,  %ymm0
        vmovupd %ymm0, (%rdx,%r14,8)
        vaddpd  32(%rdx,%r14,8),  %ymm1,  %ymm1
        vmovupd %ymm1, 32(%rdx,%r14,8)
        vaddpd  64(%rdx,%r14,8),  %ymm2,  %ymm2
        vmovupd %ymm2, 64(%rdx,%r14,8)
        vaddpd  96(%rdx,%r14,8),  %ymm3,  %ymm3
        vmovupd %ymm3, 96(%rdx,%r14,8)
        vaddpd  128(%rdx,%r14,8), %ymm4,  %ymm4
        vmovupd %ymm4, 128(%rdx,%r14,8)
        vaddpd  160(%rdx,%r14,8), %ymm5,  %ymm5
        vmovupd %ymm5, 160(%rdx,%r14,8)
        vaddpd  192(%rdx,%r14,8), %ymm6,  %ymm6
        vmovupd %ymm6, 192(%rdx,%r14,8)
        vaddpd  224(%rdx,%r14,8), %ymm7,  %ymm7
        vmovupd %ymm7, 224(%rdx,%r14,8)
        vaddpd  256(%rdx,%r14,8), %ymm8,  %ymm8
        vmovupd %ymm8, 256(%rdx,%r14,8)
        vaddpd  288(%rdx,%r14,8), %ymm9,  %ymm9
        vmovupd %ymm9, 288(%rdx,%r14,8)
        vaddpd  320(%rdx,%r14,8), %ymm10, %ymm10
        vmovupd %ymm10, 320(%rdx,%r14,8)
        vaddpd  352(%rdx,%r14,8), %ymm11, %ymm11
        vmovupd %ymm11, 352(%rdx,%r14,8)

        addq    $48, %r14
        jmp     .Lp2block

        .p2align 4
.Lp2vec4:
        leaq    (%r9,%r14,8), %r15
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
.Lp2vec4row:
        vbroadcastsd (%r8,%rax,8), %ymm12
        vmulpd  (%r15), %ymm12, %ymm15
        vaddpd  %ymm15, %ymm0, %ymm0
        addq    %r13, %r15
        incq    %rax
        cmpq    %r12, %rax
        jb      .Lp2vec4row
        vaddpd  (%rdx,%r14,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%r14,8)
        addq    $4, %r14
        jmp     .Lp2block

        .p2align 4
.Lp2scalar:
        leaq    (%r9,%r14,8), %r15
        vxorpd  %xmm12, %xmm12, %xmm12
        xorq    %rax, %rax
.Lp2srow:
        cmpq    %r12, %rax
        jae     .Lp2sstore
        vmovsd  (%r8,%rax,8), %xmm13
        vmulsd  (%r15), %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        addq    %r13, %r15
        incq    %rax
        jmp     .Lp2srow
.Lp2sstore:
        vaddsd  (%rdx,%r14,8), %xmm12, %xmm12
        vmovsd  %xmm12, (%rdx,%r14,8)
        incq    %r14
        decq    %r10
        jne     .Lp2scalar
        jmp     .Lp2done

.Lp2done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
