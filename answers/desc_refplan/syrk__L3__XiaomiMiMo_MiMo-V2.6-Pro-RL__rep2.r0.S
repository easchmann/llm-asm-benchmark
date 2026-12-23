/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * System V ABI: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
 *               rdx = C, rcx = A.
 *
 * C is n x n, A is n x m, both row-major.
 * Only the lower triangle of C (j <= i) is updated:
 *      C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k]*A[j][k]
 * Entries with j > i are never touched.
 */

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx                        /* callee-saved, used as vector bound */

    movq    %rsi, %rbx
    andq    $-4, %rbx                   /* rbx = m & ~3 : end of the vector part */

    movq    %rdx, %r9                   /* r9  = current row of C              */
    movq    %rcx, %r8                   /* r8  = current row of A (row i)      */
    xorl    %edx, %edx                  /* rdx = i                             */

.Lrow_i:                                /* ---- for i = 0 .. n-1 ---- */
    movq    %rcx, %r10                  /* r10 = row j of A, starts at A       */
    xorl    %r11d, %r11d                /* r11 = j                             */

.Lcol_j:                                /* ---- for j = 0 .. i ---- */
    vxorps  %ymm2, %ymm2, %ymm2         /* vector accumulator = 0              */

    testq   %rbx, %rbx                  /* any full 4-wide chunk?              */
    jz      .Lvec_done

    xorl    %eax, %eax                  /* k = 0                               */
.Lvec:
    vmovupd (%r8,%rax,8), %ymm3         /* A[i][k..k+3]                        */
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3 /* * A[j][k..k+3]                      */
    vaddpd  %ymm3, %ymm2, %ymm2         /* accumulate                          */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lvec
.Lvec_done:

    /* horizontal sum of the four lanes into lane 0 of xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2         /* [a+c, b+d]                          */
    vunpckhpd %xmm2, %xmm2, %xmm3       /* [b+d, b+d]                          */
    vaddsd  %xmm3, %xmm2, %xmm2         /* [a+b+c+d]                           */

    /* scalar tail: k = rbx .. m-1 */
    movq    %rbx, %rax
.Lsca:
    cmpq    %rsi, %rax
    jae     .Lsca_done
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lsca
.Lsca_done:

    /* C[i][j] = beta * C[i][j] + alpha * d */
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3  /* beta * C[i][j]                      */
    vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * d                           */
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    incq    %r11                        /* j++                                 */
    leaq    (%r10,%rsi,8), %r10         /* row j of A moves down one row       */
    cmpq    %rdx, %r11
    jbe     .Lcol_j                     /* continue while j <= i               */

    incq    %rdx                        /* i++                                 */
    leaq    (%r9,%rdi,8), %r9           /* row i of C moves down one row       */
    leaq    (%r8,%rsi,8), %r8           /* row i of A moves down one row       */
    cmpq    %rdi, %rdx
    jb      .Lrow_i

    vzeroupper
    popq    %rbx
    ret

    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
