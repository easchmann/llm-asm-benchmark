/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * x86-64 Linux, System V ABI, GNU as (AT&T syntax), AVX/AVX2 only (no AVX-512).
 *
 *   A : ni x nk   B : nk x nj   C : nj x nl   tmp : ni x nj   D : ni x nl
 *   all row-major; computes D = beta*D + (alpha*A*B)*C
 *
 * Register map
 *   entry:  rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=tmp  r9=A
 *           56(%rsp)=B  64(%rsp)=C  72(%rsp)=D   (after the six pushes)
 *           xmm0=alpha  xmm1=beta
 *
 *   phase 1 (tmp = alpha * A * B):
 *     r15 = rows of tmp left, r13 = current row of tmp,
 *     r14 = walking pointer over A, rbp = walking pointer over B,
 *     r10 = B base, r12 = k counter,
 *     r9 = nj/4 (vector chunks), r11 = nj mod 4 (tail),
 *     rax = scratch pointer over the tmp row, rbx = inner counter.
 *
 *   phase 2 (D = beta * D + tmp * C):
 *     r15 = rows of D left, r13 = walking pointer over the tmp row,
 *     r14 = current row of D, r11 = C base, r10 = walking pointer over C,
 *     rbp = scratch pointer over the C row, r12 = j counter,
 *     r9 = nl/4, rdx = nl mod 4 (nk is no longer needed),
 *     rax = scratch pointer over the D row, rbx = inner counter.
 *
 *   ymm3 = beta, ymm2 = broadcast value, ymm4/ymm5 = temporaries.
 *
 * NOTE on syntax: in 3-operand AVX forms the memory operand is always placed
 * as the *first* printed (AT&T) source operand, e.g.  vaddpd (%rax), %ymm4,
 * %ymm5.  All accesses are unaligned (vmovupd / vmovsd).
 */

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10            /* B */

    /* ---------------- phase 1: tmp = alpha * A * B ---------------- */

    movq    %r8, %r13                 /* row of tmp */
    movq    %r9, %r14                 /* walking pointer over A */

    movq    %rsi, %r9
    shrq    $2, %r9                   /* nj / 4 */
    movq    %rsi, %r11
    andq    $3, %r11                  /* nj mod 4 */
    movq    %rdi, %r15                /* rows of tmp left */

.L1_row:
    /* ---- clear the current row of tmp (its contents are undefined) ---- */
    movq    %r13, %rax
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %r9, %rbx
    testq   %rbx, %rbx
    je      .L1_clr_tail
.L1_clr_vec:
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    decq    %rbx
    jne     .L1_clr_vec
.L1_clr_tail:
    movq    %r11, %rbx
    testq   %rbx, %rbx
    je      .L1_clr_done
.L1_clr_s:
    vmovsd  %xmm2, (%rax)             /* writes +0.0 */
    addq    $8, %rax
    decq    %rbx
    jne     .L1_clr_s
.L1_clr_done:

    movq    %r10, %rbp                /* B, row 0 for this i */
    movq    %rdx, %r12                /* k counter = nk */

.L1_k:
    /* s = alpha * A[i][k], broadcast over ymm2 */
    vmulsd  (%r14), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    movq    %r13, %rax                /* tmp row, restarted for every k */
    movq    %r9, %rbx
    testq   %rbx, %rbx
    je      .L1_vec_tail
.L1_vec:
    vmulpd  (%rbp), %ymm2, %ymm4      /* B[k][j..] * s */
    vaddpd  (%rax), %ymm4, %ymm5      /* tmp[i][j..] + ... */
    vmovupd %ymm5, (%rax)
    addq    $32, %rax
    addq    $32, %rbp
    decq    %rbx
    jne     .L1_vec
.L1_vec_tail:
    movq    %r11, %rbx
    testq   %rbx, %rbx
    je      .L1_k_next
.L1_s:
    vmulsd  (%rbp), %xmm2, %xmm4
    vaddsd  (%rax), %xmm4, %xmm5
    vmovsd  %xmm5, (%rax)
    addq    $8, %rax
    addq    $8, %rbp
    decq    %rbx
    jne     .L1_s

.L1_k_next:
    addq    $8, %r14                  /* next element of row i of A */
    decq    %r12
    jne     .L1_k

    leaq    (%r13, %rsi, 8), %r13     /* next row of tmp */
    decq    %r15
    jne     .L1_row

    /* ---------------- phase 2: D = beta * D + tmp * C ---------------- */

    movq    64(%rsp), %r11            /* C */
    movq    72(%rsp), %r14            /* row of D */
    movq    %r8, %r13                 /* row of tmp */

    movq    %rcx, %r9
    shrq    $2, %r9                   /* nl / 4 */
    movq    %rcx, %rdx
    andq    $3, %rdx                  /* nl mod 4 */

    vbroadcastsd %xmm1, %ymm3         /* beta */
    movq    %rdi, %r15                /* rows of D left */

.L2_row:
    /* ---- D[i][*] *= beta ---- */
    movq    %r14, %rax
    movq    %r9, %rbx
    testq   %rbx, %rbx
    je      .L2_scale_tail
.L2_scale_vec:
    vmulpd  (%rax), %ymm3, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    decq    %rbx
    jne     .L2_scale_vec
.L2_scale_tail:
    movq    %rdx, %rbx
    testq   %rbx, %rbx
    je      .L2_scale_done
.L2_scale_s:
    vmulsd  (%rax), %xmm3, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    decq    %rbx
    jne     .L2_scale_s
.L2_scale_done:

    movq    %r11, %r10                /* C, row 0 for this i */
    movq    %rsi, %r12                /* j counter = nj */

.L2_j:
    vbroadcastsd (%r13), %ymm2        /* s = tmp[i][j] */

    movq    %r14, %rax                /* row of D, restarted for every j */
    movq    %r10, %rbp                /* row j of C */
    movq    %r9, %rbx
    testq   %rbx, %rbx
    je      .L2_acc_tail
.L2_acc_vec:
    vmulpd  (%rbp), %ymm2, %ymm4      /* C[j][l..] * s */
    vaddpd  (%rax), %ymm4, %ymm5      /* D[i][l..] + ... */
    vmovupd %ymm5, (%rax)
    addq    $32, %rax
    addq    $32, %rbp
    decq    %rbx
    jne     .L2_acc_vec
.L2_acc_tail:
    movq    %rdx, %rbx
    testq   %rbx, %rbx
    je      .L2_j_next
.L2_acc_s:
    vmulsd  (%rbp), %xmm2, %xmm4
    vaddsd  (%rax), %xmm4, %xmm5
    vmovsd  %xmm5, (%rax)
    addq    $8, %rax
    addq    $8, %rbp
    decq    %rbx
    jne     .L2_acc_s

.L2_j_next:
    addq    $8, %r13                  /* next element of the tmp row */
    leaq    (%r10, %rcx, 8), %r10     /* next row of C */
    decq    %r12
    jne     .L2_j

    leaq    (%r14, %rcx, 8), %r14     /* next row of D */
    decq    %r15
    jne     .L2_row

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
