/* call-id: 135336 */
/* long cholesky(long n, double *A)
 *
 * Cholesky-Banachiewicz factorisation, lower triangle, row-major.
 * Returns 0 on success, i+1 if the leading (i+1)x(i+1) block is not
 * positive definite.
 *
 * Registers:
 *   rbx = n
 *   r12 = n*8   (row stride in bytes)
 *   r8  = i     (current row)
 *   r9  = &A[i*n]
 *   r10 = j     (current column)
 *   r11 = &A[j*n]
 */

    .text
    .globl  cholesky
    .type   cholesky, @function

cholesky:
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %rbx                  /* n */
    leaq    0(,%rdi,8), %r12            /* n*8 */

    testq   %rbx, %rbx
    jle     .Lok                        /* n <= 0 : nothing to do */

    xorq    %r8, %r8                    /* i = 0 */

.Lirow:
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%rsi,%rax,8), %r9          /* r9 = &A[i*n] */

    xorq    %r10, %r10                  /* j = 0 */
    movq    %rsi, %r11                  /* r11 = &A[0*n] */

.Ljcol:
    /* ---- dot = sum_{k<j} A[i*n+k]*A[j*n+k] ---------------------- */
    vxorpd  %xmm4, %xmm4, %xmm4         /* acc0 (ymm4) */
    vxorpd  %xmm5, %xmm5, %xmm5         /* acc1 (ymm5) */
    xorq    %rcx, %rcx                  /* k = 0 */

    movq    %r10, %rdx
    andq    $-8, %rdx                   /* main loop bound (multiple of 8) */
    jz      .Ltail4

.Lk8:
    vmovupd (%r9,%rcx,8),   %ymm6
    vmulpd  (%r11,%rcx,8),  %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd 32(%r9,%rcx,8), %ymm7
    vmulpd  32(%r11,%rcx,8),%ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    addq    $8, %rcx
    cmpq    %rdx, %rcx
    jb      .Lk8

.Ltail4:
    vaddpd  %ymm5, %ymm4, %ymm4

    movq    %r10, %rdx
    subq    %rcx, %rdx                  /* remaining elements */
    cmpq    $4, %rdx
    jb      .Lhsum
    vmovupd (%r9,%rcx,8),  %ymm6
    vmulpd  (%r11,%rcx,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    addq    $4, %rcx

.Lhsum:
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4         /* xmm4 = partial dot */

.Lk1:
    cmpq    %r10, %rcx
    jae     .Lkdone
    vmovsd  (%r9,%rcx,8), %xmm6
    vmulsd  (%r11,%rcx,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    incq    %rcx
    jmp     .Lk1

.Lkdone:
    /* s = A[i*n+j] - dot */
    vmovsd  (%r9,%r10,8), %xmm0
    vsubsd  %xmm4, %xmm0, %xmm0

    cmpq    %r8, %r10
    je      .Ldiag

    /* off-diagonal: L[i][j] = s / L[j][j] */
    vdivsd  (%r11,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r10,8)

    incq    %r10
    addq    %r12, %r11
    jmp     .Ljcol

.Ldiag:
    /* diagonal: need s > 0 */
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0                /* compare s with 0.0 */
    jbe     .Lfail                      /* s <= 0 or unordered (NaN) */

    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r10,8)

    incq    %r8
    cmpq    %rbx, %r8
    jb      .Lirow

.Lok:
    xorl    %eax, %eax
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

.Lfail:
    leaq    1(%r8), %rax                /* i + 1 */
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
