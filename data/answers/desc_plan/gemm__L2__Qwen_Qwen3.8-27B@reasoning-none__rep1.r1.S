    .section .text
    .globl gemm
    .type gemm, @function

/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V calling convention:
 *   RDI = ni
 *   RSI = nj
 *   RDX = nk
 *   RCX = C
 *   R8  = A
 *   R9  = B
 *   XMM0 = alpha
 *   XMM1 = beta
 */

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save alpha and beta to stack */
    movq    %rsp, %rbp              /* rbp = base of our stack frame */
    subq    $32, %rsp
    movsd   8(%rbp), -8(%rsp)       /* Wait, alpha is in xmm0 */
    /* Actually, let me just store alpha/beta directly from xmm regs */
    vmovsd  %xmm0, -8(%rsp)         /* alpha */
    vmovsd  %xmm1, -16(%rsp)        /* beta */

    /* Save arguments to callee-saved/other registers */
    movq    %rdi, %rbx              /* ni */
    movq    %rsi, %r12              /* nj */
    movq    %rdx, %r13              /* nk */
    movq    %rcx, %r14              /* C */
    movq    %r8,  %r15              /* A */
    movq    %r9,  %r11              /* B */

    /* Compute strides in bytes */
    imull   $8, %r13d, %r10d        /* r10 = nk * 8 (stride A row) */
    imull   $8, %r12d, %r9d         /* r9 = nj * 8 (stride C row, B col) */

    /* Broadcast alpha and beta to YMM */
    vbroadcastsd -8(%rsp), %ymm0    /* ymm0 = alpha broadcast */
    vbroadcastsd -16(%rsp), %ymm1   /* ymm1 = beta broadcast */

    /* Main loops */
    xorl    %eax, %eax              /* i = 0 */

L_outer_loop:
    cmpq    %rax, %rbx
    jge     L_done

    /* Compute A row pointer: A + i * nk * 8 */
    imulq   %r10, %rax, %rcx        /* rcx = i * nk * 8 */
    leaq    (%r15, %rcx), %rbp      /* rbp = A[i] */

    /* Compute C row pointer: C + i * nj * 8 */
    imulq   %r9, %rax, %rcx         /* rcx = i * nj * 8 */
    leaq    (%r14, %rcx), %r8       /* r8 = C[i] */

    /* Vector part: process j in chunks of 4 */
    movq    %r12, %rdx              /* rdx = nj */
    andq    $-4, %rdx               /* rdx = nj & ~3 */

    xorl    %ecx, %ecx              /* j = 0 */

L_j_vec_loop:
    cmpq    %rdx, %rcx
    jge     L_j_vec_done

    /* Initialize accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2    /* ymm2 = acc = 0 */

    /* k loop for vectorized j */
    xorl    %esi, %esi              /* k = 0 */

L_k_loop_vec:
    cmpq    %rsi, %r13
    jge     L_k_loop_vec_done

    /* a = A[i][k] = rbp + k*8 */
    vmovsd  (%rbp, %rsi, 8), %xmm3  /* load scalar A[i][k] */
    vbroadcastsd %xmm3, %ymm3       /* broadcast to ymm */

    /* B row pointer: B + k * nj * 8 */
    imulq   %r9, %rsi, %rdx         /* rdx = k * nj * 8 */
    leaq    (%r11, %rdx), %rdx      /* rdx = B[k] */

    /* Load 4 doubles from B[k][j..j+3] */
    vmovupd (%rdx, %rcx, 8), %ymm4

    /* acc += a * b_vec */
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm2

    incq    %rsi
    jmp     L_k_loop_vec

L_k_loop_vec_done:
    /* Load C[i][j..j+3] */
    vmovupd (%r8, %rcx, 8), %ymm4

    /* result = alpha * acc + beta * C */
    vmulpd  %ymm0, %ymm2, %ymm5     /* alpha * acc */
    vmulpd  %ymm1, %ymm4, %ymm4     /* beta * C */
    vaddpd  %ymm5, %ymm4, %ymm5     /* sum */

    /* Store back to C */
    vmovupd %ymm5, (%r8, %rcx, 8)

    addq    $4, %rcx
    jmp     L_j_vec_loop

L_j_vec_done:
    /* Scalar remainder for j from rdx to nj-1 */
    movq    %r12, %rdx              /* start = nj & ~3 */

L_j_scalar_loop:
    cmpq    %r12, %rdx
    jge     L_j_scalar_done

    /* j = rdx, process single element */
    vxorpd  %xmm2, %xmm2, %xmm2    /* acc = 0 */

    xorl    %esi, %esi              /* k = 0 */

L_k_loop_scalar:
    cmpq    %rsi, %r13
    jge     L_k_loop_scalar_done

    /* a = A[i][k] */
    vmovsd  (%rbp, %rsi, 8), %xmm3

    /* B[k][j] = B + k*nj*8 + j*8 */
    imulq   %r9, %rsi, %rcx         /* rcx = k * nj * 8 */
    leaq    (%r11, %rcx), %rcx      /* rcx = B[k] */
    vmovsd  (%rcx, %rdx, 8), %xmm4

    /* acc += a * b */
    vmulpd  %xmm3, %xmm4, %xmm5
    vaddpd  %xmm2, %xmm5, %xmm2

    incq    %rsi
    jmp     L_k_loop_scalar

L_k_loop_scalar_done:
    /* c = C[i][j] */
    vmovsd  (%r8, %rdx, 8), %xmm4

    /* result = alpha * acc + beta * c */
    vmulpd  %xmm0, %xmm2, %xmm5
    vmulpd  %xmm1, %xmm4, %xmm4
    vaddpd  %xmm5, %xmm4, %xmm5

    /* Store */
    vmovsd  %xmm5, (%r8, %rdx, 8)

    incq    %rdx
    jmp     L_j_scalar_loop

L_j_scalar_done:
    /* Next i */
    incq    %rax
    jmp     L_outer_loop

L_done:
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
