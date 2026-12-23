/*
 * gesummv - y = alpha * A * x + beta * B * x
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A (n x n, row major), rdx = B (n x n, row major),
 *   rcx = tmp (n), r8 = x (n), r9 = y (n)
 *
 * Uses AVX2 (256-bit) vector dot products, two matrices per pass over x.
 * No AVX-512, no calls to other functions.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r15
    push    %rbp

    vzeroupper

    vmovaps     %xmm0, %xmm14            /* xmm14 = alpha */
    vmovaps     %xmm1, %xmm15            /* xmm15 = beta  */

    mov     %rdi, %rbp                   /* rbp = n          */
    mov     %rdi, %rbx
    shl     $3,  %rbx                    /* rbx = rowStride  = 8*n */
    mov     %rsi, %r12                   /* r12 = A(row i)   */
    mov     %rdx, %r13                   /* r13 = B(row i)   */
    mov     %rbp, %r15                   /* r15 = rows left  */

    .p2align 4
.Lrow:
    /* accumulators: ymm8/ymm9 -> A*x , ymm10/ymm11 -> B*x  */
    vxorpd  %ymm8,   %ymm8,   %ymm8
    vxorpd  %ymm9,   %ymm9,   %ymm9
    vxorpd  %ymm10,  %ymm10,  %ymm10
    vxorpd  %ymm11,  %ymm11,  %ymm11
    vxorpd  %ymm6,   %ymm6,   %ymm6     /* scalar tail accumulators */
    vxorpd  %ymm7,   %ymm7,   %ymm7

    mov     %rbp, %r11                   /* columns left     */
    xor     %r10, %r10                   /* column offset    */

    cmp     $8, %r11
    jb      .Lchk4

    .p2align 4
.Lvec8:                                  /* 8 doubles per iteration */
    vmovupd (%r8,%r10,8),       %ymm2    /* x[j..j+3]             */
    vmovupd 32(%r8,%r10,8),     %ymm3    /* x[j+4..j+7]           */

    vmulpd  (%r12,%r10,8),      %ymm2, %ymm4   /* A[j..j+3]*x    */
    vaddpd  %ymm4, %ymm8,  %ymm8
    vmulpd  32(%r12,%r10,8),    %ymm3, %ymm5   /* A[j+4..j+7]*x  */
    vaddpd  %ymm5, %ymm9,  %ymm9

    vmulpd  (%r13,%r10,8),      %ymm2, %ymm4   /* B[j..j+3]*x    */
    vaddpd  %ymm4, %ymm10, %ymm10
    vmulpd  32(%r13,%r10,8),    %ymm3, %ymm5   /* B[j+4..j+7]*x  */
    vaddpd  %ymm5, %ymm11, %ymm11

    add     $8, %r10
    sub     $8, %r11
    cmp     $8, %r11
    jae     .Lvec8

.Lchk4:
    cmp     $4, %r11
    jb      .Lscalar

    .p2align 4
.Lvec4:                                  /* 4 doubles per iteration */
    vmovupd (%r8,%r10,8),  %ymm2
    vmulpd  (%r12,%r10,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm8,  %ymm8
    vmulpd  (%r13,%r10,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm10, %ymm10

    add     $4, %r10
    sub     $4, %r11
    cmp     $4, %r11
    jae     .Lvec4

.Lscalar:                                /* 0..3 remaining columns */
    test    %r11, %r11
    jz      .Lreduce

.Lsloop:
    vmovsd  (%r8,%r10,8),   %xmm2
    vmulsd  (%r12,%r10,8),  %xmm2, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  (%r13,%r10,8),  %xmm2, %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7

    add     $1, %r10
    sub     $1, %r11
    jnz     .Lsloop

.Lreduce:
    /* combine the two vector accumulators of each dot product */
    vaddpd  %ymm9,  %ymm8,  %ymm8
    vaddpd  %ymm11, %ymm10, %ymm10

    /* horizontal sum for A * x */
    vextractf128 $1, %ymm8, %xmm12
    vaddpd  %xmm12, %xmm8, %xmm8
    vhaddpd %xmm8,  %xmm8, %xmm8         /* low lane = row sum   */
    vaddsd  %xmm6,  %xmm8, %xmm8         /* + scalar tail        */

    /* horizontal sum for B * x */
    vextractf128 $1, %ymm10, %xmm12
    vaddpd  %xmm12, %xmm10, %xmm10
    vhaddpd %xmm10, %xmm10, %xmm10
    vaddsd  %xmm7,  %xmm10, %xmm10

    /* tmp[i] = (A x)[i] */
    vmovsd  %xmm8, (%rcx)

    /* y[i] = alpha * tmp[i] + beta * (B x)[i] */
    vmulsd  %xmm14, %xmm8,  %xmm8
    vmulsd  %xmm15, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm8,  %xmm8
    vmovsd  %xmm8, (%r9)

    /* next row */
    add     %rbx, %r12
    add     %rbx, %r13
    add     $8,   %r9
    add     $8,   %rcx
    dec     %r15
    jnz     .Lrow

    vzeroupper

    pop     %rbp
    pop     %r15
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
