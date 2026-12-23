/* syrk: C = alpha*A*A^T + beta*C on the lower triangle of C.
 *
 * System V AMD64 arguments:
 *   rdi  = n
 *   rsi  = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx  = C (n x n, row-major, lower triangle updated in place)
 *   rcx  = A (n x m, row-major, read-only)
 *
 * Register allocation inside the body:
 *   r8    = i                       r12  = &C row i
 *   r9    = j                       r13  = A row stride  (8*m)
 *   r10   = &A row i                r15  = C row stride  (8*n)
 *   r11   = &A row j                r14  = byte offset into the A rows
 *   rbx   = vector-block count, then scalar-tail count
 *   rax   = scratch (C(i,j) address)
 *   xmm14 = alpha, xmm15 = beta
 *   ymm2/xmm2 = dot-product accumulator
 */

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmovsd  %xmm0, %xmm0, %xmm14          /* preserve alpha */
    vmovsd  %xmm1, %xmm1, %xmm15          /* preserve beta  */

    leaq    0(,%rsi,8), %r13              /* A row stride: 8*m */
    leaq    0(,%rdi,8), %r15              /* C row stride: 8*n */

    xorl    %r8d, %r8d                    /* i = 0 */
    movq    %rcx, %r10                    /* r10 = &A row 0 */
    movq    %rdx, %r12                    /* r12 = &C row 0 */

.Lsyrk_outer:
    cmpq    %rdi, %r8                     /* while (i < n) */
    jae     .Lsyrk_done

    xorl    %r9d, %r9d                    /* j = 0 */
    movq    %rcx, %r11                    /* r11 = &A row 0 */

.Lsyrk_tri:
    cmpq    %r8, %r9                      /* while (j <= i) */
    ja      .Lsyrk_row_done

    /* ---- dot product: <A row i, A row j>, length m -------------------- */
    vxorpd  %ymm2, %ymm2, %ymm2           /* 4-lane accumulator = 0 */
    xorl    %r14d, %r14d                  /* byte offset = 0 */
    movq    %rsi, %rbx
    shrq    $2, %rbx                      /* q = floor(m/4) blocks */

.Lsyrk_vec:
    testq   %rbx, %rbx
    je      .Lsyrk_reduce
    vmovupd (%r10,%r14), %ymm3            /* A(i, 4p..4p+3) */
    vmovupd (%r11,%r14), %ymm4            /* A(j, 4p..4p+3) */
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %r14
    decq    %rbx
    jmp     .Lsyrk_vec

.Lsyrk_reduce:
    /* horizontal sum of ymm2 into low lane of xmm2 */
    vextractf128 $1, %ymm2, %xmm3         /* high 128 bits */
    vaddpd  %xmm3, %xmm2, %xmm2           /* lanes 0+2, 1+3 */
    vunpckhpd %xmm2, %xmm2, %xmm4         /* high scalar -> low */
    vaddsd  %xmm4, %xmm2, %xmm2

    /* ---- scalar tail: m mod 4 elements -------------------------------- */
    movq    %rsi, %rbx
    andq    $3, %rbx                      /* r = m % 4 */

.Lsyrk_tail:
    testq   %rbx, %rbx
    je      .Lsyrk_update
    vmovsd  (%r10,%r14), %xmm3            /* A(i,k) */
    vmovsd  (%r11,%r14), %xmm4            /* A(j,k) */
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %r14
    decq    %rbx
    jmp     .Lsyrk_tail

.Lsyrk_update:
    /* C(i,j) = alpha*dot + beta*C(i,j) */
    leaq    (%r12,%r9,8), %rax            /* &C(i,j) */
    vmulsd  %xmm14, %xmm2, %xmm2          /* alpha * dot */
    vmovsd  (%rax), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5          /* beta * C(i,j) */
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    incq    %r9                           /* ++j */
    addq    %r13, %r11                    /* next row j of A */
    jmp     .Lsyrk_tri

.Lsyrk_row_done:
    incq    %r8                           /* ++i */
    addq    %r13, %r10                    /* next row i of A */
    addq    %r15, %r12                    /* next row i of C */
    jmp     .Lsyrk_outer

.Lsyrk_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
