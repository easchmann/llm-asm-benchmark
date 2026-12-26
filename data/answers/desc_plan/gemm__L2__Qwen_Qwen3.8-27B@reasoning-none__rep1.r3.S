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
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    subq    $64, %rsp          /* Align and space */

    /* Save alpha and beta to stack (at rsp+0 and rsp+8 after sub) */
    /* But we just saved registers; use r10/r11 for pointers later */
    /* Save alpha/beta to stack for broadcasting */
    vmovsd  %xmm0, 0(%rsp)
    vmovsd  %xmm1, 8(%rsp)

    /* Save arguments to callee-saved/other registers */
    movq    %rdi, %rbx              /* ni */
    movq    %rsi, %r12              /* nj */
    movq    %rdx, %r13              /* nk */
    movq    %rcx, %r14              /* C ptr */
    movq    %r8,  %r15              /* A ptr */
    movq    %r9,  %r10              /* B ptr */

    /* Compute strides in bytes as 64-bit */
    movq    %r13, %r11             /* r11 = nk */
    movq    %r12, %rax             /* rax = nj */

    /* Broadcast alpha and beta to YMM */
    vbroadcastsd 0(%rsp), %ymm0    /* ymm0 = alpha broadcast */
    vbroadcastsd 8(%rsp), %ymm1    /* ymm1 = beta broadcast */

    /* Main loops */
    xorl    %eax, %eax              /* i = 0 */

L_outer_loop:
    cmpq    %rax, %rbx
    jge     L_done

    /* Compute A row pointer: A + i * nk * 8 */
    imulq   %r11, %rax, %rcx        /* rcx = i * nk (elements) */
    leaq    (%r15, %rcx, 8), %rbp   /* rbp = A + i*nk*8 */

    /* Compute C row pointer: C + i * nj * 8 */
    imulq   %r12, %rax, %rcx        /* rcx = i * nj (elements) */
    leaq    (%r14, %rcx, 8), %r8    /* r8 = C + i*nj*8 */

    /* Vector part: process j in chunks of 4 */
    movq    %r12, %rdx              /* rdx = nj */
    andq    $-4, %rdx               /* rdx = nj & ~3 */

    xorl    %ecx, %ecx              /* j = 0 (in elements) */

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
    imulq   %r12, %rsi, %rdx        /* rdx = k * nj (elements) */
    leaq    (%r10, %rdx, 8), %rdx   /* rdx = B + k*nj*8 */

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
    movq    %rdx, %r9              /* start = nj & ~3 */
    movq    %r12, %rdx              /* rdx = nj for comparison */
    movq    %r9, %rcx              /* j = start */

L_j_scalar_loop:
    cmpq    %rdx, %rcx
    jge     L_j_scalar_done

    /* j = rcx, process single element */
    vxorpd  %xmm2, %xmm2, %xmm2    /* acc = 0 */

    xorl    %esi, %esi              /* k = 0 */

L_k_loop_scalar:
    cmpq    %rsi, %r13
    jge     L_k_loop_scalar_done

    /* a = A[i][k] */
    vmovsd  (%rbp, %rsi, 8), %xmm3

    /* B[k][j] = B + k*nj*8 + j*8 */
    imulq   %r12, %rsi, %r8         /* r8 = k * nj */
    leaq    (%r10, %r8, 8), %r8     /* r8 = B + k*nj*8 */
    vmovsd  (%r8, %rcx, 8), %xmm4

    /* acc += a * b */
    vmulpd  %xmm3, %xmm4, %xmm5
    vaddpd  %xmm2, %xmm5, %xmm2

    incq    %rsi
    jmp     L_k_loop_scalar

L_k_loop_scalar_done:
    /* c = C[i][j] */
    vmovsd  (%r14, %rcx, 8), %xmm4  /* Wait, r8 was clobbered. Use r14 + i*nj*8? No, r8 was C row base */
    /* Actually, r8 was used for C row base, but then clobbered in inner loop.
       We saved C row base in r8 at outer loop start. But in inner scalar loop,
       we clobbered r8. Let's recompute or save C row base elsewhere.
       Let's recompute C row base for this j: C + i*nj*8 + j*8.
       We have r14 = C base, rax = i, r12 = nj, rcx = j. */
    imulq   %r12, %rax, %r9         /* r9 = i * nj */
    leaq    (%r14, %r9, 8), %r9     /* r9 = C + i*nj*8 */
    vmovsd  (%r9, %rcx, 8), %xmm4

    /* result = alpha * acc + beta * c */
    vmulpd  %xmm0, %xmm2, %xmm5
    vmulpd  %xmm1, %xmm4, %xmm4
    vaddpd  %xmm5, %xmm4, %xmm5

    /* Store */
    vmovsd  %xmm5, (%r9, %rcx, 8)

    incq    %rcx
    jmp     L_j_scalar_loop

L_j_scalar_done:
    /* Next i */
    incq    %rax
    jmp     L_outer_loop

L_done:
    vzeroupper
    addq    $64, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
