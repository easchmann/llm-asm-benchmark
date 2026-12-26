/* mm2: two chained matrix multiplications
 *
 *   tmp[i][j] = sum_k (alpha * A[i][k]) * B[k][j]
 *   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
 *
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8 = tmp, r9 = A
 *   16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
 *
 * Both products are evaluated with the reduction index as the OUTER loop and
 * the output column as the (vectorised, unit stride) inner loop:
 *
 *      out_row[0..n) = 0            (or *= beta)
 *      for k: s = scalar;  out_row[0..n) += s * in_row_k[0..n)
 *
 * Every output element therefore still accumulates its terms in increasing k
 * order, exactly as the scalar reference does, and no FMA contraction is used,
 * so the results are bit-identical to the C code.  Only AVX is required.
 */

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* nothing to do if there are no rows */
    testq   %rdi, %rdi
    jle     .Lepilogue

    /* row strides in bytes */
    movq    %rsi, %r12              /* r12 = nj*8  (B, tmp row stride)  */
    shlq    $3, %r12
    movq    %rcx, %r13              /* r13 = nl*8  (C, D row stride)    */
    shlq    $3, %r13
    movq    %rdx, %r14              /* r14 = nk*8  (A row stride)       */
    shlq    $3, %r14

    vmovsd  %xmm0, -56(%rbp)        /* spill alpha */
    vmovsd  %xmm1, -64(%rbp)        /* spill beta  */
    movq    %rdi, -72(%rbp)         /* spill ni    */

/*=====================================================================
 * Phase 1:  tmp = (alpha * A) * B        tmp is ni x nj, A ni x nk,
 *                                        B nk x nj
 *===================================================================*/
    testq   %rsi, %rsi               /* nj <= 0 -> tmp is empty        */
    jle     .Lphase2

    movq    16(%rbp), %r10           /* r10 = B base                   */
    movq    %r8, %rax                /* rax = tmp row 0                */
    movq    %rdi, %r15               /* r15 = i counter                */
    vbroadcastsd -56(%rbp), %ymm15   /* ymm15 = alpha (broadcast)      */

.Lp1_row:
    /*---------------------------------------------------------------
     * tmp_row[0 .. nj) = 0.0
     *-------------------------------------------------------------*/
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edi, %edi               /* byte offset */
    movq    %r12, %r11               /* total bytes in row */
    subq    $128, %r11
    jb      .Lp1_zero4_test
.Lp1_zero32:
    vmovupd %ymm0, (%rax,%rdi)
    vmovupd %ymm0, 32(%rax,%rdi)
    vmovupd %ymm0, 64(%rax,%rdi)
    vmovupd %ymm0, 96(%rax,%rdi)
    addq    $128, %rdi
    cmpq    %r11, %rdi
    jbe     .Lp1_zero32
.Lp1_zero4_test:
    movq    %r12, %r11
    subq    $32, %r11
    jb      .Lp1_zero1_test
.Lp1_zero4:
    cmpq    %r11, %rdi
    ja      .Lp1_zero1_test
    vmovupd %ymm0, (%rax,%rdi)
    addq    $32, %rdi
    jmp     .Lp1_zero4
.Lp1_zero1_test:
    cmpq    %r12, %rdi
    jae     .Lp1_kloop_init
.Lp1_zero1:
    vmovsd  %xmm0, (%rax,%rdi)
    addq    $8, %rdi
    cmpq    %r12, %rdi
    jb      .Lp1_zero1
    /* fall through */

.Lp1_kloop_init:
    testq   %rdx, %rdx               /* nk <= 0 ? row stays zero       */
    jle     .Lp1_next_row
    movq    %rdx, %rbx               /* rbx = k counter                */
    movq    %r10, %rcx               /* rcx = &B[k][0], k = 0          */
    movq    %r9, %rsi                /* rsi = &A[i][0]                 */

.Lp1_k:
    /* s = alpha * A[i][k]  (broadcast)  */
    vbroadcastsd (%rsi), %ymm14
    vmulpd  %ymm15, %ymm14, %ymm14

    /* tmp_row[0..nj) += s * B[k][0..nj) */
    xorl    %edi, %edi
    movq    %r12, %r11
    subq    $128, %r11
    jb      .Lp1_ax4_test
.Lp1_ax32:
    vmulpd  (%rcx,%rdi), %ymm14, %ymm0
    vmulpd  32(%rcx,%rdi), %ymm14, %ymm1
    vmulpd  64(%rcx,%rdi), %ymm14, %ymm2
    vmulpd  96(%rcx,%rdi), %ymm14, %ymm3
    vaddpd  (%rax,%rdi), %ymm0, %ymm0
    vaddpd  32(%rax,%rdi), %ymm1, %ymm1
    vaddpd  64(%rax,%rdi), %ymm2, %ymm2
    vaddpd  96(%rax,%rdi), %ymm3, %ymm3
    vmovupd %ymm0, (%rax,%rdi)
    vmovupd %ymm1, 32(%rax,%rdi)
    vmovupd %ymm2, 64(%rax,%rdi)
    vmovupd %ymm3, 96(%rax,%rdi)
    addq    $128, %rdi
    cmpq    %r11, %rdi
    jbe     .Lp1_ax32
.Lp1_ax4_test:
    movq    %r12, %r11
    subq    $32, %r11
    jb      .Lp1_ax1_test
.Lp1_ax4:
    cmpq    %r11, %rdi
    ja      .Lp1_ax1_test
    vmulpd  (%rcx,%rdi), %ymm14, %ymm0
    vaddpd  (%rax,%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rdi)
    addq    $32, %rdi
    jmp     .Lp1_ax4
.Lp1_ax1_test:
    cmpq    %r12, %rdi
    jae     .Lp1_k_next
.Lp1_ax1:
    vmulsd  (%rcx,%rdi), %xmm14, %xmm0
    vaddsd  (%rax,%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rdi)
    addq    $8, %rdi
    cmpq    %r12, %rdi
    jb      .Lp1_ax1

.Lp1_k_next:
    addq    $8, %rsi                 /* next element of A row          */
    addq    %r12, %rcx               /* next row of B                  */
    decq    %rbx
    jne     .Lp1_k

.Lp1_next_row:
    addq    %r12, %rax               /* next tmp row                   */
    addq    %r14, %r9                /* next A row                     */
    decq    %r15
    jne     .Lp1_row

/*=====================================================================
 * Phase 2:  D = beta * D + tmp * C       D is ni x nl, tmp ni x nj,
 *                                        C nj x nl
 *===================================================================*/
.Lphase2:
    movq    -72(%rbp), %r15          /* i counter = ni                 */
    movq    32(%rbp), %rbx           /* rbx = D row 0                  */
    movq    24(%rbp), %r11           /* r11 = C base                   */
    movq    %r8, %rax                /* rax = tmp row 0                */
    movq    %r12, %rsi               /* rsi = nj*8 (tmp row stride)    */
    shrq    $3, %rsi                 /* rsi = nj  (k trip count)       */
    vbroadcastsd -64(%rbp), %ymm15   /* ymm15 = beta (broadcast)       */

    testq   %r13, %r13               /* nl <= 0 -> D is empty          */
    jle     .Lepilogue

.Lp2_row:
    /*---------------------------------------------------------------
     * D_row[0 .. nl) *= beta
     *-------------------------------------------------------------*/
    xorl    %edi, %edi
    movq    %r13, %r10
    subq    $128, %r10
    jb      .Lp2_sc4_test
.Lp2_sc32:
    vmulpd  (%rbx,%rdi), %ymm15, %ymm0
    vmulpd  32(%rbx,%rdi), %ymm15, %ymm1
    vmulpd  64(%rbx,%rdi), %ymm15, %ymm2
    vmulpd  96(%rbx,%rdi), %ymm15, %ymm3
    vmovupd %ymm0, (%rbx,%rdi)
    vmovupd %ymm1, 32(%rbx,%rdi)
    vmovupd %ymm2, 64(%rbx,%rdi)
    vmovupd %ymm3, 96(%rbx,%rdi)
    addq    $128, %rdi
    cmpq    %r10, %rdi
    jbe     .Lp2_sc32
.Lp2_sc4_test:
    movq    %r13, %r10
    subq    $32, %r10
    jb      .Lp2_sc1_test
.Lp2_sc4:
    cmpq    %r10, %rdi
    ja      .Lp2_sc1_test
    vmulpd  (%rbx,%rdi), %ymm15, %ymm0
    vmovupd %ymm0, (%rbx,%rdi)
    addq    $32, %rdi
    jmp     .Lp2_sc4
.Lp2_sc1_test:
    cmpq    %r13, %rdi
    jae     .Lp2_kloop_init
.Lp2_sc1:
    vmulsd  (%rbx,%rdi), %xmm15, %xmm0
    vmovsd  %xmm0, (%rbx,%rdi)
    addq    $8, %rdi
    cmpq    %r13, %rdi
    jb      .Lp2_sc1

.Lp2_kloop_init:
    testq   %rsi, %rsi               /* nj <= 0 ? only the beta scale  */
    jle     .Lp2_next_row
    movq    %rsi, %r8                /* r8 = k counter (nj)            */
    movq    %r11, %rcx               /* rcx = &C[k][0], k = 0          */
    movq    %rax, %rdx               /* rdx = &tmp[i][0]               */

.Lp2_k:
    vbroadcastsd (%rdx), %ymm14      /* s = tmp[i][k] */

    /* D_row[0..nl) += s * C[k][0..nl) */
    xorl    %edi, %edi
    movq    %r13, %r10
    subq    $128, %r10
    jb      .Lp2_ax4_test
.Lp2_ax32:
    vmulpd  (%rcx,%rdi), %ymm14, %ymm0
    vmulpd  32(%rcx,%rdi), %ymm14, %ymm1
    vmulpd  64(%rcx,%rdi), %ymm14, %ymm2
    vmulpd  96(%rcx,%rdi), %ymm14, %ymm3
    vaddpd  (%rbx,%rdi), %ymm0, %ymm0
    vaddpd  32(%rbx,%rdi), %ymm1, %ymm1
    vaddpd  64(%rbx,%rdi), %ymm2, %ymm2
    vaddpd  96(%rbx,%rdi), %ymm3, %ymm3
    vmovupd %ymm0, (%rbx,%rdi)
    vmovupd %ymm1, 32(%rbx,%rdi)
    vmovupd %ymm2, 64(%rbx,%rdi)
    vmovupd %ymm3, 96(%rbx,%rdi)
    addq    $128, %rdi
    cmpq    %r10, %rdi
    jbe     .Lp2_ax32
.Lp2_ax4_test:
    movq    %r13, %r10
    subq    $32, %r10
    jb      .Lp2_ax1_test
.Lp2_ax4:
    cmpq    %r10, %rdi
    ja      .Lp2_ax1_test
    vmulpd  (%rcx,%rdi), %ymm14, %ymm0
    vaddpd  (%rbx,%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rdi)
    addq    $32, %rdi
    jmp     .Lp2_ax4
.Lp2_ax1_test:
    cmpq    %r13, %rdi
    jae     .Lp2_k_next
.Lp2_ax1:
    vmulsd  (%rcx,%rdi), %xmm14, %xmm0
    vaddsd  (%rbx,%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rdi)
    addq    $8, %rdi
    cmpq    %r13, %rdi
    jb      .Lp2_ax1

.Lp2_k_next:
    addq    $8, %rdx                 /* next element of tmp row        */
    addq    %r13, %rcx               /* next row of C                  */
    decq    %r8
    jne     .Lp2_k

.Lp2_next_row:
    addq    %r13, %rbx               /* next D row                     */
    addq    %r12, %rax               /* next tmp row                   */
    decq    %r15
    jne     .Lp2_row

.Lepilogue:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
