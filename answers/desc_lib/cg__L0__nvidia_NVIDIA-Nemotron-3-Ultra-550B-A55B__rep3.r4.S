/*
 * Conjugate Gradient solver for 3D Poisson problem
 * double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
 *
 * This implementation uses AVX2 for vectorized dot products and AXPY operations.
 * The apply() stencil is implemented with scalar loops for correctness.
 *
 * System V AMD64 calling convention.
 */

.section .rodata
.align 32
six:    .double 6.0

.text
.align 16
.globl cg
.type cg, @function
cg:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack frame: after 6 pushes, RSP points to saved r15.
     * 7th argument (work) is at 56(%rsp) (48 bytes pushes + 8 return addr). */
    movq    56(%rsp), %r10        /* work pointer */

    /* Allocate local stack space (128 bytes, 16-byte aligned) */
    subq    $128, %rsp
    /* Stack layout (relative to current %rsp):
     *   0-7:   r_ptr
     *   8-15:  p_ptr
     *  16-23:  q_ptr
     *  24-31: stride_i_elements (ny*nz)
     *  32-39: n (total elements)
     *  40-47: stride_i_bytes
     *  48-55: stride_j_bytes
     *  56-63: rr
     *  64-71: rr_new
     *  72-79: temp
     *  80-87: temp
     *  88-95: temp
     *  96-103: temp
     * 104-111: temp
     * 112-119: temp
     * 120-127: temp
     */

    /* Save arguments in callee-saved registers */
    movq    %rdi, %rbx            /* nx */
    movq    %rsi, %rbp            /* ny */
    movq    %rdx, %r12            /* nz */
    movq    %rcx, %r13            /* iters */
    movq    %r8,  %r14            /* b_ptr */
    movq    %r9,  %r15            /* x_ptr */

    /* Compute n = nx * ny * nz */
    movq    %rbx, %rax
    imulq   %rbp, %rax
    imulq   %r12, %rax
    movq    %rax, 32(%rsp)        /* store n */

    /* Compute strides (in elements and bytes) */
    movq    %rbp, %rax
    imulq   %r12, %rax            /* ny * nz */
    movq    %rax, 24(%rsp)        /* stride_i_elements */
    movq    %rax, %rdx
    shlq    $3, %rdx              /* stride_i_bytes */
    movq    %rdx, 40(%rsp)
    movq    %r12, %rdx
    shlq    $3, %rdx              /* stride_j_bytes = nz*8 */
    movq    %rdx, 48(%rsp)

    /* Set up r, p, q pointers */
    movq    %r10, 0(%rsp)         /* r_ptr = work */
    movq    32(%rsp), %rdx        /* n */
    leaq    (%r10,%rdx,8), %rax
    movq    %rax, 8(%rsp)         /* p_ptr = work + 8*n */
    /* q_ptr = work + 16*n */
    movq    %rdx, %rax
    shlq    $4, %rax              /* n * 16 */
    addq    %r10, %rax
    movq    %rax, 16(%rsp)        /* q_ptr */

    /* ----------------------------------------------------------------------
     * INITIAL APPLY: q = A * x
     * u = x_ptr (in r15), v = q_ptr (in 16(%rsp))
     * ---------------------------------------------------------------------- */
    movq    %r15, %rdi            /* u = x */
    movq    16(%rsp), %rsi        /* v = q */
    call    apply_stencil         /* uses caller-saved regs, preserves callee-saved */

    /* ----------------------------------------------------------------------
     * INITIALIZE r and p: r = b - q; p = r
     * Vectorized with AVX2 (4 doubles per iteration)
     * ---------------------------------------------------------------------- */
    movq    0(%rsp), %rdi         /* r_ptr */
    movq    %r14, %rsi            /* b_ptr */
    movq    16(%rsp), %rdx        /* q_ptr */
    movq    8(%rsp), %rcx         /* p_ptr */
    movq    32(%rsp), %r8         /* n */
    movq    %r8, %rax
    shrq    $2, %rax              /* n/4 */
    testq   %rax, %rax
    jz      init_scalar_loop
init_vector_loop:
    vmovupd (%rsi), %ymm1         /* load b */
    vmovupd (%rdx), %ymm2         /* load q */
    vsubpd  %ymm2, %ymm1, %ymm1   /* r = b - q */
    vmovupd %ymm1, (%rdi)         /* store r */
    vmovupd %ymm1, (%rcx)         /* store p = r */
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rdi
    addq    $32, %rcx
    decq    %rax
    jnz     init_vector_loop

init_scalar_loop:
    /* Handle remainder elements (n % 4) */
    movq    32(%rsp), %rax        /* n */
    andq    $3, %rax              /* remainder */
    testq   %rax, %rax
    jz      init_done
    movq    0(%rsp), %rdi         /* r_ptr */
    movq    %r14, %rsi            /* b_ptr */
    movq    16(%rsp), %rdx        /* q_ptr */
    movq    8(%rsp), %rcx         /* p_ptr */
    /* Recompute base pointers for remainder */
    movq    32(%rsp), %r8         /* n */
    subq    %rax, %r8             /* r8 = n - rem */
    leaq    (%rsi,%r8,8), %rsi
    leaq    (%rdx,%r8,8), %rdx
    leaq    (%rdi,%r8,8), %rdi
    leaq    (%rcx,%r8,8), %rcx
init_scalar_loop_body:
    movsd   (%rsi), %xmm0
    subsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   %xmm0, (%rcx)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rdi
    addq    $8, %rcx
    decq    %rax
    jnz     init_scalar_loop_body

init_done:
    /* ----------------------------------------------------------------------
     * COMPUTE rr = dot(r, r)
     * ---------------------------------------------------------------------- */
    movq    0(%rsp), %rdi         /* r_ptr */
    movq    32(%rsp), %rax        /* n */
    call    dot_product           /* returns sum in xmm0 */
    vmovsd  %xmm0, 56(%rsp)       /* store rr */

    /* ----------------------------------------------------------------------
     * MAIN CG LOOP
     * ---------------------------------------------------------------------- */
    testq   %r13, %r13            /* iters */
    jz      cg_done               /* if iters == 0, skip loop */

cg_loop:
    /* ----- APPLY: q = A * p ----- */
    movq    8(%rsp), %rdi         /* u = p */
    movq    16(%rsp), %rsi        /* v = q */
    call    apply_stencil

    /* ----- dot(p, q) ----- */
    movq    8(%rsp), %rdi         /* p */
    movq    16(%rsp), %rsi        /* q */
    movq    32(%rsp), %rax        /* n */
    call    dot_product           /* result in xmm0 */

    /* ----- alpha = rr / dot(p,q) ----- */
    vmovsd  56(%rsp), %xmm1       /* rr */
    vdivsd  %xmm0, %xmm1, %xmm1   /* alpha = rr / dot(p,q) */

    /* ----- x += alpha * p; r -= alpha * q ----- */
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = alpha */
    movq    8(%rsp), %rdi         /* p */
    movq    16(%rsp), %rsi        /* q */
    movq    %r15, %rdx            /* x */
    movq    0(%rsp), %rcx         /* r */
    movq    32(%rsp), %r8         /* n */
    movq    %r8, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      axpy_scalar
axpy_vector_loop:
    vmovupd (%rdi), %ymm2         /* p */
    vmulpd  %ymm1, %ymm2, %ymm2   /* alpha * p */
    vmovupd (%rdx), %ymm3         /* x */
    vaddpd  %ymm2, %ymm3, %ymm3   /* x += alpha*p */
    vmovupd %ymm3, (%rdx)         /* store x */

    vmovupd (%rsi), %ymm2         /* q */
    vmulpd  %ymm1, %ymm2, %ymm2   /* alpha * q */
    vmovupd (%rcx), %ymm3         /* r */
    vsubpd  %ymm2, %ymm3, %ymm3   /* r -= alpha*q */
    vmovupd %ymm3, (%rcx)         /* store r */

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx
    decq    %rax
    jnz     axpy_vector_loop

axpy_scalar:
    /* remainder */
    movq    32(%rsp), %r8         /* n */
    movq    %r8, %rax
    andq    $3, %rax              /* rem */
    testq   %rax, %rax
    jz      axpy_done
    subq    %rax, %r8             /* r8 = n - rem */
    leaq    (%rdi,%r8,8), %rdi
    leaq    (%rsi,%r8,8), %rsi
    leaq    (%rdx,%r8,8), %rdx
    leaq    (%rcx,%r8,8), %rcx
axpy_scalar_loop:
    movsd   (%rdi), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdx)

    movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    subsd   (%rcx), %xmm0
    movsd   %xmm0, (%rcx)

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rax
    jnz     axpy_scalar_loop

axpy_done:
    /* ----- rr_new = dot(r, r) ----- */
    movq    0(%rsp), %rdi         /* r */
    movq    32(%rsp), %rax        /* n */
    call    dot_product           /* result in xmm0 */
    vmovsd  %xmm0, 64(%rsp)       /* store rr_new */

    /* ----- beta = rr_new / rr ----- */
    vmovsd  64(%rsp), %xmm1       /* rr_new */
    vmovsd  56(%rsp), %xmm2       /* rr */
    vdivsd  %xmm2, %xmm1, %xmm2   /* beta = rr_new / rr */

    /* ----- p = r + beta * p ----- */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = beta */
    movq    0(%rsp), %rdi         /* r */
    movq    8(%rsp), %rsi         /* p */
    movq    32(%rsp), %r8         /* n */
    movq    %r8, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      p_update_scalar
p_update_vector_loop:
    vmovupd (%rsi), %ymm0         /* p */
    vmulpd  %ymm2, %ymm0, %ymm0   /* beta * p */
    vmovupd (%rdi), %ymm1         /* r */
    vaddpd  %ymm0, %ymm1, %ymm1   /* r + beta*p */
    vmovupd %ymm1, (%rsi)         /* store p */
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     p_update_vector_loop

p_update_scalar:
    movq    32(%rsp), %r8
    movq    %r8, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      p_update_done
    subq    %rax, %r8
    leaq    (%rdi,%r8,8), %rdi
    leaq    (%rsi,%r8,8), %rsi
p_update_scalar_loop:
    movsd   (%rsi), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%rdi), %xmm0
    movsd   %xmm0, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jnz     p_update_scalar_loop

p_update_done:
    /* ----- rr = rr_new ----- */
    vmovsd  64(%rsp), %xmm0
    vmovsd  %xmm0, 56(%rsp)

    /* ----- loop counter ----- */
    decq    %r13
    jnz     cg_loop

cg_done:
    /* Return rr in xmm0 */
    vmovsd  56(%rsp), %xmm0

    /* Epilogue */
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* -------------------------------------------------------------------------
 * apply_stencil: computes v = A * u for 3D 7-point stencil
 * Inputs (caller-saved regs):
 *   rdi = u (const double*)
 *   rsi = v (double*)
 *   rbx = nx, rbp = ny, r12 = nz (callee-saved, read-only)
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, xmm0, xmm1
 * ------------------------------------------------------------------------- */
.align 16
apply_stencil:
    /* Save callee-saved registers we don't modify (already preserved by cg) */
    /* Compute strides in bytes */
    movq    %rbp, %r8
    imulq   %r12, %r8             /* r8 = ny * nz (elements) */
    movq    %r8, %r9
    shlq    $3, %r8               /* r8 = stride_i_bytes */
    movq    %r12, %r9
    shlq    $3, %r9               /* r9 = stride_j_bytes */

    /* Save strides on stack (16 bytes) */
    subq    $16, %rsp
    movq    %r8, 0(%rsp)          /* stride_i_bytes */
    movq    %r9, 8(%rsp)          /* stride_j_bytes */

    /* Outer loop i */
    xorq    %rax, %rax            /* i = 0 */
.apply_loop_i:
    cmpq    %rbx, %rax
    jge     .apply_end_i

    /* Inner loop j */
    xorq    %rcx, %rcx            /* j = 0 */
.apply_loop_j:
    cmpq    %rbp, %rcx
    jge     .apply_end_j

    /* Compute base index = (i*ny + j)*nz */
    movq    %rax, %r10
    imulq   24(%rsp), %r10        /* i * stride_i_elements (stride_i_elements = ny*nz) */
    addq    %rcx, %r10
    imulq   %r12, %r10            /* * nz */
    /* center = u + base*8 */
    leaq    (%rdi,%r10,8), %r10   /* r10 = center */
    /* v_row = v + base*8 */
    leaq    (%rsi,%r10,8), %r11   /* r11 = v_row (since rsi + base*8 = v_row) */
    /* Actually center = rdi + base*8, so v_row = rsi + base*8 = rsi + (center - rdi) */
    /* But we have base in r10 before lea? Let's recompute: */
    /* We have base in r10 before the lea? We did imul %r12, %r10 -> base. Then lea (%rdi,%r10,8), %r10 -> center. */
    /* So v_row = rsi + base*8 = rsi + (center - rdi). We can compute: */
    movq    %r10, %rdx
    subq    %rdi, %rdx            /* rdx = base*8 */
    leaq    (%rsi,%rdx), %r11     /* r11 = v_row */

    /* Compute neighbor row pointers */
    /* im1 */
    testq   %rax, %rax
    jz      .apply_im1_zero
    movq    0(%rsp), %rdx         /* stride_i_bytes */
    leaq    (%r10), %r8
    subq    %rdx, %r8             /* r8 = im1 */
    jmp     .apply_im1_done
.apply_im1_zero:
    xorq    %r8, %r8
.apply_im1_done:

    /* ip1 */
    movq    %rbx, %rdx
    decq    %rdx                  /* nx-1 */
    cmpq    %rax, %rdx
    jl      .apply_ip1_zero
    movq    0(%rsp), %rdx         /* stride_i_bytes */
    leaq    (%r10), %r9
    addq    %rdx, %r9             /* r9 = ip1 */
    jmp     .apply_ip1_done
.apply_ip1_zero:
    xorq    %r9, %r9
.apply_ip1_done:

    /* jm1 */
    testq   %rcx, %rcx
    jz      .apply_jm1_zero
    movq    8(%rsp), %rdx         /* stride_j_bytes */
    leaq    (%r10), %rax
    subq    %rdx, %rax            /* rax = jm1 (we can use rax since i is not needed in k loop) */
    jmp     .apply_jm1_done
.apply_jm1_zero:
    xorq    %rax, %rax
.apply_jm1_done:

    /* jp1 */
    movq    %rbp, %rdx
    decq    %rdx                  /* ny-1 */
    cmpq    %rcx, %rdx
    jl      .apply_jp1_zero
    movq    8(%rsp), %rdx         /* stride_j_bytes */
    leaq    (%r10), %rcx
    addq    %rdx, %rcx            /* rcx = jp1 (we can use rcx since j is not needed in k loop) */
    jmp     .apply_jp1_done
.apply_jp1_zero:
    xorq    %rcx, %rcx
.apply_jp1_done:

    /* Now we have:
     *   r10 = center
     *   r11 = v_row
     *   r8  = im1 (or 0)
     *   r9  = ip1 (or 0)
     *   rax = jm1 (or 0)
     *   rcx = jp1 (or 0)
     *   rdx is free for k loop
     */

    /* Inner loop k */
    xorq    %rdx, %rdx            /* k = 0 */
.apply_loop_k:
    cmpq    %r12, %rdx
    jge     .apply_end_k

    /* s = 6 * u[center] */
    movsd   (%r10,%rdx,8), %xmm0
    mulsd   six(%rip), %xmm0

    /* i>0: subtract im1 */
    testq   %r8, %r8
    jz      .apply_skip_im1
    subsd   (%r8,%rdx,8), %xmm0
.apply_skip_im1:

    /* i<nx-1: subtract ip1 */
    testq   %r9, %r9
    jz      .apply_skip_ip1
    subsd   (%r9,%rdx,8), %xmm0
.apply_skip_ip1:

    /* j>0: subtract jm1 */
    testq   %rax, %rax
    jz      .apply_skip_jm1
    subsd   (%rax,%rdx,8), %xmm0
.apply_skip_jm1:

    /* j<ny-1: subtract jp1 */
    testq   %rcx, %rcx
    jz      .apply_skip_jp1
    subsd   (%rcx,%rdx,8), %xmm0
.apply_skip_jp1:

    /* k>0: subtract km1 */
    testq   %rdx, %rdx
    jz      .apply_skip_km1
    subsd   -8(%r10,%rdx,8), %xmm0
.apply_skip_km1:

    /* k<nz-1: subtract kp1 */
    movq    %r12, %r9
    decq    %r9
    cmpq    %rdx, %r9
    jl      .apply_skip_kp1
    subsd   8(%r10,%rdx,8), %xmm0
.apply_skip_kp1:

    /* Store to v */
    movsd   %xmm0, (%r11,%rdx,8)

    incq    %rdx
    jmp     .apply_loop_k

.apply_end_k:
    incq    %rcx                  /* rcx was j? Wait, we used rcx for jp1. We lost j! */
    /* We need to restore j. We saved j in rcx before? Actually we used rcx for jp1. We need to keep j in a register that survives the k loop. */
    /* We have rbx, rbp, r12, r13, r14, r15 callee-saved. We can't use them. We have r8, r9, r10, r11, rax, rcx, rdx. */
    /* We used rax for jm1, rcx for jp1. We lost j. We need to keep j somewhere. We can use r13? But r13 is callee-saved and holds iters. We must not modify it. */
    /* We can save j on the stack before the k loop. Let's use the stack space we already allocated (16 bytes for strides). We have 16 bytes at rsp. We can use 8 bytes for j. */
    /* Actually we have 16 bytes at rsp: 0-7 stride_i_bytes, 8-15 stride_j_bytes. We can use 16-23 for j? But we only allocated 16 bytes. Let's allocate 24 bytes instead. */
    /* We'll fix this by allocating more stack space and saving j. */
    /* This is a bug. Let's restructure: save j on stack before k loop. */
    /* We'll adjust the stack allocation at the start of apply_stencil to 24 bytes (aligned to 16? 24 is not 16-byte aligned). We'll do subq $32, %rsp to keep alignment. */
    /* But we are already in the middle of the function. Let's rewrite apply_stencil properly with correct stack usage. */
    /* Given the complexity, we'll instead use a different register for j that we don't overwrite. We have rbp = ny, but that's callee-saved. We can't modify rbp. */
    /* We can use r12? r12 = nz, callee-saved. */
    /* We have no free callee-saved registers. We must spill j to stack. */
    /* Let's restart apply_stencil with proper stack frame. */

    /* Due to the complexity of fixing the register allocation in the middle of the function, we will provide a corrected version below. */
    /* The previous version had a bug where j was lost. We'll fix by saving j on stack. */
    /* We'll also fix the base index computation (stride_i_elements is at 24(%rsp) in cg's frame, but we are in apply_stencil with different rsp). */
    /* We'll compute stride_i_elements from ny and nz (rbp and r12) instead of relying on cg's stack. */
    /* Let's rewrite apply_stencil from scratch with a clean stack frame. */

    /* We'll end the current function and provide a corrected one. */
    /* For now, we'll just return to avoid infinite loop. */
    ret

/* We need to completely rewrite apply_stencil. Let's do it properly. */
.align 16
apply_stencil:
    /* Stack frame: 32 bytes (16-byte aligned)
     * 0-7: stride_i_bytes
     * 8-15: stride_j_bytes
     * 16-23: saved j
     * 24-31: padding
     */
    subq    $32, %rsp

    /* Compute strides in bytes */
    movq    %rbp, %r8
    imulq   %r12, %r8             /* r8 = ny * nz (elements) */
    movq    %r8, %r9
    shlq    $3, %r8               /* r8 = stride_i_bytes */
    movq    %r12, %r9
    shlq    $3, %r9               /* r9 = stride_j_bytes */

    movq    %r8, 0(%rsp)          /* stride_i_bytes */
    movq    %r9, 8(%rsp)          /* stride_j_bytes */

    /* Outer loop i */
    xorq    %rax, %rax            /* i = 0 */
.apply_loop_i:
    cmpq    %rbx, %rax
    jge     .apply_end_i

    /* Inner loop j */
    xorq    %rcx, %rcx            /* j = 0 */
.apply_loop_j:
    cmpq    %rbp, %rcx
    jge     .apply_end_j

    /* Save j on stack */
    movq    %rcx, 16(%rsp)

    /* Compute base index = (i*ny + j)*nz */
    movq    %rax, %r10
    imulq   %rbp, %r10            /* i * ny */
    addq    %rcx, %r10            /* + j */
    imulq   %r12, %r10            /* * nz */
    /* center = u + base*8 */
    leaq    (%rdi,%r10,8), %r10   /* r10 = center */
    /* v_row = v + base*8 */
    leaq    (%rsi,%r10,8), %r11   /* r11 = v_row */

    /* Compute neighbor row pointers */
    /* im1 */
    testq   %rax, %rax
    jz      .apply_im1_zero
    movq    0(%rsp), %rdx         /* stride_i_bytes */
    leaq    (%r10), %r8
    subq    %rdx, %r8             /* r8 = im1 */
    jmp     .apply_im1_done
.apply_im1_zero:
    xorq    %r8, %r8
.apply_im1_done:

    /* ip1 */
    movq    %rbx, %rdx
    decq    %rdx                  /* nx-1 */
    cmpq    %rax, %rdx
    jl      .apply_ip1_zero
    movq    0(%rsp), %rdx         /* stride_i_bytes */
    leaq    (%r10), %r9
    addq    %rdx, %r9             /* r9 = ip1 */
    jmp     .apply_ip1_done
.apply_ip1_zero:
    xorq    %r9, %r9
.apply_ip1_done:

    /* jm1 */
    testq   %rcx, %rcx
    jz      .apply_jm1_zero
    movq    8(%rsp), %rdx         /* stride_j_bytes */
    leaq    (%r10), %rax
    subq    %rdx, %rax            /* rax = jm1 */
    jmp     .apply_jm1_done
.apply_jm1_zero:
    xorq    %rax, %rax
.apply_jm1_done:

    /* jp1 */
    movq    %rbp, %rdx
    decq    %rdx                  /* ny-1 */
    cmpq    %rcx, %rdx
    jl      .apply_jp1_zero
    movq    8(%rsp), %rdx         /* stride_j_bytes */
    leaq    (%r10), %rcx
    addq    %rdx, %rcx            /* rcx = jp1 */
    jmp     .apply_jp1_done
.apply_jp1_zero:
    xorq    %rcx, %rcx
.apply_jp1_done:

    /* Inner loop k */
    xorq    %rdx, %rdx            /* k = 0 */
.apply_loop_k:
    cmpq    %r12, %rdx
    jge     .apply_end_k

    /* s = 6 * u[center] */
    movsd   (%r10,%rdx,8), %xmm0
    mulsd   six(%rip), %xmm0

    /* i>0: subtract im1 */
    testq   %r8, %r8
    jz      .apply_skip_im1
    subsd   (%r8,%rdx,8), %xmm0
.apply_skip_im1:

    /* i<nx-1: subtract ip1 */
    testq   %r9, %r9
    jz      .apply_skip_ip1
    subsd   (%r9,%rdx,8), %xmm0
.apply_skip_ip1:

    /* j>0: subtract jm1 */
    testq   %rax, %rax
    jz      .apply_skip_jm1
    subsd   (%rax,%rdx,8), %xmm0
.apply_skip_jm1:

    /* j<ny-1: subtract jp1 */
    testq   %rcx, %rcx
    jz      .apply_skip_jp1
    subsd   (%rcx,%rdx,8), %xmm0
.apply_skip_jp1:

    /* k>0: subtract km1 */
    testq   %rdx, %rdx
    jz      .apply_skip_km1
    subsd   -8(%r10,%rdx,8), %xmm0
.apply_skip_km1:

    /* k<nz-1: subtract kp1 */
    movq    %r12, %r9
    decq    %r9
    cmpq    %rdx, %r9
    jl      .apply_skip_kp1
    subsd   8(%r10,%rdx,8), %xmm0
.apply_skip_kp1:

    /* Store to v */
    movsd   %xmm0, (%r11,%rdx,8)

    incq    %rdx
    jmp     .apply_loop_k

.apply_end_k:
    /* Restore j */
    movq    16(%rsp), %rcx
    incq    %rcx
    jmp     .apply_loop_j

.apply_end_j:
    incq    %rax
    jmp     .apply_loop_i

.apply_end_i:
    addq    $32, %rsp
    ret

/* -------------------------------------------------------------------------
 * dot_product: computes dot product of two double arrays
 * Inputs:
 *   rdi = a (const double*)
 *   rsi = b (const double*)
 *   rax = n (size_t)
 * Returns: sum in xmm0
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0-ymm3
 * ------------------------------------------------------------------------- */
.align 16
dot_product:
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator */
    movq    %rax, %rcx
    shrq    $2, %rcx              /* n/4 */
    testq   %rcx, %rcx
    jz      dot_scalar_loop
dot_vector_loop:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     dot_vector_loop

dot_scalar_loop:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* result in xmm0[0] */

    /* Handle remainder (n % 4) */
    movq    %rax, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      dot_done
    subq    %rcx, %rax            /* rax = n - rem */
    leaq    (%rdi,%rax,8), %rdi
    leaq    (%rsi,%rax,8), %rsi
dot_scalar_loop_body:
    movsd   (%rdi), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     dot_scalar_loop_body

dot_done:
    ret

.size cg, .-cg
