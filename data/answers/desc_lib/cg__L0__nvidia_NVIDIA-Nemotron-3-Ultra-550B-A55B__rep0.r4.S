/* Conjugate Gradient for 3D 7-point stencil
 * x86-64 assembly, AT&T syntax, GNU assembler
 * Uses AVX2 for vectorized dot products and AXPY operations.
 * Stencil application is scalar with linearized loop.
 */

.section .text
.global cg
.type cg, @function

cg:
    /* Prologue: save callee-saved registers and set up frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* Allocate local stack space (112 bytes = multiple of 16) */
    subq    $112, %rsp

    /* ------------------------------------------------------------
     * Argument mapping (System V AMD64 ABI):
     *   rdi = nx, rsi = ny, rdx = nz, rcx = iters
     *   r8  = b,  r9  = x,  [rbp+56] = work (7th arg on stack)
     * ------------------------------------------------------------ */
    movq    %rdi, %r12          /* r12 = nx */
    movq    %rsi, %r13          /* r13 = ny */
    movq    %rdx, %r14          /* r14 = nz */
    movq    %rcx, %r15          /* r15 = iters */
    movq    %r8,  -48(%rbp)     /* b */
    movq    %r9,  -56(%rbp)     /* x */
    movq    56(%rbp), %rax      /* work (7th argument) */
    movq    %rax, -64(%rbp)     /* work */

    /* Compute n = nx * ny * nz */
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %rbx          /* rbx = n */
    movq    %rax, -128(%rbp)    /* save n */

    /* Set up work pointers:
     *   r = work
     *   p = work + n
     *   q = work + 2*n
     */
    movq    -64(%rbp), %rax     /* work */
    movq    %rax, -72(%rbp)     /* r */
    leaq    (%rax,%rbx,8), %rdx
    movq    %rdx, -80(%rbp)     /* p */
    leaq    (%rax,%rbx,8), %rcx
    leaq    (%rcx,%rbx,8), %rcx
    movq    %rcx, -88(%rbp)     /* q */

    /* ============================================================
     * First apply: apply(x, q)
     * ============================================================ */
    movq    -56(%rbp), %rdi     /* u = x */
    movq    -88(%rbp), %rsi     /* v = q */
    call    apply_stencil

    /* ============================================================
     * r = b - q;  p = r
     * ============================================================ */
    movq    -48(%rbp), %rdi      /* b */
    movq    -88(%rbp), %rsi     /* q */
    movq    -72(%rbp), %rdx     /* r */
    movq    -80(%rbp), %rcx     /* p */
    movq    %rbx, %r10          /* n */
    call    vec_sub_copy

    /* ============================================================
     * rr = dot(r, r)
     * ============================================================ */
    movq    -72(%rbp), %rdi     /* r */
    movq    -72(%rbp), %rsi     /* r */
    movq    %rbx, %r10
    call    dot_product
    movsd   %xmm0, -96(%rbp)    /* rr */

    /* ============================================================
     * Main CG loop
     * ============================================================ */
    testq   %r15, %r15
    jz      .Lcg_done

.Lcg_loop:
    /* ------------------------------------------------------------
     * apply(p, q)
     * ------------------------------------------------------------ */
    movq    -80(%rbp), %rdi     /* p */
    movq    -88(%rbp), %rsi     /* q */
    call    apply_stencil

    /* ------------------------------------------------------------
     * alpha = rr / dot(p, q)
     * ------------------------------------------------------------ */
    movq    -80(%rbp), %rdi     /* p */
    movq    -88(%rbp), %rsi     /* q */
    movq    %rbx, %r10
    call    dot_product         /* dot(p,q) in xmm0 */
    movsd   -96(%rbp), %xmm1    /* rr */
    divsd   %xmm0, %xmm1        /* alpha = rr / dot(p,q) */
    movsd   %xmm1, -104(%rbp)   /* alpha */

    /* ------------------------------------------------------------
     * x += alpha * p
     * ------------------------------------------------------------ */
    movsd   -104(%rbp), %xmm1   /* alpha */
    movq    -56(%rbp), %rdi     /* x */
    movq    -80(%rbp), %rsi     /* p */
    movq    %rbx, %r10
    call    axpy

    /* ------------------------------------------------------------
     * r -= alpha * q
     * ------------------------------------------------------------ */
    movsd   -104(%rbp), %xmm1   /* alpha */
    movq    -72(%rbp), %rdi     /* r */
    movq    -88(%rbp), %rsi     /* q */
    movq    %rbx, %r10
    call    axpy_sub

    /* ------------------------------------------------------------
     * rr_new = dot(r, r)
     * ------------------------------------------------------------ */
    movq    -72(%rbp), %rdi
    movq    -72(%rbp), %rsi
    movq    %rbx, %r10
    call    dot_product
    movsd   %xmm0, -112(%rbp)   /* rr_new */

    /* ------------------------------------------------------------
     * beta = rr_new / rr
     * rr = rr_new
     * ------------------------------------------------------------ */
    movsd   -96(%rbp), %xmm1    /* rr */
    divsd   %xmm1, %xmm0        /* beta = rr_new / rr */
    movsd   %xmm0, -120(%rbp)   /* beta */
    movsd   -112(%rbp), %xmm0   /* rr_new */
    movsd   %xmm0, -96(%rbp)    /* rr = rr_new */

    /* ------------------------------------------------------------
     * p = r + beta * p
     * ------------------------------------------------------------ */
    movsd   -120(%rbp), %xmm1   /* beta */
    movq    -80(%rbp), %rdi     /* p */
    movq    -72(%rbp), %rsi     /* r */
    movq    %rbx, %r10
    call    axpby

    /* Loop decrement */
    decq    %r15
    jnz     .Lcg_loop

.Lcg_done:
    /* Return rr in xmm0 */
    movsd   -96(%rbp), %xmm0

    /* Epilogue */
    addq    $112, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size cg, .-cg

/* ============================================================
 * Scalar 7-point stencil application with linearized loop
 * Inputs:
 *   rdi = u (const double*)
 *   rsi = v (double*)
 *   r12 = nx, r13 = ny, r14 = nz
 * Clobbers: rax, rbx, rcx, rdx, r8, r9, r10, r11
 * Uses stack frame for n, u_base, v_base
 * ============================================================ */
.type apply_stencil, @function
apply_stencil:
    pushq   %rbp
    pushq   %rbx
    movq    %rsp, %rbp
    subq    $32, %rsp

    movq    %rdi, -8(%rbp)      /* u_base */
    movq    %rsi, -16(%rbp)     /* v_base */

    /* Compute byte strides */
    movq    %r14, %r8
    shlq    $3, %r8             /* r8 = stride_j_bytes = nz*8 */
    movq    %r13, %r9
    imulq   %r8, %r9            /* r9 = stride_i_bytes = ny*nz*8 */

    /* Compute n = nx*ny*nz */
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -24(%rbp)     /* n */

    /* Initialize current pointers and indices */
    movq    -8(%rbp), %rdi      /* u_curr = u_base */
    movq    -16(%rbp), %rsi     /* v_curr = v_base */
    xorq    %rcx, %rcx          /* i = 0 */
    xorq    %rdx, %rdx          /* j = 0 */
    xorq    %rbx, %rbx          /* k = 0 */
    xorq    %rax, %rax          /* idx = 0 */

    movq    -24(%rbp), %r10     /* n */
    testq   %r10, %r10
    jz      .Lapply_done

.Lapply_loop:
    cmpq    %r10, %rax
    jge     .Lapply_done

    /* Stencil computation */
    movsd   (%rdi), %xmm0
    mulsd   .L_const_6(%rip), %xmm0

    /* i-1 neighbor */
    testq   %rcx, %rcx
    jz      .Lno_im1
    movq    %rdi, %r10
    subq    %r9, %r10
    movsd   (%r10), %xmm1
    subsd   %xmm1, %xmm0
.Lno_im1:

    /* i+1 neighbor */
    movq    %r12, %r10
    decq    %r10
    cmpq    %rcx, %r10
    jle     .Lno_ip1
    movsd   (%rdi,%r9), %xmm1
    subsd   %xmm1, %xmm0
.Lno_ip1:

    /* j-1 neighbor */
    testq   %rdx, %rdx
    jz      .Lno_jm1
    movq    %rdi, %r10
    subq    %r8, %r10
    movsd   (%r10), %xmm1
    subsd   %xmm1, %xmm0
.Lno_jm1:

    /* j+1 neighbor */
    movq    %r13, %r10
    decq    %r10
    cmpq    %rdx, %r10
    jle     .Lno_jp1
    movsd   (%rdi,%r8), %xmm1
    subsd   %xmm1, %xmm0
.Lno_jp1:

    /* k-1 neighbor */
    testq   %rbx, %rbx
    jz      .Lno_km1
    movsd   -8(%rdi), %xmm1
    subsd   %xmm1, %xmm0
.Lno_km1:

    /* k+1 neighbor */
    movq    %r14, %r10
    decq    %r10
    cmpq    %rbx, %r10
    jle     .Lno_kp1
    movsd   8(%rdi), %xmm1
    subsd   %xmm1, %xmm0
.Lno_kp1:

    movsd   %xmm0, (%rsi)

    /* Increment pointers and indices */
    addq    $8, %rdi
    addq    $8, %rsi
    incq    %rax                /* idx++ */
    incq    %rbx                /* k++ */
    cmpq    %r14, %rbx
    jne     .Lapply_loop

    /* k wrapped */
    xorq    %rbx, %rbx
    incq    %rdx                /* j++ */
    cmpq    %r13, %rdx
    jne     .Lapply_loop

    /* j wrapped */
    xorq    %rdx, %rdx
    incq    %rcx                /* i++ */
    jmp     .Lapply_loop

.Lapply_done:
    addq    $32, %rsp
    popq    %rbx
    popq    %rbp
    ret

/* ============================================================
 * Vectorized dot product
 * Inputs: rdi = a, rsi = b, r10 = n
 * Output: xmm0 = sum
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0-ymm3
 * ============================================================ */
.type dot_product, @function
dot_product:
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator */
    movq    %r10, %rax
    shrq    $2, %rax                /* number of vectors (4 doubles) */
    testq   %rax, %rax
    jz      .Ldot_remainder
    xorq    %rcx, %rcx
.Ldot_vector:
    vmovupd (%rdi,%rcx), %ymm1
    vmovupd (%rsi,%rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rcx
    decq    %rax
    jnz     .Ldot_vector
.Ldot_remainder:
    movq    %r10, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Ldot_hsum
    leaq    (%rdi,%rcx), %rdi
    leaq    (%rsi,%rcx), %rsi
    xorq    %rcx, %rcx
.Ldot_scalar:
    movsd   (%rdi,%rcx), %xmm1
    mulsd   (%rsi,%rcx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rcx
    decq    %rax
    jnz     .Ldot_scalar
.Ldot_hsum:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0     /* add low and high */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add */
    ret

/* ============================================================
 * AXPY: y += alpha * x
 * Inputs: xmm1 = alpha, rsi = x, rdi = y, r10 = n
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0-ymm3
 * ============================================================ */
.type axpy, @function
axpy:
    vbroadcastsd %xmm1, %ymm1       /* broadcast alpha */
    movq    %r10, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Laxpy_remainder
    xorq    %rcx, %rcx
.Laxpy_vector:
    vmovupd (%rsi,%rcx), %ymm0      /* load x */
    vmulpd  %ymm1, %ymm0, %ymm0     /* alpha * x */
    vmovupd (%rdi,%rcx), %ymm2      /* load y */
    vaddpd  %ymm0, %ymm2, %ymm0     /* y + alpha*x */
    vmovupd %ymm0, (%rdi,%rcx)      /* store y */
    addq    $32, %rcx
    decq    %rax
    jnz     .Laxpy_vector
.Laxpy_remainder:
    movq    %r10, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Laxpy_done
    leaq    (%rsi,%rcx), %rsi
    leaq    (%rdi,%rcx), %rdi
    xorq    %rcx, %rcx
.Laxpy_scalar:
    movsd   (%rsi,%rcx), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   (%rdi,%rcx), %xmm0
    movsd   %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Laxpy_scalar
.Laxpy_done:
    ret

/* ============================================================
 * AXPY_SUB: y -= alpha * x
 * Inputs: xmm1 = alpha, rsi = x, rdi = y, r10 = n
 * ============================================================ */
.type axpy_sub, @function
axpy_sub:
    vbroadcastsd %xmm1, %ymm1
    movq    %r10, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Laxpy_sub_remainder
    xorq    %rcx, %rcx
.Laxpy_sub_vector:
    vmovupd (%rsi,%rcx), %ymm0      /* load x */
    vmulpd  %ymm1, %ymm0, %ymm0     /* alpha * x */
    vmovupd (%rdi,%rcx), %ymm2      /* load y */
    vsubpd  %ymm0, %ymm2, %ymm0     /* y - alpha*x */
    vmovupd %ymm0, (%rdi,%rcx)      /* store y */
    addq    $32, %rcx
    decq    %rax
    jnz     .Laxpy_sub_vector
.Laxpy_sub_remainder:
    movq    %r10, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Laxpy_sub_done
    leaq    (%rsi,%rcx), %rsi
    leaq    (%rdi,%rcx), %rdi
    xorq    %rcx, %rcx
.Laxpy_sub_scalar:
    movsd   (%rsi,%rcx), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   (%rdi,%rcx), %xmm2
    subsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdi,%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Laxpy_sub_scalar
.Laxpy_sub_done:
    ret

/* ============================================================
 * AXPBY: y = x + beta * y
 * Inputs: xmm1 = beta, rsi = x, rdi = y, r10 = n
 * ============================================================ */
.type axpby, @function
axpby:
    vbroadcastsd %xmm1, %ymm1
    movq    %r10, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Laxpby_remainder
    xorq    %rcx, %rcx
.Laxpby_vector:
    vmovupd (%rdi,%rcx), %ymm0      /* load y */
    vmulpd  %ymm1, %ymm0, %ymm0     /* beta * y */
    vmovupd (%rsi,%rcx), %ymm2      /* load x */
    vaddpd  %ymm2, %ymm0, %ymm0     /* x + beta*y */
    vmovupd %ymm0, (%rdi,%rcx)      /* store y */
    addq    $32, %rcx
    decq    %rax
    jnz     .Laxpby_vector
.Laxpby_remainder:
    movq    %r10, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Laxpby_done
    leaq    (%rsi,%rcx), %rsi
    leaq    (%rdi,%rcx), %rdi
    xorq    %rcx, %rcx
.Laxpby_scalar:
    movsd   (%rdi,%rcx), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   (%rsi,%rcx), %xmm0
    movsd   %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Laxpby_scalar
.Laxpby_done:
    ret

/* ============================================================
 * vec_sub_copy: r = b - q; p = r
 * Inputs: rdi = b, rsi = q, rdx = r, rcx = p, r10 = n
 * ============================================================ */
.type vec_sub_copy, @function
vec_sub_copy:
    movq    %r10, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lvsc_remainder
    xorq    %r8, %r8
.Lvsc_vector:
    vmovupd (%rdi,%r8), %ymm0       /* b */
    vmovupd (%rsi,%r8), %ymm1       /* q */
    vsubpd  %ymm1, %ymm0, %ymm0     /* b - q */
    vmovupd %ymm0, (%rdx,%r8)       /* r */
    vmovupd %ymm0, (%rcx,%r8)       /* p */
    addq    $32, %r8
    decq    %rax
    jnz     .Lvsc_vector
.Lvsc_remainder:
    movq    %r10, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lvsc_done
    leaq    (%rdi,%r8), %rdi
    leaq    (%rsi,%r8), %rsi
    leaq    (%rdx,%r8), %rdx
    leaq    (%rcx,%r8), %rcx
    xorq    %r8, %r8
.Lvsc_scalar:
    movsd   (%rdi,%r8), %xmm0
    subsd   (%rsi,%r8), %xmm0
    movsd   %xmm0, (%rdx,%r8)
    movsd   %xmm0, (%rcx,%r8)
    addq    $8, %r8
    decq    %rax
    jnz     .Lvsc_scalar
.Lvsc_done:
    ret

/* Constant 6.0 */
.section .rodata
.align 8
.L_const_6:
    .double 6.0
