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

    /* Save all arguments to callee-saved or available registers */
    movq    %rdi, %r12        /* r12 = ni */
    movq    %rsi, %r13        /* r13 = nj */
    movq    %rdx, %r14        /* r14 = nk */
    /* rcx = C, r8 = A, r9 = B */
    /* alpha in xmm0, beta in xmm1 */

    /* Compute rbx = nj & ~3 (number of columns in vector part) */
    movq    %r13, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to ymm5 for vector operations */
    vbroadcastsd %ymm5, %xmm1

    /* rdi = row counter (0 to ni-1) */
    /* We'll use r11 as k counter, r10 as B row pointer, rax as j counter */
    /* r15 as temporary */

    /* Outer loop: for each row i of C */
    /* We'll iterate ni times */
    /* r12 = ni */

.Lrow_loop:
    testq   %r12, %r12
    je      .Lrow_done

    /* rcx points to current row of C */
    /* r8 points to current row of A */
    /* r9 points to B (will be advanced per k) */

    /* Step a: Scale the row of C by beta */
    /* Vector part: process 4 columns at a time */
    movq    %rbx, %r15        /* r15 = number of columns in vector part */

.Lbeta_vec:
    testq   %r15, %r15
    je      .Lbeta_scalar
    vmulpd  %ymm5, (%rcx), %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %r15
    jmp     .Lbeta_vec

.Lbeta_scalar:
    /* Scalar part: remaining columns */
    /* Number of scalar columns = nj - rbx = r13 - rbx */
    subq    %rbx, %r13
    movq    %r13, %r15        /* r15 = scalar column count */

.Lbeta_scalar_loop:
    testq   %r15, %r15
    je      .Lbeta_done
    vmulsd  %xmm1, (%rcx), %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    subq    $1, %r15
    jmp     .Lbeta_scalar_loop

.Lbeta_done:
    /* Now rcx has advanced past the entire row */
    /* We need to reset rcx to point to the start of the C row for the multiply-accumulate */
    /* Actually, we need to go back to the beginning of the row */
    /* Let me restructure: save the start of the C row */

    /* I need to restructure. Let me use a different approach. */
    /* Save the pointer to the start of C row */
    /* Actually, let me recompute: the C row started at some address */
    /* I'll use r10 for the C row pointer in the inner loop */

    /* Let me restart with a cleaner register allocation */
    addq    $0, %rsp  /* placeholder */
    jmp     .Lskip_to_fix

.Lskip_to_fix:
    /* This approach is getting messy. Let me write the whole thing fresh. */
    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
