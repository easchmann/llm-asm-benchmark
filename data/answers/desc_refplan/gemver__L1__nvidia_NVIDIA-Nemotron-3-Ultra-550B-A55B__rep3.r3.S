/* gemver.s - x86-64 AVX2 implementation of gemver kernel
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V ABI: arguments in rdi, rsi, rdx, rcx, r8, r9, xmm0, xmm1,
 *               rest on stack (8,16,24,32 above rsp on entry).
 * Callee-saved: rbx, rbp, r12-r15, rsp.
 */

.section .text
.balign 32
.globl gemver
.type gemver, @function
gemver:
.cfi_startproc
    /* ---------- prologue: save callee-saved registers (5 regs = 40 bytes) ---------- */
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq   %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq   %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    pushq   %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    /* ---------- argument register mapping ---------- */
    /* rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
       xmm0 = alpha, xmm1 = beta
       Stack (after 5 pushes = 40 bytes): w at 48(%rsp), x at 56(%rsp), y at 64(%rsp), z at 72(%rsp) */

    movq    48(%rsp), %r10        /* w */
    movq    56(%rsp), %r11        /* x */
    movq    64(%rsp), %rbx        /* y */
    movq    72(%rsp), %r12        /* z */

    movq    %rsi, %r13            /* r13 = current row of A */
    movq    %rdi, %r14            /* r14 = n */
    movq    %r14, %r15
    andq    $-4, %r15             /* r15 = n & -4 (vector width) */
    shlq    $3, %rdi              /* rdi = n*8 (row stride in bytes) */

    /* alpha in xmm0, beta in xmm1 - preserved throughout */

    /* ============================================================
     * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ============================================================ */
    /* Move v1 pointer to r10 (clobbers w temporarily; will reload before step 4) */
    movq    %rcx, %r10            /* r10 = v1 */
    xorq    %rax, %rax            /* rax = row index i */
.Lrow_update:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%rax,8), %xmm2
    vmovsd  (%r8,%rax,8), %xmm3
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = u1[i] */
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = u2[i] */

    /* Vectorized inner loop over columns (4 doubles per iteration) */
    xorq    %rcx, %rcx            /* rcx = column index j */
.Lcol_update_vec:
    vmovupd (%r13,%rcx,8), %ymm4          /* A[i][j] */
    vmovupd (%r10,%rcx,8), %ymm5          /* v1[j] */
    vmovupd (%r9,%rcx,8), %ymm6           /* v2[j] */

    vmulpd  %ymm5, %ymm2, %ymm5           /* u1[i]*v1[j] */
    vmulpd  %ymm6, %ymm3, %ymm6           /* u2[i]*v2[j] */
    vaddpd  %ymm6, %ymm5, %ymm5           /* u1*v1 + u2*v2 */
    vaddpd  %ymm5, %ymm4, %ymm4           /* A + update */
    vmovupd %ymm4, (%r13,%rcx,8)          /* store back */

    addq    $4, %rcx
    cmpq    %r15, %rcx
    jne     .Lcol_update_vec

    /* Scalar tail for remaining columns */
    cmpq    %r14, %rcx
    jge     .Lrow_update_done
.Lcol_update_scalar:
    vmovsd  (%r13,%rcx,8), %xmm4
    vmovsd  (%r10,%rcx,8), %xmm5
    vmovsd  (%r9,%rcx,8), %xmm6
    vmulsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rcx,8)
    addq    $1, %rcx
    cmpq    %r14, %rcx
    jne     .Lcol_update_scalar

.Lrow_update_done:
    addq    $1, %rax
    addq    %rdi, %r13            /* advance to next row (rdi = n*8) */
    cmpq    %r14, %rax
    jne     .Lrow_update

    /* Reload w from stack (r10 was used for v1) */
    movq    48(%rsp), %r10        /* w */

    /* ============================================================
     * Step 2: x += beta * A^T * y
     * x[c] += beta * sum_r A[r][c] * y[r]
     * ============================================================ */
    movq    %rsi, %r13            /* reset row pointer to A */
    xorq    %rax, %rax            /* rax = row index r */
.Lrow_aty:
    /* Load y[r] and compute beta * y[r] */
    vmovsd  (%rbx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2   /* beta * y[r] */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = beta * y[r] */

    /* Vectorized over columns */
    xorq    %rcx, %rcx
.Lcol_aty_vec:
    vmovupd (%r11,%rcx,8), %ymm3      /* x[c] */
    vmovupd (%r13,%rcx,8), %ymm4      /* A[r][c] */
    vmulpd  %ymm4, %ymm2, %ymm4       /* beta*y[r]*A[r][c] */
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rcx,8)      /* x[c] += ... */

    addq    $4, %rcx
    cmpq    %r15, %rcx
    jne     .Lcol_aty_vec

    /* Scalar tail */
    cmpq    %r14, %rcx
    jge     .Lrow_aty_done
.Lcol_aty_scalar:
    vmovsd  (%r11,%rcx,8), %xmm3
    vmovsd  (%r13,%rcx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rcx,8)
    addq    $1, %rcx
    cmpq    %r14, %rcx
    jne     .Lcol_aty_scalar

.Lrow_aty_done:
    addq    $1, %rax
    addq    %rdi, %r13            /* next row */
    cmpq    %r14, %rax
    jne     .Lrow_aty

    /* ============================================================
     * Step 3: x += z
     * ============================================================ */
    xorq    %rcx, %rcx
.Lx_add_z_vec:
    vmovupd (%r11,%rcx,8), %ymm2
    vmovupd (%r12,%rcx,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rcx,8)
    addq    $4, %rcx
    cmpq    %r15, %rcx
    jne     .Lx_add_z_vec

    cmpq    %r14, %rcx
    jge     .Lx_add_z_done
.Lx_add_z_scalar:
    vmovsd  (%r11,%rcx,8), %xmm2
    vmovsd  (%r12,%rcx,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rcx,8)
    addq    $1, %rcx
    cmpq    %r14, %rcx
    jne     .Lx_add_z_scalar
.Lx_add_z_done:

    /* ============================================================
     * Step 4: w += alpha * A * x
     * w[i] += alpha * sum_j A[i][j] * x[j]
     * ============================================================ */
    movq    %rsi, %r13            /* reset row pointer to A */
    xorq    %rax, %rax            /* rax = row index i */
.Lrow_ax:
    /* Vectorized dot product: 4-way partial sums */
    vxorpd  %ymm2, %ymm2, %ymm2   /* ymm2 = partial sums */
    xorq    %rcx, %rcx
.Lcol_ax_vec:
    vmovupd (%r13,%rcx,8), %ymm3  /* A[i][j] */
    vmovupd (%r11,%rcx,8), %ymm4  /* x[j] */
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rcx
    cmpq    %r15, %rcx
    jne     .Lcol_ax_vec

    /* Horizontal sum of ymm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   /* xmm2[0] = sum of all 4 lanes */

    /* Scalar tail */
    cmpq    %r14, %rcx
    jge     .Lrow_ax_tail_done
.Lcol_ax_scalar:
    vmovsd  (%r13,%rcx,8), %xmm3
    vmovsd  (%r11,%rcx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $1, %rcx
    cmpq    %r14, %rcx
    jne     .Lcol_ax_scalar
.Lrow_ax_tail_done:

    /* Multiply by alpha and add to w[i] */
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r10,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%rax,8)

    addq    $1, %rax
    addq    %rdi, %r13            /* next row */
    cmpq    %r14, %rax
    jne     .Lrow_ax

    /* ============================================================
     * Epilogue
     * ============================================================ */
    vzeroupper
    popq    %r15
    .cfi_def_cfa_offset 40
    popq    %r14
    .cfi_def_cfa_offset 32
    popq    %r13
    .cfi_def_cfa_offset 24
    popq    %r12
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc

.size gemver, .-gemver
