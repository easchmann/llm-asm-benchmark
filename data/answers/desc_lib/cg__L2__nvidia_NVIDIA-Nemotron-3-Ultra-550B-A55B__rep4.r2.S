/* Conjugate Gradient for 7-point 3D Laplacian
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * x86-64, GNU assembler, AT&T syntax, System V ABI.
 * Uses AVX2 for BLAS kernels (dot, axpy, copy), scalar for Laplacian.
 */

.section .rodata
.align 8
six:    .double 6.0
half:   .double 0.5

.text
.global cg
.type cg, @function
cg:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers, set up frame.
     * Arguments (System V):
     *   rdi = nx, rsi = ny, rdx = nz, rcx = iters
     *   r8  = b,  r9  = x,  [rsp+8] = work (after return address)
     * ------------------------------------------------------------ */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load work (7th argument) */
    movq    56(%rsp), %rbp          /* work -> rbp */

    /* Move arguments to preserved registers */
    movq    %rdi, %r13              /* nx  -> r13 */
    movq    %rsi, %r14              /* ny  -> r14 */
    movq    %rdx, %r15              /* nz  -> r15 */
    movq    %rcx, %r11              /* iters -> r11 */
    movq    %r9,  %r12              /* x   -> r12 */
    /* b stays in r8 (read-only) */

    /* Compute n = nx * ny * nz -> rbx */
    movq    %r13, %rax
    imulq   %r14, %rax
    imulq   %r15, %rax
    movq    %rax, %rbx              /* n */

    /* ------------------------------------------------------------
     * Initial residual: r = b - A*x
     *   Compute A*x into Ap area (work + 2*n*8), then r = b - Ap.
     *   r stored at work (rbp), p = r (work + n*8).
     * ------------------------------------------------------------ */
    /* Compute Ap = A*x, store at work + 2*n*8 */
    leaq    (%rbp,%rbx,8), %rsi      /* rsi = work + n*8 (p area, used as temp for Ap) */
    leaq    (%rsi,%rbx,8), %rdi      /* rdi = work + 2*n*8 (Ap) */
    movq    %r12, %rsi               /* input = x */
    call    laplacian                /* Ap = A*x */

    /* r = b - Ap  (r at rbp, Ap at rbp+2*n*8, b at r8) */
    movq    %rbp, %rdi               /* rdi = r (output) */
    movq    %r8,  %rsi               /* rsi = b */
    leaq    (%rbp,%rbx,8), %rdx
    leaq    (%rdx,%rbx,8), %rdx      /* rdx = Ap (work + 2*n*8) */
    movq    %rbx, %rcx               /* count = n */
    call    vec_sub                  /* r = b - Ap */

    /* p = r (copy r to p area: work + n*8) */
    movq    %rbp, %rsi               /* src = r */
    leaq    (%rbp,%rbx,8), %rdi      /* dst = p */
    movq    %rbx, %rcx
    call    copy_vec

    /* dot_r = r^T r */
    movq    %rbp, %rsi
    movq    %rbp, %rdi
    movq    %rbx, %rcx
    call    dot_vec                  /* result in xmm0 */
    vmovsd  %xmm0, %xmm7             /* save dot_r in xmm7 */

    /* ------------------------------------------------------------
     * Main CG loop
     * ------------------------------------------------------------ */
.cg_loop:
    testq   %r11, %r11
    jz      .cg_done

    /* Ap = A * p  (p at work+n*8, Ap at work+2*n*8) */
    leaq    (%rbp,%rbx,8), %rsi      /* p */
    leaq    (%rsi,%rbx,8), %rdi      /* Ap */
    call    laplacian

    /* dot_pAp = p^T Ap */
    leaq    (%rbp,%rbx,8), %rsi      /* p */
    leaq    (%rsi,%rbx,8), %rdi      /* Ap */
    movq    %rbx, %rcx
    call    dot_vec                  /* result in xmm0 */
    vmovsd  %xmm0, %xmm6             /* dot_pAp */

    /* alpha = dot_r / dot_pAp */
    vdivsd  %xmm6, %xmm7, %xmm5      /* xmm5 = alpha */

    /* x = x + alpha * p */
    movq    %r12, %rdi               /* x */
    leaq    (%rbp,%rbx,8), %rsi      /* p */
    vmovsd  %xmm5, %xmm1             /* alpha in xmm1 */
    movq    %rbx, %rcx
    call    axpy_vec                 /* x += alpha * p */

    /* r = r - alpha * Ap */
    movq    %rbp, %rdi               /* r */
    leaq    (%rbp,%rbx,8), %rsi
    leaq    (%rsi,%rbx,8), %rsi      /* Ap */
    vmovsd  %xmm5, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vsubsd  %xmm5, %xmm2, %xmm1      /* xmm1 = -alpha */
    movq    %rbx, %rcx
    call    axpy_vec                 /* r += (-alpha) * Ap */

    /* dot_r_new = r^T r */
    movq    %rbp, %rsi
    movq    %rbp, %rdi
    movq    %rbx, %rcx
    call    dot_vec                  /* result in xmm0 */
    vmovsd  %xmm0, %xmm6             /* dot_r_new */

    /* beta = dot_r_new / dot_r */
    vdivsd  %xmm7, %xmm6, %xmm5      /* xmm5 = beta */

    /* p = r + beta * p  (p overwritten) */
    movq    %rbp, %rsi               /* r */
    leaq    (%rbp,%rbx,8), %rdi      /* p */
    vmovsd  %xmm5, %xmm1             /* beta */
    movq    %rbx, %rcx
    call    axpy_vec                 /* p = r + beta * p */

    /* dot_r = dot_r_new */
    vmovsd  %xmm6, %xmm7

    decq    %r11
    jmp     .cg_loop

.cg_done:
    /* Return dot_r in xmm0 */
    vmovsd  %xmm7, %xmm0

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* ============================================================
 * Scalar 7-point Laplacian
 * Input:  rsi = input pointer, rdi = output pointer
 * Uses preserved regs: r13=nx, r14=ny, r15=nz
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0-15
 * Preserves: rbx, rbp, r12-r15
 * ============================================================ */
laplacian:
    /* Load constant 6.0 */
    vmovsd  six(%rip), %xmm2

    /* Compute byte strides: stride_i_bytes = ny*nz*8, nz_bytes = nz*8 */
    movq    %r14, %r8
    imulq   %r15, %r8              /* r8 = ny*nz (elements) */
    shlq    $3, %r8                /* r8 = stride_i_bytes */
    movq    %r15, %r9
    shlq    $3, %r9                /* r9 = nz_bytes */

    /* Outer loop i (rax) */
    xorq    %rax, %rax
.loop_i:
    cmpq    %r13, %rax
    jge     .done_i

    /* base_i_bytes = i * stride_i_bytes */
    movq    %rax, %r10
    imulq   %r8, %r10              /* r10 = base_i_bytes */

    /* Middle loop j (rcx) */
    xorq    %rcx, %rcx
.loop_j:
    cmpq    %r14, %rcx
    jge     .done_j

    /* j * nz_bytes */
    movq    %rcx, %r11
    imulq   %r9, %r11              /* r11 = j * nz_bytes */

    /* src_row = rsi + base_i_bytes + j*nz_bytes */
    leaq    (%rsi,%r10,1), %r8
    addq    %r11, %r8              /* r8 = src_row */
    /* dst_row = rdi + base_i_bytes + j*nz_bytes */
    leaq    (%rdi,%r10,1), %r9
    addq    %r11, %r9              /* r9 = dst_row */

    /* Inner loop k (rdx) */
    xorq    %rdx, %rdx
.loop_k:
    cmpq    %r15, %rdx
    jge     .done_k

    /* Load center */
    vmovsd  (%r8), %xmm0
    /* sum = 6 * center */
    vmulsd  %xmm2, %xmm0, %xmm1    /* xmm1 = 6*center */

    /* i-1 neighbor */
    testq   %rax, %rax
    jz      .skip_im1
    movq    %r8, %r10
    subq    %r8, %r10? Wait, r8 is stride_i_bytes in r8? No, r8 is src_row.
    /* r8 holds stride_i_bytes? No, r8 holds src_row. stride_i_bytes is in... we overwrote r8. */
    /* We need stride_i_bytes. It was in r8 before loop_i. We saved it? No. */
    /* We must preserve stride_i_bytes and nz_bytes across loops. */
    /* Let's use r10 for stride_i_bytes, r11 for nz_bytes. */
    /* Recompute: r10 = stride_i_bytes, r11 = nz_bytes. */
    /* Actually, we have plenty of regs. Let's fix register allocation. */
    /* r8 = stride_i_bytes, r9 = nz_bytes (byte strides). */
    /* r10 = base_i_bytes, r11 = j*nz_bytes. */
    /* r8, r9 are constant. r10, r11 updated per i,j. */
    /* src_row in r12? No, r12 is callee-saved. Use r8? No. */
    /* Let's restart laplacian with clean register assignment. */
    jmp .laplacian_restart

/* --- Restarted Laplacian with correct register allocation --- */
.laplacian_restart:
    vmovsd  six(%rip), %xmm2

    /* Byte strides in r10, r11 (preserved across loops) */
    movq    %r14, %r10
    imulq   %r15, %r10
    shlq    $3, %r10               /* r10 = stride_i_bytes */
    movq    %r15, %r11
    shlq    $3, %r11               /* r11 = nz_bytes */

    xorq    %rax, %rax             /* i */
.outer_i:
    cmpq    %r13, %rax
    jge     .outer_i_done

    /* base_i = i * stride_i_bytes */
    movq    %rax, %rdx
    imulq   %r10, %rdx             /* rdx = base_i_bytes */

    xorq    %rcx, %rcx             /* j */
.outer_j:
    cmpq    %r14, %rcx
    jge     .outer_j_done

    /* j * nz_bytes */
    movq    %rcx, %r8
    imulq   %r11, %r8              /* r8 = j * nz_bytes */

    /* src_row = rsi + base_i + j*nz_bytes */
    leaq    (%rsi,%rdx,1), %r9
    addq    %r8, %r9               /* r9 = src_row */
    /* dst_row = rdi + base_i + j*nz_bytes */
    leaq    (%rdi,%rdx,1), %r8
    addq    %r8, %r8? No, r8 holds j*nz_bytes.
    leaq    (%rdi,%rdx,1), %r8
    addq    %r8, %r8? Messy.
    /* Use r8 for src_row, r9 for dst_row? But r8, r9 used for temps. */
    /* Let's use r8 for src_row, r9 for dst_row. */
    movq    %rsi, %r8
    addq    %rdx, %r8
    addq    %rcx, %r8? No, r8 = j*nz_bytes is in r8.
    /* Okay: r8 = j*nz_bytes. rdx = base_i. */
    leaq    (%rsi,%rdx,1), %r9
    addq    %r8, %r9               /* r9 = src_row */
    leaq    (%rdi,%rdx,1), %r8
    addq    %r8, %r8? No.
    leaq    (%rdi,%rdx,1), %r10    /* r10 = dst_row base */
    addq    %r8, %r10              /* r10 = dst_row */
    /* Now r9=src_row, r10=dst_row. r8=j*nz_bytes (dead). rdx=base_i. rcx=j. rax=i. */

    xorq    %rdx, %rdx             /* k */
.inner_k:
    cmpq    %r15, %rdx
    jge     .inner_k_done

    /* Load center */
    vmovsd  (%r9), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm1    /* xmm1 = 6*center */

    /* i-1 */
    testq   %rax, %rax
    jz      1f
    movq    %r9, %r8
    subq    %r10, %r8              /* r10 holds stride_i_bytes? No, r10 is dst_row. */
    /* stride_i_bytes is in... we lost it. We need a dedicated register for stride_i_bytes. */
    /* This is getting too register-pressure heavy for inline coding. */
    /* Let's use stack slots for the two byte-strides. */
    jmp .laplacian_stack

.laplacian_stack:
    /* Use stack for stride_i_bytes and nz_bytes. */
    pushq   %r10
    pushq   %r11
    /* Stack: 0(rsp)=stride_i_bytes, 8(rsp)=nz_bytes */
    vmovsd  six(%rip), %xmm2

    movq    %r14, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    movq    %rax, 0(%rsp)          /* stride_i_bytes */
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, 8(%rsp)          /* nz_bytes */

    xorq    %rax, %rax             /* i */
.L_i:
    cmpq    %r13, %rax
    jge     .L_i_done

    movq    %rax, %rdx
    imulq   0(%rsp), %rdx          /* rdx = base_i_bytes */

    xorq    %rcx, %rcx             /* j */
.L_j:
    cmpq    %r14, %rcx
    jge     .L_j_done

    movq    %rcx, %r8
    imulq   8(%rsp), %r8           /* r8 = j * nz_bytes */

    leaq    (%rsi,%rdx,1), %r9
    addq    %r8, %r9               /* r9 = src_row */
    leaq    (%rdi,%rdx,1), %r10
    addq    %r8, %r10              /* r10 = dst_row */

    xorq    %rdx, %rdx             /* k */
.L_k:
    cmpq    %r15, %rdx
    jge     .L_k_done

    vmovsd  (%r9), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm1    /* 6*center */

    /* i-1 */
    testq   %rax, %rax
    jz      .L_skip_im1
    movq    %r9, %r8
    subq    0(%rsp), %r8           /* -stride_i_bytes */
    vmovsd  (%r8), %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
.L_skip_im1:

    /* i+1 */
    movq    %rax, %r8
    incq    %r8
    cmpq    %r13, %r8
    jge     .L_skip_ip1
    movq    %r9, %r8
    addq    0(%rsp), %r8
    vmovsd  (%r8), %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
.L_skip_ip1:

    /* j-1 */
    testq   %rcx, %rcx
    jz      .L_skip_jm1
    movq    %r9, %r8
    subq    8(%rsp), %r8           /* -nz_bytes */
    vmovsd  (%r8), %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
.L_skip_jm1:

    /* j+1 */
    movq    %rcx, %r8
    incq    %r8
    cmpq    %r14, %r8
    jge     .L_skip_jp1
    movq    %r9, %r8
    addq    8(%rsp), %r8
    vmovsd  (%r8), %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
.L_skip_jp1:

    /* k-1 */
    testq   %rdx, %rdx
    jz      .L_skip_km1
    vmovsd  -8(%r9), %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
.L_skip_km1:

    /* k+1 */
    movq    %rdx, %r8
    incq    %r8
    cmpq    %r15, %r8
    jge     .L_skip_kp1
    vmovsd  8(%r9), %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
.L_skip_kp1:

    vmovsd  %xmm1, (%r10)

    addq    $8, %r9
    addq    $8, %r10
    incq    %rdx
    jmp     .L_k

.L_k_done:
    incq    %rcx
    jmp     .L_j

.L_j_done:
    incq    %rax
    jmp     .L_i

.L_i_done:
    popq    %r11
    popq    %r10
    ret

/* ============================================================
 * Vector subtraction: dst = src1 - src2
 * Input: rdi = dst, rsi = src1, rdx = src2, rcx = n
 * Clobbers: rax, rdx, ymm0-ymm1
 * ============================================================ */
vec_sub:
    testq   %rcx, %rcx
    jz      .sub_done
    movq    %rcx, %rax
    shrq    $3, %rax               /* n/4 */
    testq   %rax, %rax
    jz      .sub_rem
.sub_loop:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %rax
    jnz     .sub_loop
.sub_rem:
    andq    $7, %rcx
    jz      .sub_done
    movq    %rcx, %rax
    shrq    $1, %rax
    testq   %rax, %rax
    jz      .sub_scalar
.sub_loop2:
    vmovupd (%rsi), %xmm0
    vmovupd (%rdx), %xmm1
    vsubpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rdi)
    addq    $16, %rsi
    addq    $16, %rdx
    addq    $16, %rdi
    decq    %rax
    jnz     .sub_loop2
.sub_scalar:
    testq   $1, %rcx
    jz      .sub_done
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
.sub_done:
    ret

/* ============================================================
 * Vector dot product: xmm0 = sum(x[i]*y[i])
 * Input: rsi = x, rdi = y, rcx = n
 * Clobbers: rax, rdx, ymm0-ymm4
 * ============================================================ */
dot_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    testq   %rcx, %rcx
    jz      .dot_hadd
    movq    %rcx, %rax
    shrq    $4, %rax               /* n/16 */
    testq   %rax, %rax
    jz      .dot_rem
.dot_loop:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdi
    decq    %rax
    jnz     .dot_loop
.dot_rem:
    andq    $15, %rcx
    jz      .dot_hadd
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .dot_rem1
.dot_loop1:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .dot_loop1
.dot_rem1:
    andq    $3, %rcx
    jz      .dot_hadd
    movq    %rcx, %rax
.dot_loop_s:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdi), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .dot_loop_s
.dot_hadd:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    ret

/* ============================================================
 * AXPY: y += a * x
 * Input: rdi = y, rsi = x, xmm1 = a, rcx = n
 * Clobbers: rax, rdx, ymm0-ymm1
 * ============================================================ */
axpy_vec:
    testq   %rcx, %rcx
    jz      .axpy_done
    vbroadcastsd %xmm1, %ymm1
    movq    %rcx, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .axpy_rem
.axpy_loop:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .axpy_loop
.axpy_rem:
    andq    $7, %rcx
    jz      .axpy_done
    movq    %rcx, %rax
    shrq    $1, %rax
    testq   %rax, %rax
    jz      .axpy_scalar
.axpy_loop2:
    vmovupd (%rsi), %xmm0
    vmulpd  %xmm1, %xmm0, %xmm0
    vaddpd  (%rdi), %xmm0, %xmm0
    vmovupd %xmm0, (%rdi)
    addq    $16, %rsi
    addq    $16, %rdi
    decq    %rax
    jnz     .axpy_loop2
.axpy_scalar:
    testq   $1, %rcx
    jz      .axpy_done
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
.axpy_done:
    ret

/* ============================================================
 * Vector copy: y = x
 * Input: rdi = y, rsi = x, rcx = n
 * Clobbers: rax, rdx, ymm0
 * ============================================================ */
copy_vec:
    testq   %rcx, %rcx
    jz      .copy_done
    movq    %rcx, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    jz      .copy_rem
.copy_loop:
    vmovupd (%rsi), %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .copy_loop
.copy_rem:
    andq    $7, %rcx
    jz      .copy_done
    movq    %rcx, %rax
    shrq    $1, %rax
    testq   %rax, %rax
    jz      .copy_scalar
.copy_loop2:
    vmovupd (%rsi), %xmm0
    vmovupd %xmm0, (%rdi)
    addq    $16, %rsi
    addq    $16, %rdi
    decq    %rax
    jnz     .copy_loop2
.copy_scalar:
    testq   $1, %rcx
    jz      .copy_done
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdi)
.copy_done:
    ret

.size cg, .-cg
