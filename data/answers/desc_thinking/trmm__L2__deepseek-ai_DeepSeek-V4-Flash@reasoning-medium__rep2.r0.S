/* trmm: computes B = alpha * A^T * B, where A is unit lower triangular
   m and n are runtime, A and B are row-major, doubles. */

    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmovapd %xmm0, %xmm5        /* xmm5 = alpha */

    movq    %rdi, %r12          /* r12 = m */
    movq    %rsi, %r13          /* r13 = n */
    movq    %rdx, %r14          /* r14 = A */
    movq    %rcx, %r15          /* r15 = B */

    leaq    (,%r13,8), %r11     /* r11 = n * sizeof(double) */

    xorq    %rbx, %rbx          /* i = 0 */

.Louter:
    cmpq    %r12, %rbx
    jge     .Ldone

    /* r10 = B + i*n*8 = address of row i */
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r15, %rax
    movq    %rax, %r10

    /* j = i+1 */
    leaq    1(%rbx), %rbp
    cmpq    %r12, %rbp
    jge     .Lscale_row

.Linner:
    /* r9 = B + j*n*8 = address of row j */
    movq    %rbp, %rax
    imulq   %r11, %rax
    addq    %r15, %rax
    movq    %rax, %r9

    /* Load A[j][i] and broadcast to ymm1 */
    movq    %rbp, %rax
    imulq   %r12, %rax          /* j*m */
    addq    %rbx, %rax          /* j*m + i */
    shlq    $3, %rax             /* *8 */
    vbroadcastsd (%r14,%rax), %ymm1

    /* Process columns in chunks of 4 */
    xorq    %r8, %r8            /* k = 0 */
    movq    %r13, %rdx
    shrq    $2, %rdx
    testq   %rdx, %rdx
    jz      .Ltail

.Lchunk:
    vmovupd (%r9,%r8,8), %ymm2  /* B_j[k..k+3] */
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r10,%r8,8), %ymm3  /* B_i[k..k+3] */
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%r8,8)

    addq    $4, %r8
    decq    %rdx
    jnz     .Lchunk

.Ltail:
    /* Scalar tail for remaining columns (n % 4) */
    movq    %r13, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Lnext_j

.Ltail_loop:
    movsd   (%r9,%r8,8), %xmm2  /* B_j[k] */
    vmulsd  %xmm1, %xmm2, %xmm2
    addsd   (%r10,%r8,8), %xmm2
    movsd   %xmm2, (%r10,%r8,8)
    incq    %r8
    decq    %rdx
    jnz     .Ltail_loop

.Lnext_j:
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .Linner

.Lscale_row:
    /* Multiply entire row i by alpha */
    vbroadcastsd %xmm5, %ymm4
    xorq    %r8, %r8
    movq    %r13, %rdx
    shrq    $2, %rdx
    testq   %rdx, %rdx
    jz      .Lscale_tail

.Lscale_chunk:
    vmovupd (%r10,%r8,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%r8,8)
    addq    $4, %r8
    decq    %rdx
    jnz     .Lscale_chunk

.Lscale_tail:
    movq    %r13, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Lnext_i

.Lscale_tail_loop:
    movsd   (%r10,%r8,8), %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    movsd   %xmm2, (%r10,%r8,8)
    incq    %r8
    decq    %rdx
    jnz     .Lscale_tail_loop

.Lnext_i:
    incq    %rbx
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   trmm, .-trmm
