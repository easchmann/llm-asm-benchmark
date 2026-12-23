/*
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * x86-64 Linux, System V ABI, GNU as (AT&T syntax), uses AVX/AVX2.
 *
 * Register map
 *   entry:  rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=tmp  r9=A
 *           56(%rsp)=B  64(%rsp)=C  72(%rsp)=D   (after the 6 pushes)
 *           xmm0=alpha  xmm1=beta
 *
 *   phase 1 (tmp = alpha*A*B):
 *     r15 = #rows left (ni), r13 = row of tmp, r14 = walking pointer in A,
 *     rbp = walking pointer in B (reset from r10=B base every row),
 *     r12 = k counter (nk), r9 = nj>>2 (vec chunks), r11 = nj&3 (tail),
 *     rax = scratch pointer over the tmp row, rbx = inner counter.
 *
 *   phase 2 (D = beta*D + tmp*C):
 *     r15 = #rows left (ni), r13 = walking pointer in tmp,
 *     r14 = row of D, r11 = C base, r10 = walking row of C (reset every row),
 *     r12 = j counter (nj), r9 = nl>>2, rdx = nl&3 (nk is no longer needed),
 *     rax/rbp = scratch pointers, rbx = inner counter.
 *
 *   ymm3 = broadcast beta, ymm2 = broadcast scalar, ymm4/ymm5 = temporaries.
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

    movq    %r8,  %r13                /* row of tmp */
    movq    %r9,  %r14                /* A (walking pointer over the whole matrix) */

    movq    %rsi, %r9
    shrq    $2, %r9                   /* nj / 4  = number of 4-wide chunks */
    movq    %rsi, %r11
    andq    $3, %r11                  /* nj & 3  = tail length */
    movq    %rdi, %r15                /* rows of tmp left */

.L1_row:
    /* clear the current tmp row */
    movq    %r13, %rax
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %r9,  %rbx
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

    movq    %r10, %rbp                /* B row 0 of this i */
    movq    %rdx, %r12                /* k counter = nk */

.L1_k:
    /* s = alpha * A[i][k] */
    vmulsd  (%r14), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    movq    %r13, %rax                /* tmp row again */
    movq    %r9,  %rbx
    testq   %rbx, %rbx
    je      .L1_k_tail
.L1_vec:
    vmulpd  %ymm2, (%rbp), %ymm4
    vaddpd  (%rax), %ymm4, %ymm5
    vmovupd %ymm5, (%rax)
    addq    $32, %rax
    addq    $32, %rbp
    decq    %rbx
    jne     .L1_vec
.L1_k_tail:
    movq    %r11, %rbx
    testq   %rbx, %rbx
    je      .L1_k_next
.L1_s:
    vmulsd  %xmm2, (%rbp), %xmm4
    vaddsd  (%rax), %xmm4, %ymm5
    /* keep it scalar: */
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
    movq    %r8,  %r13                /* row of tmp */

    movq    %rcx, %r9
    shrq    $2, %r9                   /* nl / 4 */
    movq    %rcx, %rdx
    andq    $3, %rdx                  /* nl & 3   (nk is finished with) */

    vbroadcastsd %xmm1, %ymm3         /* beta */
    movq    %rdi, %r15                /* rows of D left */

.L2_row:
    /* D[i][*] *= beta */
    movq    %r14, %rax
    movq    %r9,  %rbx
    testq   %rbx, %rbx
    je      .L2_scale_tail
.L2_scale_vec:
    vmulpd  %ymm3, (%rax), %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    decq    %rbx
    jne     .L2_scale_vec
.L2_scale_tail:
    movq    %rdx, %rbx
    testq   %rbx, %rbx
    je      .L2_scale_done
.L2_scale_s:
    vmulsd  %xmm3, (%rax), %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    decq    %rbx
    jne     .L2_scale_s
.L2_scale_done:

    movq    %r11, %r10                /* row 0 of C for this i */
    movq    %rsi, %r12                /* j counter = nj */

.L2_j:
    vbroadcastsd (%r13), %ymm2        /* s = tmp[i][j] */

    movq    %r14, %rax                /* D row */
    movq    %r10, %rbp                /* C row */
    movq    %r9,  %rbx
    testq   %rbx, %rbx
    je      .L2_acc_tail
.L2_acc_vec:
    vmulpd  %ymm2, (%rbp), %ymm4
    vaddpd  (%rax), %ymm4, %ymm5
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
    vmulsd  %xmm2, (%rbp), %xmm4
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
