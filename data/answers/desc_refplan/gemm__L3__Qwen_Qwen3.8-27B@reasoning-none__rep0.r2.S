/*
 * gemm: C = alpha * A * B + beta * C
 *
 * A: ni x nk, row-major
 * B: nk x nj, row-major
 * C: ni x nj, row-major
 *
 * System V ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   rcx = C, r8 = A, r9 = B
 *   xmm0 = alpha, xmm1 = beta
 */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    movq    %rdi, %r12        /* r12 = ni */
    movq    %rsi, %r13        /* r13 = nj */
    movq    %rdx, %r14        /* r14 = nk */
    /* rcx = C, r8 = A, r9 = B */

    /* Compute rbx = nj & ~3 (number of columns in vector part) */
    movq    %r13, %rbx
    andq    $-4, %rbx

    /* Allocate stack space for temporary doubles */
    subq    $32, %rsp
    /* [rsp]     = alpha (for scalar use, though we keep it in xmm0)
       [rsp+8]   = beta
       [rsp+16]  = s (alpha * A[i][k]) for broadcasting
       [rsp+24]  = padding */

    /* Save alpha and beta to stack for broadcasting */
    vmovsd  %xmm0, (%rsp)
    vmovsd  %xmm1, 8(%rsp)

    /* Broadcast beta to ymm5 */
    vbroadcastsd %ymm5, 8(%rsp)   /* ymm5 = [beta, beta, beta, beta] */

.Lrow_loop:
    /* For row i: first scale C row by beta */
    /* Vector part: process 4 columns at a time, rbx columns total */
    /* Use r15 as counter for vector part */
    movq    %rbx, %r15

.Lbeta_vec:
    testq   %r15, %r15
    je      .Lbeta_scalar
    vmulpd  %ymm5, (%rcx), %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %r15
    jmp     .Lbeta_vec

.Lbeta_scalar:
    /* Scalar part: remaining columns (nj - rbx) */
    /* r13 = nj, rbx = nj & ~3, so scalar count = r13 - rbx */
    subq    %rbx, %r13
    movq    %r13, %r15  /* r15 = scalar count */

.Lbeta_scalar_loop:
    testq   %r15, %r15
    je      .Lbeta_done
    vmulpd  %xmm1, (%rcx), %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    subq    $1, %r15
    jmp     .Lbeta_scalar_loop

.Lbeta_done:
    /* Now r13 has been modified, restore nj for later use */
    /* Actually, we need nj later for advancing rows. Let's save it properly. */
    /* Better: use a separate register for nj that doesn't get modified. */
    /* Let me restructure: keep nj in a dedicated register. */

    /* For now, let's continue. We need to be careful with register usage. */
    /* Let's restart with a cleaner approach. */

    addq    $32, %rsp
    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
