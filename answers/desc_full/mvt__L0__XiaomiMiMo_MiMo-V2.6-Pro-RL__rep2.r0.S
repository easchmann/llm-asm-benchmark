/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * x1[i] += sum_j A[i*n + j] * y_1[j];
 * x2[i] += sum_j A[j*n + i] * y_2[j];
 *
 * System V AMD64: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 *
 * Part 1 is done as a row-wise dot product (A rows are contiguous),
 * vectorised over j with 4 independent accumulators.
 * Part 2 is done as row-wise axpy's  x2 += y_2[j] * A[j, :]  which keeps the
 * A[...] -= y_2[...] access pattern sequential and updates each x2[i] in
 * exactly the order j = 0 .. n-1 (same as the reference code).
 */
        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r14
        pushq   %r15

        leaq    (,%rdi,8), %rbx          /* rbx = n*8 (row stride in bytes) */
        movq    %rdx, %r12               /* r12 = x2 base                   */
        movq    %rcx, %r14               /* r14 = y_1 base                  */
        movq    %r8,  %r15               /* r15 = y_2 base                  */
        /* r9 = A base (kept for the whole function)                         */
        movq    %rdi, %r8                /* r8 = row counter                */
        movq    %r9,  %rdx               /* rdx = running A row pointer     */

        /* ---------------- x1[i] += sum_j A[i][j] * y_1[j] ---------------- */
.Lrow1:
        movq    %r14, %rcx               /* y_1 pointer for this row        */
        movq    %rdx, %rax               /* A[i][0]                         */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8      /* scalar tail accumulator         */
        movq    %rbx, %r10               /* bytes left in this row          */

.Lv4:                                   /* 4 vectors (128 bytes) per step  */
        cmpq    $128, %r10
        jb      .Lv1
        vmovupd (%rax),       %ymm4
        vmovupd 32(%rax),     %ymm5
        vmovupd 64(%rax),     %ymm6
        vmovupd 96(%rax),     %ymm7
        vmovupd (%rcx),       %ymm9
        vmovupd 32(%rcx),     %ymm10
        vmovupd 64(%rcx),     %ymm11
        vmovupd 96(%rcx),     %ymm12
        vmulpd  %ymm9,  %ymm4, %ymm4
        vmulpd  %ymm10, %ymm5, %ymm5
        vmulpd  %ymm11, %ymm6, %ymm6
        vmulpd  %ymm12, %ymm7, %ymm7
        vaddpd  %ymm4,  %ymm0, %ymm0
        vaddpd  %ymm5,  %ymm1, %ymm1
        vaddpd  %ymm6,  %ymm2, %ymm2
        vaddpd  %ymm7,  %ymm3, %ymm3
        addq    $128, %rax
        addq    $128, %rcx
        subq    $128, %r10
        jmp     .Lv4

.Lv1:                                   /* one vector (32 bytes) per step  */
        cmpq    $32, %r10
        jb      .Lsc1
        vmovupd (%rax), %ymm4
        vmovupd (%rcx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rcx
        subq    $32, %r10
        jmp     .Lv1

.Lsc1:                                  /* 0 / 1 / 2 / 3 leftover elements */
        testq   %r10, %r10
        jz      .Lf1
.Lsc1l:
        vmovsd  (%rax), %xmm4
        vmulsd  (%rcx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %rax
        addq    $8, %rcx
        subq    $8, %r10
        jnz     .Lsc1l

.Lf1:                                   /* horizontal reduction            */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vshufpd $1, %xmm0, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0
        vaddsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi                 /* x1++                            */
        addq    %rbx, %rdx               /* next A row                      */
        decq    %r8
        jnz     .Lrow1

        /* ---------------- x2[i] += sum_j A[j][i] * y_2[j] ---------------- */
        movq    %r15, %rcx               /* y_2 pointer                     */
        movq    %r9,  %rdx               /* A row pointer (j = 0)           */
        movq    %rdi, %r8                /* j = n ... 1                     */

.Lj2:
        vmovsd       (%rcx), %xmm6       /* scalar  y_2[j]                  */
        vbroadcastsd (%rcx), %ymm5       /* vector  y_2[j]                  */
        movq    %r12, %rsi               /* x2 pointer                      */
        movq    %rdx, %rax               /* A[j][0]                         */
        movq    %rbx, %r10               /* bytes left in column set        */

.Li64:                                  /* 8 columns per step              */
        cmpq    $64, %r10
        jb      .Li32
        vmovupd (%rax),   %ymm0
        vmovupd 32(%rax), %ymm1
        vmulpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm1, %ymm1
        vmovupd (%rsi),   %ymm2
        vmovupd 32(%rsi), %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm1, 32(%rsi)
        addq    $64, %rax
        addq    $64, %rsi
        subq    $64, %r10
        jmp     .Li64

.Li32:                                  /* 4 columns per step              */
        cmpq    $32, %r10
        jb      .Lsc2
        vmovupd (%rax), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd (%rsi), %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rax
        addq    $32, %rsi
        subq    $32, %r10
        jmp     .Li32

.Lsc2:                                  /* 0 / 1 / 2 / 3 leftover columns  */
        testq   %r10, %r10
        jz      .Lnxt
.Lsc2l:
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vaddsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rax
        addq    $8, %rsi
        subq    $8, %r10
        jnz     .Lsc2l

.Lnxt:
        addq    %rbx, %rdx               /* next A row                      */
        addq    $8, %rcx                 /* y_2++                           */
        decq    %r8
        jnz     .Lj2

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r12
        popq    %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
