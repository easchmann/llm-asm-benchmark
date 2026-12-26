    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve the arguments in registers that survive the inner loops. */
    movq    %rdi, %r12              /* remaining rows of C/A */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* current C row */
    movq    %r8,  %rbx              /* current A row */
    movq    %r9,  %rbp              /* B base */

    leaq    0(, %rsi, 8), %r8       /* B row stride in bytes: nj * 8 */
    leaq    0(, %rdx, 8), %r9       /* A row stride in bytes: nk * 8 */

    vbroadcastsd %xmm0, %ymm0       /* alpha in all four lanes */
    vbroadcastsd %xmm1, %ymm1       /* beta in all four lanes */

.Lgemm_row:
    xorl    %r10d, %r10d            /* j = 0 */

    /* Process sixteen columns at a time. */
.Lgemm_j16_test:
    movq    %r13, %rax
    subq    %r10, %rax              /* columns remaining */
    cmpq    $16, %rax
    jl      .Lgemm_j4_test

    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    movq    %rbx, %r11              /* &A[i][0] */
    leaq    (%rbp, %r10, 8), %rdi   /* &B[0][j] */
    movq    %r14, %rsi              /* k count */

.Lgemm_k16:
    vbroadcastsd (%r11), %ymm6

    vmulpd  0(%rdi), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  32(%rdi), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmulpd  64(%rdi), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmulpd  96(%rdi), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $8, %r11
    addq    %r8, %rdi
    decq    %rsi
    jne     .Lgemm_k16

    leaq    (%r15, %r10, 8), %rcx   /* &C[i][j] */

    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd 0(%rcx), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmovupd %ymm2, 0(%rcx)

    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd 32(%rcx), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, 32(%rcx)

    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd 64(%rcx), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd %ymm4, 64(%rcx)

    vmulpd  %ymm0, %ymm5, %ymm5
    vmovupd 96(%rcx), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, 96(%rcx)

    addq    $16, %r10
    jmp     .Lgemm_j16_test

    /* Process groups of four remaining columns. */
.Lgemm_j4_test:
    cmpq    $4, %rax
    jl      .Lgemm_scalar_test

    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %rbx, %r11
    leaq    (%rbp, %r10, 8), %rdi
    movq    %r14, %rsi

.Lgemm_k4:
    vbroadcastsd (%r11), %ymm6
    vmulpd  (%rdi), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2

    addq    $8, %r11
    addq    %r8, %rdi
    decq    %rsi
    jne     .Lgemm_k4

    leaq    (%r15, %r10, 8), %rcx
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd (%rcx), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)

    addq    $4, %r10
    movq    %r13, %rax
    subq    %r10, %rax
    jmp     .Lgemm_j4_test

    /* Scalar tail: at most three columns after the vector loops. */
.Lgemm_scalar_test:
    testq   %rax, %rax
    je      .Lgemm_row_done

    vxorpd  %xmm2, %xmm2, %xmm2
    movq    %rbx, %r11
    leaq    (%rbp, %r10, 8), %rdi
    movq    %r14, %rsi

.Lgemm_k1:
    vmovsd  (%r11), %xmm6
    vmulsd  (%rdi), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    addq    $8, %r11
    addq    %r8, %rdi
    decq    %rsi
    jne     .Lgemm_k1

    leaq    (%r15, %r10, 8), %rcx
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rcx), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)

    incq    %r10
    decq    %rax
    jmp     .Lgemm_scalar_test

.Lgemm_row_done:
    addq    %r8, %r15               /* next C row */
    addq    %r9, %rbx               /* next A row */
    decq    %r12
    jne     .Lgemm_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
