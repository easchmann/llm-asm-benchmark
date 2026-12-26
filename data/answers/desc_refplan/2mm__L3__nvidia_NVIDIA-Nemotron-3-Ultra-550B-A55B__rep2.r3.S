/*
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Computes D = beta*D + alpha*(A*B)*C using tmp as scratch space for A*B.
 * All matrices are row-major. Sizes are >=1. No aliasing.
 */
.section .text
.balign 32
.globl mm2
.type mm2, @function
mm2:
    /* Save callee-saved registers (System V AMD64 ABI) */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments: B, C, D are at 56, 64, 72(%rsp) after the 6 pushes */
    movq    56(%rsp), %r10        # B
    movq    64(%rsp), %r11        # C
    movq    72(%rsp), %r12        # D

    /* Registers on entry:
     *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
     *   r8  = tmp, r9 = A
     *   xmm0 = alpha, xmm1 = beta
     */

    /* Broadcast beta to ymm3 for phase 2 */
    vbroadcastsd %xmm1, %ymm3

    /*------------------------------------------------------------
     * Phase 1: tmp = alpha * A * B
     * tmp is ni x nj, A is ni x nk, B is nk x nj
     *----------------------------------------------------------*/
    movq    %r9, %r14               # r14 = current row of A (starts at A[0])
    movq    %r8, %r13               # r13 = current row of tmp (starts at tmp[0])
    movq    %rsi, %r9
    andq    $-4, %r9                # r9 = nj_vec = nj & -4 (vector length)
    vxorpd  %ymm4, %ymm4, %ymm4     # ymm4 = 0

    xorq    %rbx, %rbx              # i = 0
.Li_loop_phase1:
    /* Zero tmp[i] row (length nj) */
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .Lscalar_zero_tmp
.Lvec_zero_tmp:
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lvec_zero_tmp
.Lscalar_zero_tmp:
    movq    %rsi, %rax
    subq    %r9, %rax               # rax = nj - nj_vec
    jz      .Lzero_done
    leaq    (%r13,%r9,8), %r15      # r15 = tmp[i] + nj_vec*8
.Lscalar_zero_loop:
    vmovsd  %xmm4, (%r15)
    addq    $8, %r15
    decq    %rax
    jnz     .Lscalar_zero_loop
.Lzero_done:

    /* k loop: for k = 0 .. nk-1 */
    movq    %r10, %r15              # r15 = current row of B (starts at B[0])
    xorq    %rbp, %rbp              # k = 0
.Lk_loop:
    /* s = alpha * A[i][k] */
    vmovsd  (%r14), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2     # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = broadcast(s)

    /* Vector j loop: j = 0 .. nj_vec-1 step 4 */
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .Lscalar_accum_tmp
.Lvec_accum_tmp:
    vmovupd (%r13,%rax,8), %ymm4    # load tmp[i][j]
    vmovupd (%r15,%rax,8), %ymm5    # load B[k][j]
    vmulpd  %ymm2, %ymm5, %ymm5     # ymm5 = s * B[k][j]
    vaddpd  %ymm4, %ymm5, %ymm5     # ymm5 = tmp + s*B
    vmovupd %ymm5, (%r13,%rax,8)    # store tmp[i][j]
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lvec_accum_tmp

    /* Scalar j loop: j = nj_vec .. nj-1 */
.Lscalar_accum_tmp:
    movq    %rsi, %rax
    subq    %r9, %rax               # rax = nj - nj_vec
    jz      .Lk_next
    movq    %r9, %r11               # r11 = index = nj_vec
.Lscalar_accum_loop1:
    vmovsd  (%r13,%r11,8), %xmm4
    vmovsd  (%r15,%r11,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%r11,8)
    incq    %r11
    decq    %rax
    jnz     .Lscalar_accum_loop1

.Lk_next:
    addq    $8, %r14                # advance A[i][k] to next column
    leaq    (%r15,%rsi,8), %r15     # advance B row to next k (stride nj*8)
    incq    %rbp
    cmpq    %rdx, %rbp              # nk
    jl      .Lk_loop

    /* Advance to next i */
    leaq    (%r13,%rsi,8), %r13     # tmp row += nj*8
    /* r14 already points to next A row after nk increments of 8 */
    incq    %rbx
    cmpq    %rdi, %rbx              # ni
    jl      .Li_loop_phase1

    /*------------------------------------------------------------
     * Phase 2: D = beta*D + tmp*C
     * D is ni x nl, tmp is ni x nj, C is nj x nl
     *----------------------------------------------------------*/
    /* Reload C and D bases (r11, r12 were clobbered in phase 1) */
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %r12          # D

    movq    %r8, %r13               # r13 = current row of tmp (starts at tmp[0])
    movq    %r12, %r14              # r14 = current row of D (starts at D[0])
    movq    %rcx, %r9
    andq    $-4, %r9                # r9 = nl_vec = nl & -4

    xorq    %rbx, %rbx              # i = 0
.Li_loop_phase2:
    /* Scale D[i] by beta (length nl) */
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .Lscalar_beta
.Lvec_beta:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lvec_beta
.Lscalar_beta:
    movq    %rcx, %rax
    subq    %r9, %rax               # rax = nl - nl_vec
    jz      .Lbeta_done
    leaq    (%r14,%r9,8), %r10      # r10 = D[i] + nl_vec*8
.Lscalar_beta_loop:
    vmovsd  (%r10), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10)
    addq    $8, %r10
    decq    %rax
    jnz     .Lscalar_beta_loop
.Lbeta_done:

    /* j loop: for j = 0 .. nj-1 */
    movq    %r11, %r15              # r15 = current row of C (starts at C[0])
    xorq    %rbp, %rbp              # j = 0
.Lj_loop:
    /* Broadcast tmp[i][j] */
    vbroadcastsd (%r13,%rbp,8), %ymm2

    /* Vector l loop: l = 0 .. nl_vec-1 step 4 */
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .Lscalar_accum_D
.Lvec_accum_D:
    vmovupd (%r14,%rax,8), %ymm4    # load D[i][l]
    vmovupd (%r15,%rax,8), %ymm5    # load C[j][l]
    vmulpd  %ymm2, %ymm5, %ymm5     # ymm5 = tmp[i][j] * C[j][l]
    vaddpd  %ymm4, %ymm5, %ymm5     # ymm5 = D + tmp*C
    vmovupd %ymm5, (%r14,%rax,8)    # store D[i][l]
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lvec_accum_D

    /* Scalar l loop: l = nl_vec .. nl-1 */
.Lscalar_accum_D:
    movq    %rcx, %rax
    subq    %r9, %rax               # rax = nl - nl_vec
    jz      .Lj_next
    movq    %r9, %r10               # r10 = index = nl_vec
.Lscalar_accum_loop2:
    vmovsd  (%r14,%r10,8), %xmm4
    vmovsd  (%r15,%r10,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%r10,8)
    incq    %r10
    decq    %rax
    jnz     .Lscalar_accum_loop2

.Lj_next:
    leaq    (%r15,%rcx,8), %r15     # advance C row to next j (stride nl*8)
    incq    %rbp
    cmpq    %rsi, %rbp              # nj
    jl      .Lj_loop

    /* Advance to next i */
    leaq    (%r13,%rsi,8), %r13     # tmp row += nj*8
    leaq    (%r14,%rcx,8), %r14     # D row += nl*8
    incq    %rbx
    cmpq    %rdi, %rbx              # ni
    jl      .Li_loop_phase2

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
