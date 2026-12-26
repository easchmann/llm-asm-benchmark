/*
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work)
 *
 *  Unpreconditioned conjugate gradients for A x = b,
 *  A = 3D 7-point Laplacian (neighbours outside the grid = 0).
 *
 *  GNU assembler, AT&T syntax, x86-64, System V ABI.
 *  Uses only SSE2 / AVX / AVX2.  No function calls.
 */

    .text

/* ================================================================
 *  ROWSUB : dst[i] -= src[i] , i = 0 .. %r8-1
 *    in        : %rax = dst , %rdx = src , %r8  = cnt (may be 0)
 *    clobbers  : %rax %rdx %r10 %ymm0 %ymm1
 * ================================================================ */
    .macro  ROWSUB
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lrs_tail\@

.Lrs_vec\@:
    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    decq    %r10
    jnz     .Lrs_vec\@

.Lrs_tail\@:
    movq    %r8, %r10
    andq    $3, %r10
    jz      .Lrs_end\@

.Lrs_sca\@:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %r10
    jnz     .Lrs_sca\@

.Lrs_end\@:
    .endm

/* ================================================================
 *  MATVEC : dst = A * src      (3D 7 point Laplacian)
 *    in        : %rsi = src base , %rdi = dst base
 *    needs     : %rbx = nx , %rbp = ny , %r12 = nz , %r13 = N
 *    uses      : 32(%rsp), 40(%rsp) (scratch pointer saves)
 *    clobbers  : %rax %rcx %rdx %rsi %rdi %r8 %r9 %r10 %r11
 *                %ymm0 %ymm1 %ymm2 %ymm5
 * ================================================================ */
    .macro  MATVEC
    movq    %rsi, 32(%rsp)
    movq    %rdi, 40(%rsp)

    /* ---- 1) dst = 6 * src over all N points ---- */
    vbroadcastsd .LC6(%rip), %ymm5
    movq    %r13, %r8
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lmv1_tail\@

.Lmv1_vec\@:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r10
    jnz     .Lmv1_vec\@

.Lmv1_tail\@:
    movq    %r8, %r10
    andq    $3, %r10
    jz      .Lmv1_end\@

.Lmv1_sca\@:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r10
    jnz     .Lmv1_sca\@

.Lmv1_end\@:

    /* ---- 2) neighbours along k : rows of nz doubles ---- */
    movq    32(%rsp), %rsi
    movq    40(%rsp), %rdi
    movq    %rbx, %r11
    imulq   %rbp, %r11                 /* %r11 = nx*ny rows */
    testq   %r11, %r11
    jz      .Lmv2_end\@

.Lmv2_row\@:
    leaq    -1(%r12), %r8              /* nz-1 */
    testq   %r8, %r8
    jz      .Lmv2_next\@

    movq    %rdi, %rax                 /* row: dst -= src[+1] */
    leaq    8(%rsi), %rdx
    ROWSUB
    leaq    8(%rdi), %rax              /* row+1: dst -= src   */
    movq    %rsi, %rdx
    leaq    -1(%r12), %r8
    ROWSUB

.Lmv2_next\@:
    leaq    (%rsi,%r12,8), %rsi
    leaq    (%rdi,%r12,8), %rdi
    decq    %r11
    jnz     .Lmv2_row\@

.Lmv2_end\@:

    /* ---- 3) neighbours along j : pairs of rows in a slab ---- */
    movq    32(%rsp), %rsi
    movq    40(%rsp), %rdi
    movq    %rbx, %r11                 /* nx slabs */
.Lmv3_slab\@:
    testq   %r11, %r11
    jz      .Lmv3_end\@

    movq    %rbp, %rcx
    decq    %rcx                       /* ny-1 pairs */
    testq   %rcx, %rcx
    jz      .Lmv3_skip\@

.Lmv3_pair\@:
    movq    %r12, %r8
    movq    %rdi, %rax                 /* row j   -= row j+1 */
    leaq    (%rsi,%r12,8), %rdx
    ROWSUB
    leaq    (%rdi,%r12,8), %rax        /* row j+1 -= row j   */
    movq    %rsi, %rdx
    movq    %r12, %r8
    ROWSUB
    leaq    (%rsi,%r12,8), %rsi
    leaq    (%rdi,%r12,8), %rdi
    decq    %rcx
    jnz     .Lmv3_pair\@

.Lmv3_skip\@:
    leaq    (%rsi,%r12,8), %rsi        /* skip last row of the slab */
    leaq    (%rdi,%r12,8), %rdi
    decq    %r11
    jnz     .Lmv3_slab\@

.Lmv3_end\@:

    /* ---- 4) neighbours along i : slabs are ny*nz rows apart ---- */
    movq    32(%rsp), %rsi
    movq    40(%rsp), %rdi
    movq    %rbp, %r9
    imulq   %r12, %r9
    shlq    $3, %r9                    /* 8*ny*nz bytes */
    movq    %rbx, %r11
    decq    %r11
    imulq   %rbp, %r11                 /* (nx-1)*ny row pairs */
    testq   %r11, %r11
    jle     .Lmv4_end\@

.Lmv4_row\@:
    movq    %r12, %r8
    movq    %rdi, %rax                 /* row      -= row + ny*nz */
    leaq    (%rsi,%r9), %rdx
    ROWSUB
    leaq    (%rdi,%r9), %rax           /* row+off  -= row         */
    movq    %rsi, %rdx
    movq    %r12, %r8
    ROWSUB
    leaq    (%rsi,%r12,8), %rsi
    leaq    (%rdi,%r12,8), %rdi
    decq    %r11
    jnz     .Lmv4_row\@

.Lmv4_end\@:
    .endm

/* ================================================================
 *  DOT : %xmm0 = sum_i a[i]*b[i]
 *    in        : %rsi = a , %rdi = b , %r13 = N
 *    clobbers  : %rax %rcx %rsi %rdi %ymm0 %ymm1 %ymm2
 * ================================================================ */
    .macro  DOT
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %rax
    movq    %rax, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Ldot_tail\@

.Ldot_vec\@:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Ldot_vec\@

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_tail\@:
    andq    $3, %rax
    jz      .Ldot_end\@

.Ldot_sca\@:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Ldot_sca\@

.Ldot_end\@:
    .endm

/* ================================================================ */
    .p2align 4
    .globl  cg
    .type   cg, @function
cg:
    /* gather arguments in caller-saved regs first (rsp still at entry) */
    movq    %r8,  %r10                 /* b    */
    movq    8(%rsp), %r11              /* work */

    /* save callee-saved registers BEFORE overwriting them */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    movq    %rdi, %rbx                 /* nx */
    movq    %rsi, %rbp                 /* ny */
    movq    %rdx, %r12                 /* nz */
    movq    %rcx, %r15                 /* iters */
    movq    %r9,  %r14                 /* x */

    /* stack: 0 b, 8 r, 16 p, 24 Ap, 32/40 matvec save, 48 rr, 56 tmp */
    movq    %r10, 0(%rsp)              /* b */
    movq    %r11, 8(%rsp)              /* r  = work          */
    movq    %rbx, %r13
    imulq   %rbp, %r13
    imulq   %r12, %r13                 /* N = nx*ny*nz       */
    leaq    (,%r13,8), %rax
    addq    %rax, %r11
    movq    %r11, 16(%rsp)             /* p  = work + N      */
    addq    %rax, %r11
    movq    %r11, 24(%rsp)             /* Ap = work + 2*N    */

    /* ---- Ap = A x ---- */
    movq    %r14, %rsi
    movq    24(%rsp), %rdi
    MATVEC

    /* ---- r = b - A x ,  p = r ---- */
    movq    0(%rsp), %rax              /* b  */
    movq    24(%rsp), %rdx             /* Ax */
    movq    8(%rsp), %rcx              /* r  */
    movq    16(%rsp), %rsi             /* p  */
    movq    %r13, %r8
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lini_tail

.Lini_vec:
    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    vmovupd %ymm0, (%rsi)
    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %rsi
    decq    %r10
    jnz     .Lini_vec

.Lini_tail:
    movq    %r8, %r10
    andq    $3, %r10
    jz      .Lini_end

.Lini_sca:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %rsi
    decq    %r10
    jnz     .Lini_sca

.Lini_end:

    /* ---- rr = r.r ---- */
    movq    8(%rsp), %rsi
    movq    %rsi, %rdi
    DOT
    vmovsd  %xmm0, 48(%rsp)

    /* ============================================================ */
.Lloop:
    testq   %r15, %r15
    jle     .Ldone

    /* ---- Ap = A p ---- */
    movq    16(%rsp), %rsi
    movq    24(%rsp), %rdi
    MATVEC

    /* ---- pAp = p . Ap ---- */
    movq    16(%rsp), %rsi
    movq    24(%rsp), %rdi
    DOT

    /* ---- alpha = rr / pAp ---- */
    vmovsd  48(%rsp), %xmm1            /* rr */
    vdivsd  %xmm0, %xmm1, %xmm1        /* rr / pAp */
    vmovsd  %xmm1, 56(%rsp)
    vbroadcastsd 56(%rsp), %ymm8

    /* ---- x += alpha p ,  r -= alpha Ap ---- */
    movq    16(%rsp), %rax             /* p  */
    movq    %r14, %rcx                 /* x  */
    movq    24(%rsp), %rdx             /* Ap */
    movq    8(%rsp), %rsi              /* r  */
    movq    %r13, %r8
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lupd_tail

.Lupd_vec:
    vmovupd (%rax), %ymm0
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)
    vmovupd (%rdx), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm8, %ymm2, %ymm2
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    decq    %r10
    jnz     .Lupd_vec

.Lupd_tail:
    movq    %r8, %r10
    andq    $3, %r10
    jz      .Lupd_end

.Lupd_sca:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm8, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %r10
    jnz     .Lupd_sca

.Lupd_end:

    /* ---- rr_new = r.r  ,  beta = rr_new / rr ---- */
    movq    8(%rsp), %rsi
    movq    %rsi, %rdi
    DOT                              /* %xmm0 = rr_new */
    vmovsd  48(%rsp), %xmm1           /* rr_old */
    vdivsd  %xmm1, %xmm0, %xmm2       /* beta   */
    vmovsd  %xmm2, 56(%rsp)
    vmovsd  %xmm0, 48(%rsp)           /* rr = rr_new */
    vbroadcastsd 56(%rsp), %ymm9

    /* ---- p = r + beta p ---- */
    movq    8(%rsp), %rax              /* r */
    movq    16(%rsp), %rcx             /* p */
    movq    %r13, %r8
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lnewp_tail

.Lnewp_vec:
    vmovupd (%rax), %ymm0
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %r10
    jnz     .Lnewp_vec

.Lnewp_tail:
    movq    %r8, %r10
    andq    $3, %r10
    jz      .Lnewp_end

.Lnewp_sca:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r10
    jnz     .Lnewp_sca

.Lnewp_end:

    decq    %r15
    jmp     .Lloop

    /* ============================================================ */
.Ldone:
    vmovsd  48(%rsp), %xmm0            /* return r.r */
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   cg, .-cg

    .section .rodata
    .p2align 3
.LC6:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
