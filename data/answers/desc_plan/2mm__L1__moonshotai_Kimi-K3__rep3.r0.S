/* mm2: tmp = alpha * A*B ; D = beta*D + tmp*C
 *
 *   void mm2(long ni, long nj, long nk, long nl,
 *            double alpha, double beta,
 *            double *tmp, const double *A,
 *            const double *B, const double *C, double *D)
 *
 * System V AMD64 argument mapping on entry:
 *   rdi = ni   rsi = nj   rdx = nk   rcx = nl
 *   r8  = tmp  r9  = A
 *   xmm0 = alpha, xmm1 = beta
 *   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D
 *
 * After pushing 6 callee-saved registers (48 bytes), the stack
 * arguments sit at fixed offsets:
 *   B = [rsp+56], C = [rsp+64], D = [rsp+72]
 */
    .text
    .p2align 4
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* broadcast alpha -> ymm13, beta -> ymm14 (affine for whole call) */
    vbroadcastsd    %xmm0, %ymm13
    vbroadcastsd    %xmm1, %ymm14

    /* r15 = B base (needed all through phase 1) */
    movq    56(%rsp), %r15

    /* rbp = nj & -4  (number of j handled by 4-wide vectors) */
    movq    %rsi, %rbp
    andq    $-4, %rbp

    /*---------------------------------------------------------------
     * Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
     *   rbx = i, r12 = k, r13 = j
     *   r14 = tmp row i, r10 = A row i, r11 = B row k
     *--------------------------------------------------------------*/
    xorq    %rbx, %rbx                  /* i = 0 */
.Lp1_outer:
    cmpq    %rdi, %rbx
    jge     .Lp1_done

    movq    %rbx, %rax                  /* r14 = tmp + i*nj*8 */
    imulq   %rsi, %rax
    leaq    (%r8, %rax, 8), %r14

    movq    %rbx, %rax                  /* r10 = A + i*nk*8 */
    imulq   %rdx, %rax
    leaq    (%r9, %rax, 8), %r10

    /* ---- k = 0 initialization: tmp[i][j] = A[i][0] * B[0][j] ---- */
    vbroadcastsd    (%r10), %ymm15      /* A[i][0] */

    xorq    %r13, %r13                  /* j = 0 */
.Lp1_init_v:
    cmpq    %rbp, %r13
    jge     .Lp1_init_vd
    vmovupd (%r15, %r13, 8), %ymm0      /* B[0][j..j+3] */
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r13, 8)
    addq    $4, %r13
    jmp     .Lp1_init_v
.Lp1_init_vd:
.Lp1_init_s:
    cmpq    %rsi, %r13
    jge     .Lp1_init_sd
    vmovsd  (%r15, %r13, 8), %xmm0      /* B[0][j] */
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %r13, 8)
    addq    $1, %r13
    jmp     .Lp1_init_s
.Lp1_init_sd:

    /* ---- k = 1..nk-1: tmp[i][j] += A[i][k] * B[k][j] ---- */
    movq    $1, %r12
.Lp1_k:
    cmpq    %rdx, %r12
    jge     .Lp1_kd

    vbroadcastsd    (%r10, %r12, 8), %ymm15     /* A[i][k] */

    movq    %r12, %rax                  /* r11 = B + k*nj*8 */
    imulq   %rsi, %rax
    leaq    (%r15, %rax, 8), %r11

    xorq    %r13, %r13                  /* j = 0 */
.Lp1_k_v:
    cmpq    %rbp, %r13
    jge     .Lp1_k_vd
    vmovupd (%r11, %r13, 8), %ymm0      /* B[k][j..j+3] */
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  (%r14, %r13, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r13, 8)
    addq    $4, %r13
    jmp     .Lp1_k_v
.Lp1_k_vd:
.Lp1_k_s:
    cmpq    %rsi, %r13
    jge     .Lp1_k_sd
    vmovsd  (%r11, %r13, 8), %xmm0      /* B[k][j] */
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  (%r14, %r13, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %r13, 8)
    addq    $1, %r13
    jmp     .Lp1_k_s
.Lp1_k_sd:
    addq    $1, %r12
    jmp     .Lp1_k
.Lp1_kd:

    /* ---- scale the row by alpha ---- */
    xorq    %r13, %r13
.Lp1_a_v:
    cmpq    %rbp, %r13
    jge     .Lp1_a_vd
    vmovupd (%r14, %r13, 8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r13, 8)
    addq    $4, %r13
    jmp     .Lp1_a_v
.Lp1_a_vd:
.Lp1_a_s:
    cmpq    %rsi, %r13
    jge     .Lp1_a_sd
    vmovsd  (%r14, %r13, 8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %r13, 8)
    addq    $1, %r13
    jmp     .Lp1_a_s
.Lp1_a_sd:

    addq    $1, %rbx
    jmp     .Lp1_outer
.Lp1_done:

    /*---------------------------------------------------------------
     * Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
     *   rbx = i, r12 = k (bound nj!), r13 = j (bound nl / rbp)
     *   r10 = C base, r11 = D base
     *   r14 = D row i, r9 = tmp row i, rdx = C row k
     *--------------------------------------------------------------*/
    movq    64(%rsp), %r10              /* C base */
    movq    72(%rsp), %r11              /* D base */

    movq    %rcx, %rbp                  /* rbp = nl & -4 */
    andq    $-4, %rbp

    xorq    %rbx, %rbx                  /* i = 0 */
.Lp2_outer:
    cmpq    %rdi, %rbx
    jge     .Lp2_done

    movq    %rbx, %rax                  /* r14 = D + i*nl*8 */
    imulq   %rcx, %rax
    leaq    (%r11, %rax, 8), %r14

    movq    %rbx, %rax                  /* r9 = tmp + i*nj*8 */
    imulq   %rsi, %rax
    leaq    (%r8, %rax, 8), %r9

    /* ---- D[i][:] *= beta ---- */
    xorq    %r13, %r13
.Lp2_b_v:
    cmpq    %rbp, %r13
    jge     .Lp2_b_vd
    vmovupd (%r14, %r13, 8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r13, 8)
    addq    $4, %r13
    jmp     .Lp2_b_v
.Lp2_b_vd:
.Lp2_b_s:
    cmpq    %rcx, %r13
    jge     .Lp2_b_sd
    vmovsd  (%r14, %r13, 8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %r13, 8)
    addq    $1, %r13
    jmp     .Lp2_b_s
.Lp2_b_sd:

    /* ---- k = 0..nj-1: D[i][j] += tmp[i][k] * C[k][j] ---- */
    xorq    %r12, %r12
.Lp2_k:
    cmpq    %rsi, %r12                  /* bound is nj */
    jge     .Lp2_kd

    vbroadcastsd    (%r9, %r12, 8), %ymm15      /* tmp[i][k] */

    movq    %r12, %rax                  /* rdx = C + k*nl*8 */
    imulq   %rcx, %rax
    leaq    (%r10, %rax, 8), %rdx

    xorq    %r13, %r13
.Lp2_k_v:
    cmpq    %rbp, %r13
    jge     .Lp2_k_vd
    vmovupd (%rdx, %r13, 8), %ymm0      /* C[k][j..j+3] */
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  (%r14, %r13, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%r14, %r13, 8)
    addq    $4, %r13
    jmp     .Lp2_k_v
.Lp2_k_vd:
.Lp2_k_s:
    cmpq    %rcx, %r13                  /* bound is nl */
    jge     .Lp2_k_sd
    vmovsd  (%rdx, %r13, 8), %xmm0      /* C[k][j] */
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  (%r14, %r13, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %r13, 8)
    addq    $1, %r13
    jmp     .Lp2_k_s
.Lp2_k_sd:
    addq    $1, %r12
    jmp     .Lp2_k
.Lp2_kd:

    addq    $1, %rbx
    jmp     .Lp2_outer
.Lp2_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
