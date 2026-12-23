/* ---------------------------------------------------------------------------
   void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A);

   A is an n x n matrix, row major: A[i*n + j].
   x1[i] += sum_j A[i*n + j] * y_1[j]
   x2[i] += sum_j A[j*n + i] * y_2[j]

   System V AMD64 ABI:
        rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

   GNU assembler, AT&T syntax, x86-64 Linux.  Uses SSE2/AVX/AVX2 only.
   --------------------------------------------------------------------------- */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* r15 = n                       */
        movq    %rdx, %r12              /* r12 = x2                      */
        movq    %r8,  %r13              /* r13 = y_2                     */
        movq    %r9,  %r14              /* r14 = A                       */

        movq    %r15, %r11
        salq    $3, %r11                /* r11 = 8*n (row stride of A)   */

/* ==================== PASS 1 : x1[i] += sum_j A[i][j]*y_1[j] ============ */

        movq    %r15, %rdi              /* rdi = rows left               */
        movq    %r14, %r9               /* r9  = &A[i][0]                */
.Lrow:
        vxorpd  %ymm4, %ymm4, %ymm4     /* four 4-lane accumulators      */
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm10, %xmm10, %xmm10  /* scalar tail accumulator       */

        movq    %r9, %r10               /* r10 = &A[i][j]                */
        movq    %rcx, %rdx              /* rdx = &y_1[j]                 */
        movq    %r15, %rax              /* rax = j elements left         */

        /* ---- 16 elements per iteration ---- */
.L1top:
        cmpq    $16, %rax
        jl      .L1end
        vmovupd (%r10), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd 32(%r10), %ymm0
        vmovupd 32(%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        vmovupd 64(%r10), %ymm0
        vmovupd 64(%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd 96(%r10), %ymm0
        vmovupd 96(%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm7, %ymm7
        addq    $128, %r10
        addq    $128, %rdx
        subq    $16, %rax
        jmp     .L1top
.L1end:

        /* ---- 4 elements per iteration ---- */
.L2top:
        cmpq    $4, %rax
        jl      .L2end
        vmovupd (%r10), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $32, %r10
        addq    $32, %rdx
        subq    $4, %rax
        jmp     .L2top
.L2end:

        /* ---- scalar tail, 0..3 elements ---- */
.L3top:
        cmpq    $1, %rax
        jl      .L3end
        vmovsd  (%r10), %xmm0
        vmulsd  (%rdx), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm10, %xmm10
        addq    $8, %r10
        addq    $8, %rdx
        subq    $1, %rax
        jmp     .L3top
.L3end:

        /* ---- horizontal reduction + update of x1[i] ---- */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm9
        vaddpd  %xmm9, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm9
        vaddsd  %xmm9, %xmm4, %xmm4
        vaddsd  %xmm10, %xmm4, %xmm4

        vaddsd  (%rsi), %xmm4, %xmm0
        vmovsd  %xmm0, (%rsi)

        addq    $8, %rsi
        addq    %r11, %r9
        subq    $1, %rdi
        jnz     .Lrow

/* ==================== PASS 2 : x2[i] += sum_j A[j][i]*y_2[j] ============ */

        movq    %r15, %rdi              /* rdi = columns left            */
        movq    %r14, %r10              /* r10 = &A[0][i0]               */

/* ---- 4 column block ---- */
.Lcol4:
        cmpq    $4, %rdi
        jl      .Lcol2

        vxorpd  %ymm4, %ymm4, %ymm4     /* accumulators for j, j+1,      */
        vxorpd  %ymm5, %ymm5, %ymm5     /* j+2, j+3                      */
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        movq    %r10, %r9               /* r9  = &A[j][i0]               */
        movq    %r13, %rdx              /* rdx = &y_2[j]                 */
        movq    %r15, %rax              /* rax = j elements left         */

        /* 4 j per iteration */
.Lj1top:
        cmpq    $4, %rax
        jl      .Lj1end

        movq    %r9, %rcx               /* rcx = row cursor (j, j+1, ...) */

        vmovupd (%rcx), %ymm0           /* A[j]     */
        vbroadcastsd (%rdx), %ymm1      /* y_2[j]   */
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    %r11, %rcx

        vmovupd (%rcx), %ymm0           /* A[j+1]   */
        vbroadcastsd 8(%rdx), %ymm1     /* y_2[j+1] */
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    %r11, %rcx

        vmovupd (%rcx), %ymm0           /* A[j+2]   */
        vbroadcastsd 16(%rdx), %ymm1    /* y_2[j+2] */
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        addq    %r11, %rcx

        vmovupd (%rcx), %ymm0           /* A[j+3]   */
        vbroadcastsd 24(%rdx), %ymm1    /* y_2[j+3] */
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm7, %ymm7
        addq    %r11, %rcx

        movq    %rcx, %r9               /* r9 = &A[j+4][i0]              */
        addq    $32, %rdx
        subq    $4, %rax
        jmp     .Lj1top
.Lj1end:

        /* single j per iteration */
.Lj2top:
        cmpq    $1, %rax
        jl      .Lj2end
        vmovupd (%r9), %ymm0
        vbroadcastsd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    %r11, %r9
        addq    $8, %rdx
        subq    $1, %rax
        jmp     .Lj2top
.Lj2end:

        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  (%r12), %ymm4, %ymm4
        vmovupd %ymm4, (%r12)

        addq    $32, %r12
        addq    $32, %r10
        subq    $4, %rdi
        jmp     .Lcol4

/* ---- 2 column block ---- */
.Lcol2:
        cmpq    $2, %rdi
        jl      .Lcol1

        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5

        movq    %r10, %r9
        movq    %r13, %rdx
        movq    %r15, %rax

        /* 2 j per iteration */
.Lk1top:
        cmpq    $2, %rax
        jl      .Lk1end
        vmovupd (%r9), %xmm0
        vmovddup (%rdx), %xmm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4

        vmovupd (%r9,%r11), %xmm0
        vmovddup 8(%rdx), %xmm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5

        leaq    (%r9,%r11,2), %r9
        addq    $16, %rdx
        subq    $2, %rax
        jmp     .Lk1top
.Lk1end:

        /* single j per iteration */
.Lk2top:
        cmpq    $1, %rax
        jl      .Lk2end
        vmovupd (%r9), %xmm0
        vmovddup (%rdx), %xmm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    %r11, %r9
        addq    $8, %rdx
        subq    $1, %rax
        jmp     .Lk2top
.Lk2end:

        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  (%r12), %ymm4, %ymm4
        vmovupd %ymm4, (%r12)

        addq    $16, %r12
        addq    $16, %r10
        subq    $2, %rdi
        /* falls through to the 1-column test (rdi is 0 or 1 here) */

/* ---- 1 column block ---- */
.Lcol1:
        cmpq    $1, %rdi
        jl      .Ldone

        vxorpd  %xmm4, %xmm4, %xmm4
        movq    %r10, %r9
        movq    %r13, %rdx
        movq    %r15, %rax              /* n >= 1, loop is safe          */

.Lm1top:
        vmovsd  (%r9), %xmm0
        vmulsd  (%rdx), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        addq    %r11, %r9
        addq    $8, %rdx
        subq    $1, %rax
        jnz     .Lm1top

        vaddsd  (%r12), %xmm4, %xmm4
        vmovsd  %xmm4, (%r12)

/* ---------------------------- epilogue ------------------------------- */
.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        vzeroupper
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
