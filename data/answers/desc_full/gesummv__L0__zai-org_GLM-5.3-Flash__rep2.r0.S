# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64, GNU assembler, AT&T syntax.
# ymm2/ymm9 : accumulators for A-row * x
# ymm3/ymm10: accumulators for B-row * x
# Tail handled scalar; output y[i] = alpha*sumA + beta*sumB, tmp[i] = sumA.

    .text
    .globl gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    pushq   %rbx
    pushq   %r12
    leaq    (,%rdi,8), %r12          /* r12 = 8*n (bytes per row) */
    leaq    -63(%r12), %rbx          /* limit for the 8-wide vector loop */

    movq    %r9,  %rsi               /* rsi = x */
    movq    24(%rsp), %r10           /* r10 = y (7th stack argument) */
    movq    %rdi, %r11               /* row counter */

.Lrow_loop:
    /* zero accumulators */
    vxorpd  %ymm2,  %ymm2,  %ymm2
    vxorpd  %ymm3,  %ymm3,  %ymm3
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm8,  %ymm8,  %ymm8   /* scalar tail accumulator (A) */
    vxorpd  %ymm15, %ymm15, %ymm15  /* scalar tail accumulator (B) */
    xorl    %eax, %eax

    /* ---- 8 elements per iteration (two AVX chunks) ---- */
.Lvec8:
    vmovupd (%rsi,%rax), %ymm7              /* x[j..j+3], x[j+4..j+7] */
    vmulpd  (%rdx,%rax), %ymm7, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  32(%rdx,%rax), %ymm7, %ymm5
    vaddpd  %ymm5, %ymm9, %ymm9
    vmulpd  (%rcx,%rax), %ymm7, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    vmulpd  32(%rcx,%rax), %ymm7, %ymm6
    vaddpd  %ymm6, %ymm10, %ymm10
    addq    $64, %rax
    cmpq    %rbx, %rax
    jl      .Lvec8

    /* ---- scalar tail (0..7 elements) ---- */
.Ltail:
    cmpq    %r12, %rax
    jae     .Lhsum
    vmovsd  (%rdx,%rax), %xmm7
    vmulsd  (%rsi,%rax), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  (%rcx,%rax), %xmm7
    vmulsd  (%rsi,%rax), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm15, %xmm15
    addq    $8, %rax
    jmp     .Ltail

    /* ---- horizontal reduction & final combine ---- */
.Lhsum:
    vaddpd  %ymm9,  %ymm2,  %ymm2           /* complete A row sum (4 lanes) */
    vaddpd  %ymm10, %ymm3,  %ymm3           /* complete B row sum (4 lanes) */

    vhaddpd %ymm2, %ymm2, %ymm2             /* {a0+a1, a0+a1, a2+a3, a2+a3} */
    vextractf128 $1, %ymm2, %xmm4
    vextractf128 $0, %ymm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5             /* xmm5 = tmp[i] (sumA) */
    vhaddpd %ymm3, %ymm3, %ymm3
    vextractf128 $1, %ymm3, %xmm4
    vextractf128 $0, %ymm3, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6             /* xmm6 = sumB */

    vaddsd  %xmm8,  %xmm5,  %xmm5           /* add scalar tail (A) */
    vaddsd  %xmm15, %xmm6,  %xmm6           /* add scalar tail (B) */

    vmovsd  %xmm5, (%r8)                    /* tmp[i] = sumA */
    addq    $8, %r8

    vmulsd  %xmm5, %xmm0, %xmm7             /* alpha * sumA */
    vmulsd  %xmm6, %xmm1, %xmm4             /* beta  * sumB */
    vaddsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, (%r10)                   /* y[i] = alpha*sumA + beta*sumB */
    addq    $8, %r10

    addq    %r12, %rdx                      /* advance A to next row */
    addq    %r12, %rcx                      /* advance B to next row */
    subq    $1, %r11
    jne     .Lrow_loop

    popq    %r12
    popq    %rbx
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
