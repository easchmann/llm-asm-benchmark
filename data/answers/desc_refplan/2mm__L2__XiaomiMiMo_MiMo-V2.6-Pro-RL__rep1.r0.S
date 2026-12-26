/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Computes  D = alpha * A * B * C + beta * D
 * using tmp (ni x nj) as scratch for alpha * A * B.
 * All matrices are row-major.
 *
 * System V AMD64: ni=rdi, nj=rsi, nk=rdx, nl=rcx,
 *                 alpha=xmm0, beta=xmm1, tmp=r8, A=r9,
 *                 B, C, D on the stack.
 *
 * Register allocation (see implementation plan):
 *   rdi ni, rsi nj, rdx nk, rcx nl   (kept for the whole call)
 *   r8  tmp base, r10 B base, r11 C base, r12 D base
 *   rbx outer row index i
 *   rbp k (phase 1) / j (phase 2)
 *   rax j (phase 1) / l (phase 2)
 *   r9  row length & -4  (vector part bound)
 *   r13 current row of tmp (phase 1 accumulate / phase 2 read)
 *   r14 current row of A (phase 1) / of D (phase 2)
 *   r15 current row of B (phase 1) / of C (phase 2)
 *   xmm0 alpha, xmm1 beta, ymm3 beta broadcast
 *   xmm2/ymm2 scalar broadcast, ymm4/ymm5 temporaries
 */

    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* after 6 pushes the stack arguments moved down 48 bytes */
    movq    56(%rsp), %r10          /* B */
    movq    64(%rsp), %r11          /* C */
    movq    72(%rsp), %r12          /* D */

    /* ymm3 = { beta, beta, beta, beta } */
    vmovddup    %xmm1, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

/* ------------------------------------------------------------------
 * Phase 1:  tmp = alpha * A * B
 * ------------------------------------------------------------------ */
    movq    %r8, %r13               /* tmp row pointer */
    movq    %r9, %r14               /* A row pointer   */
    xorq    %rbx, %rbx              /* i = 0 */

.Lmm2_p1_i:
    cmpq    %rdi, %rbx
    jge     .Lmm2_p2

    movq    %rsi, %r9
    andq    $-4, %r9                /* r9 = nj & -4 */

    /* --- zero the scratch row tmp[i][0..nj) --- */
    vxorps  %ymm5, %ymm5, %ymm5
    xorq    %rax, %rax
.Lmm2_p1_zero_vec:
    cmpq    %r9, %rax
    jge     .Lmm2_p1_zero_tail
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm2_p1_zero_vec
.Lmm2_p1_zero_tail:
    cmpq    %rsi, %rax
    jge     .Lmm2_p1_zero_done
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm2_p1_zero_tail
.Lmm2_p1_zero_done:

    /* --- for k = 0 .. nk-1 : tmp[i][j] += (alpha*A[i][k]) * B[k][j] --- */
    movq    %r10, %r15              /* B row pointer */
    xorq    %rbp, %rbp              /* k = 0 */
.Lmm2_p1_k:
    cmpq    %rdx, %rbp
    jge     .Lmm2_p1_inext

    vmovsd  (%r14,%rbp,8), %xmm2    /* A[i][k]        */
    vmulsd  %xmm0, %xmm2, %xmm2     /* s = alpha*A[i][k] */
    vmovddup    %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   /* ymm2 = { s, s, s, s } */

    xorq    %rax, %rax              /* j = 0 */
.Lmm2_p1_j_vec:
    cmpq    %r9, %rax
    jge     .Lmm2_p1_j_tail
    vmovupd (%r15,%rax,8), %ymm4    /* B[k][j..j+3]   */
    vmovupd (%r13,%rax,8), %ymm5    /* tmp[i][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm2_p1_j_vec
.Lmm2_p1_j_tail:
    cmpq    %rsi, %rax
    jge     .Lmm2_p1_k_next
    vmovsd  (%r15,%rax,8), %xmm4    /* B[k][j]        */
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm2_p1_j_tail
.Lmm2_p1_k_next:
    leaq    (%r15,%rsi,8), %r15     /* r15 += 8*nj (next row of B) */
    incq    %rbp
    jmp     .Lmm2_p1_k

.Lmm2_p1_inext:
    leaq    (%r13,%rsi,8), %r13     /* next row of tmp */
    leaq    (%r14,%rdx,8), %r14     /* next row of A   */
    incq    %rbx
    jmp     .Lmm2_p1_i

/* ------------------------------------------------------------------
 * Phase 2:  D = beta * D + tmp * C
 * ------------------------------------------------------------------ */
.Lmm2_p2:
    movq    %r12, %r14              /* D row pointer   */
    movq    %r8,  %r13              /* tmp row pointer */
    xorq    %rbx, %rbx              /* i = 0 */

.Lmm2_p2_i:
    cmpq    %rdi, %rbx
    jge     .Lmm2_done

    movq    %rcx, %r9
    andq    $-4, %r9                /* r9 = nl & -4 */

    /* --- D[i][l] *= beta --- */
    xorq    %rax, %rax
.Lmm2_p2_scale_vec:
    cmpq    %r9, %rax
    jge     .Lmm2_p2_scale_tail
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lmm2_p2_scale_vec
.Lmm2_p2_scale_tail:
    cmpq    %rcx, %rax
    jge     .Lmm2_p2_scale_done
    vmulsd  (%r14,%rax,8), %xmm1, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Lmm2_p2_scale_tail
.Lmm2_p2_scale_done:

    /* --- for j = 0 .. nj-1 : D[i][l] += tmp[i][j] * C[j][l] --- */
    movq    %r11, %r15              /* C row pointer */
    xorq    %rbp, %rbp              /* j = 0 */
.Lmm2_p2_j:
    cmpq    %rsi, %rbp
    jge     .Lmm2_p2_inext

    vmovsd  (%r13,%rbp,8), %xmm2    /* tmp[i][j] */
    vmovddup    %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   /* ymm2 = { s, s, s, s } */

    xorq    %rax, %rax              /* l = 0 */
.Lmm2_p2_l_vec:
    cmpq    %r9, %rax
    jge     .Lmm2_p2_l_tail
    vmovupd (%r15,%rax,8), %ymm4    /* C[j][l..l+3] */
    vmovupd (%r14,%rax,8), %ymm5    /* D[i][l..l+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lmm2_p2_l_vec
.Lmm2_p2_l_tail:
    cmpq    %rcx, %rax
    jge     .Lmm2_p2_j_next
    vmovsd  (%r15,%rax,8), %xmm4    /* C[j][l] */
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Lmm2_p2_l_tail
.Lmm2_p2_j_next:
    leaq    (%r15,%rcx,8), %r15     /* next row of C */
    incq    %rbp
    jmp     .Lmm2_p2_j

.Lmm2_p2_inext:
    leaq    (%r13,%rsi,8), %r13     /* next row of tmp */
    leaq    (%r14,%rcx,8), %r14     /* next row of D   */
    incq    %rbx
    jmp     .Lmm2_p2_i

.Lmm2_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
