.section .text
.globl cg
.type cg, @function
cg:
    /* -------------------------------------------------------------
     * Prologue: save callee-saved registers, set up stack frame
     * ------------------------------------------------------------- */
    /* On entry: RDI=nx, RSI=ny, RDX=nz, RCX=iters, R8=b, R9=x,
     *           7th arg (work) at 8(%rsp)                                   */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $136, %rsp                /* Space for locals, keep 16-byte alignment */
    
    /* Save arguments */
    movq    %rdi, -8(%rbp)            /* nx */
    movq    %rsi, -16(%rbp)           /* ny */
    movq    %rdx, -24(%rbp)           /* nz */
    movq    %rcx, -32(%rbp)           /* iters */
    movq    %r8, -40(%rbp)            /* b */
    movq    %r9, -48(%rbp)            /* x */
    movq    16(%rbp), %r15            /* work (7th arg at 8(%rsp) -> 16(%rbp)) */
    
    /* Compute n = nx * ny * nz */
    movq    -8(%rbp), %rax            /* nx */
    imulq   -16(%rbp), %rax           /* nx * ny */
    imulq   -24(%rbp), %rax           /* nx * ny * nz */
    movq    %rax, %rbx                /* rbx = n */
    movq    %rbx, -56(%rbp)           /* save n */
    movq    %r15, -64(%rbp)           /* save work base */
    
    /* Pointers into work array:
     * r = work (offset 0)
     * p = work + 8*n
     * q = work + 16*n
     */
    movq    %r15, %r14                /* r = work */
    leaq    (%r15,%rbx,8), %r13       /* p = work + 8*n */
    leaq    (%r13,%rbx,8), %r12       /* q = p + 8*n = work + 16*n */
    
    /* -------------------------------------------------------------
     * Initial apply: q = A * x
     * ------------------------------------------------------------- */
    /* apply_stencil(nx, ny, nz, x, q) */
    movq    -8(%rbp), %rdi            /* nx */
    movq    -16(%rbp), %rsi           /* ny */
    movq    -24(%rbp), %rdx           /* nz */
    movq    -48(%rbp), %rcx           /* u = x */
    movq    %r12, %r8                 /* v = q */
    call    apply_stencil
    
    /* -------------------------------------------------------------
     * r = b - q; p = r
     * ------------------------------------------------------------- */
    /* r = b - q (vectorized) */
    movq    %rbx, %rdi                /* n */
    movq    -40(%rbp), %rsi           /* b */
    movq    %r12, %rdx                /* q */
    movq    %r14, %rcx                /* r (output) */
    call    vec_sub
    
    /* p = r (copy) */
    movq    %rbx, %rdi                /* n */
    movq    %r14, %rsi                /* r */
    movq    %r13, %rdx                /* p (output) */
    call    vec_copy
    
    /* -------------------------------------------------------------
     * rr = dot(r, r)
     * ------------------------------------------------------------- */
    movq    %rbx, %rdi                /* n */
    movq    %r14, %rsi                /* r */
    movq    %r14, %rdx                /* r */
    call    dot_product               /* returns in xmm0 */
    movsd   %xmm0, -72(%rbp)          /* save rr */
    
    /* -------------------------------------------------------------
     * Main iteration loop
     * ------------------------------------------------------------- */
    movq    $0, -104(%rbp)            /* iter = 0 */
.iter_loop:
    movq    -104(%rbp), %rax
    cmpq    -32(%rbp), %rax           /* compare with iters */
    jge     .iter_done
    
    /* ---------------------------------------------------------
     * apply(p, q)  -> q = A * p
     * --------------------------------------------------------- */
    /* Save r9 (iteration counter not used here, but apply_stencil clobbers r9) */
    /* We don't use r9 in main loop, so no need to save. */
    movq    -8(%rbp), %rdi            /* nx */
    movq    -16(%rbp), %rsi           /* ny */
    movq    -24(%rbp), %rdx           /* nz */
    movq    %r13, %rcx                /* u = p */
    movq    %r12, %r8                 /* v = q */
    call    apply_stencil
    
    /* ---------------------------------------------------------
     * denom = dot(p, q)
     * --------------------------------------------------------- */
    movq    %rbx, %rdi                /* n */
    movq    %r13, %rsi                /* p */
    movq    %r12, %rdx                /* q */
    call    dot_product               /* xmm0 = denom */
    movsd   %xmm0, -80(%rbp)          /* save denom */
    
    /* ---------------------------------------------------------
     * alpha = rr / denom
     * --------------------------------------------------------- */
    movsd   -72(%rbp), %xmm0          /* rr */
    divsd   -80(%rbp), %xmm0          /* alpha = rr / denom */
    movsd   %xmm0, -88(%rbp)          /* save alpha */
    
    /* ---------------------------------------------------------
     * x += alpha * p
     * --------------------------------------------------------- */
    movq    %rbx, %rdi                /* n */
    movsd   -88(%rbp), %xmm0          /* alpha */
    movq    %r13, %rsi                /* p */
    movq    -48(%rbp), %rdx           /* x */
    call    vec_axpy                  /* rdx += xmm0 * rsi */
    
    /* ---------------------------------------------------------
     * r -= alpha * q
     * --------------------------------------------------------- */
    movq    %rbx, %rdi                /* n */
    movsd   -88(%rbp), %xmm0          /* alpha */
    xorpd   neg_mask(%rip), %xmm0     /* -alpha */
    movq    %r12, %rsi                /* q */
    movq    %r14, %rdx                /* r */
    call    vec_axpy                  /* rdx += xmm0 * rsi */
    
    /* ---------------------------------------------------------
     * rr_new = dot(r, r)
     * --------------------------------------------------------- */
    movq    %rbx, %rdi                /* n */
    movq    %r14, %rsi                /* r */
    movq    %r14, %rdx                /* r */
    call    dot_product               /* xmm0 = rr_new */
    movsd   %xmm0, -96(%rbp)          /* save rr_new */
    
    /* ---------------------------------------------------------
     * beta = rr_new / rr
     * --------------------------------------------------------- */
    movsd   -96(%rbp), %xmm0          /* rr_new */
    divsd   -72(%rbp), %xmm0          /* beta = rr_new / rr */
    movsd   %xmm0, -112(%rbp)         /* save beta */
    
    /* ---------------------------------------------------------
     * rr = rr_new
     * --------------------------------------------------------- */
    movsd   -96(%rbp), %xmm0          /* rr_new */
    movsd   %xmm0, -72(%rbp)          /* update rr */
    
    /* ---------------------------------------------------------
     * p = r + beta * p
     * --------------------------------------------------------- */
    movq    %rbx, %rdi                /* n */
    movsd   -112(%rbp), %xmm0         /* beta */
    movsd   one(%rip), %xmm1          /* 1.0 */
    movq    %r14, %rsi                /* r */
    movq    %r13, %rdx                /* p */
    call    vec_axpby                 /* rdx = xmm1*rsi + xmm0*rdx */
    
    /* ---------------------------------------------------------
     * Next iteration
     * --------------------------------------------------------- */
    incq    -104(%rbp)
    jmp     .iter_loop

.iter_done:
    /* -------------------------------------------------------------
     * Return rr in xmm0
     * ------------------------------------------------------------- */
    movsd   -72(%rbp), %xmm0
    
    /* Epilogue */
    addq    $136, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* =============================================================
 * Helper: apply_stencil
 * Computes v = A*u for 3D 7-point stencil (Laplacian).
 * Arguments (System V):
 *   RDI = nx, RSI = ny, RDX = nz, RCX = u (const double*), R8 = v (double*)
 * Uses only volatile registers.
 * ============================================================= */
.type apply_stencil, @function
apply_stencil:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r12                /* nx */
    movq    %rsi, %r13                /* ny */
    movq    %rdx, %r14                /* nz */
    movq    %rcx, %r15                /* u */
    /* r8 = v */
    
    /* Precompute strides in elements (not bytes) */
    movq    %r13, %rax                /* ny */
    imulq   %r14, %rax                /* ny*nz */
    movq    %rax, %rdi                /* rdi = stride_i = ny*nz */
    
    movq    %r14, %rax                /* nz */
    movq    %rax, %rsi                /* rsi = stride_j = nz */
    
    /* Loop over i */
    xorq    %rbx, %rbx                /* i = 0 */
.loop_i:
    cmpq    %r12, %rbx
    jge     .loop_i_done
    
    /* Loop over j */
    xorq    %r9, %r9                  /* j = 0 */
.loop_j:
    cmpq    %r13, %r9
    jge     .loop_j_done
    
    /* Compute base index for this (i,j): base = i*stride_i + j*stride_j */
    movq    %rbx, %rax
    imulq   %rdi, %rax                /* i*stride_i */
    movq    %r9, %rcx
    imulq   %rsi, %rcx                /* j*stride_j */
    addq    %rcx, %rax                /* rax = base index */
    
    /* Loop over k */
    xorq    %r10, %r10                /* k = 0 */
.loop_k:
    cmpq    %r14, %r10
    jge     .loop_k_done
    
    /* Linear index c = base + k */
    movq    %rax, %r11
    addq    %r10, %r11                /* r11 = c */
    
    /* v[c] = 6*u[c] */
    movsd   (%r15,%r11,8), %xmm0      /* u[c] */
    mulsd   six(%rip), %xmm0          /* 6*u[c] */
    
    /* i > 0 ? */
    testq   %rbx, %rbx
    jz      .skip_im1
    leaq    (%r11), %rcx
    subq    %rdi, %rcx                /* c - stride_i */
    movsd   (%r15,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_im1:
    /* i < nx-1 ? */
    movq    %r12, %rcx
    decq    %rcx
    cmpq    %rcx, %rbx
    jge     .skip_ip1
    leaq    (%r11,%rdi), %rcx         /* c + stride_i */
    movsd   (%r15,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_ip1:
    /* j > 0 ? */
    testq   %r9, %r9
    jz      .skip_jm1
    leaq    (%r11), %rcx
    subq    %rsi, %rcx                /* c - stride_j */
    movsd   (%r15,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_jm1:
    /* j < ny-1 ? */
    movq    %r13, %rcx
    decq    %rcx
    cmpq    %rcx, %r9
    jge     .skip_jp1
    leaq    (%r11,%rsi), %rcx         /* c + stride_j */
    movsd   (%r15,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_jp1:
    /* k > 0 ? */
    testq   %r10, %r10
    jz      .skip_km1
    movsd   -8(%r15,%r11,8), %xmm1    /* u[c - 1] */
    subsd   %xmm1, %xmm0
.skip_km1:
    /* k < nz-1 ? */
    movq    %r14, %rcx
    decq    %rcx
    cmpq    %rcx, %r10
    jge     .skip_kp1
    movsd   8(%r15,%r11,8), %xmm1     /* u[c + 1] */
    subsd   %xmm1, %xmm0
.skip_kp1:
    
    /* Store result */
    movsd   %xmm0, (%r8,%r11,8)
    
    incq    %r10
    jmp     .loop_k
.loop_k_done:
    
    incq    %r9
    jmp     .loop_j
.loop_j_done:
    
    incq    %rbx
    jmp     .loop_i
.loop_i_done:
    
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/* =============================================================
 * Vectorized kernels (AVX2)
 * Arguments: RDI = n, RSI = src1, RDX = src2/dest, RCX = dest (for vec_sub/vec_copy)
 * All use volatile registers only.
 * ============================================================= */

.type vec_sub, @function
vec_sub:
    /* rcx = rsi - rdx (element-wise), length rdi */
    pushq   %rbx
    movq    %rdi, %rbx                /* n */
    xorq    %rdi, %rdi                /* index = 0 */
    testq   %rbx, %rbx
    jz      .vec_sub_done
.vec_sub_loop:
    cmpq    %rbx, %rdi
    jge     .vec_sub_done
    movq    %rbx, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .vec_sub_scalar
    vmovupd (%rsi,%rdi,8), %ymm0
    vmovupd (%rdx,%rdi,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rdi,8)
    addq    $4, %rdi
    jmp     .vec_sub_loop
.vec_sub_scalar:
    movsd   (%rsi,%rdi,8), %xmm0
    subsd   (%rdx,%rdi,8), %xmm0
    movsd   %xmm0, (%rcx,%rdi,8)
    incq    %rdi
    jmp     .vec_sub_loop
.vec_sub_done:
    popq    %rbx
    ret

.type vec_copy, @function
vec_copy:
    /* rdx = rsi, length rdi */
    pushq   %rbx
    movq    %rdi, %rbx                /* n */
    xorq    %rdi, %rdi                /* index = 0 */
    testq   %rbx, %rbx
    jz      .vec_copy_done
.vec_copy_loop:
    cmpq    %rbx, %rdi
    jge     .vec_copy_done
    movq    %rbx, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .vec_copy_scalar
    vmovupd (%rsi,%rdi,8), %ymm0
    vmovupd %ymm0, (%rdx,%rdi,8)
    addq    $4, %rdi
    jmp     .vec_copy_loop
.vec_copy_scalar:
    movsd   (%rsi,%rdi,8), %xmm0
    movsd   %xmm0, (%rdx,%rdi,8)
    incq    %rdi
    jmp     .vec_copy_loop
.vec_copy_done:
    popq    %rbx
    ret

.type dot_product, @function
dot_product:
    /* Returns dot(rsi, rdx) in xmm0, length rdi */
    pushq   %rbx
    vxorpd  %ymm0, %ymm0, %ymm0       /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3       /* scalar accumulator for remainder */
    movq    %rdi, %rbx                /* n */
    xorq    %rdi, %rdi                /* index */
    testq   %rbx, %rbx
    jz      .dot_hadd
.dot_loop:
    cmpq    %rbx, %rdi
    jge     .dot_scalar
    movq    %rbx, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .dot_scalar
    vmovupd (%rsi,%rdi,8), %ymm1
    vmovupd (%rdx,%rdi,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rdi
    jmp     .dot_loop
.dot_scalar:
    cmpq    %rbx, %rdi
    jge     .dot_hadd
    movsd   (%rsi,%rdi,8), %xmm1
    mulsd   (%rdx,%rdi,8), %xmm1
    addsd   %xmm1, %xmm3
    incq    %rdi
    jmp     .dot_scalar
.dot_hadd:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd   %xmm3, %xmm0
    popq    %rbx
    ret

.type vec_axpy, @function
vec_axpy:
    /* rdx += xmm0 * rsi, length rdi. xmm0 = alpha */
    pushq   %rbx
    vbroadcastsd %xmm0, %ymm0         /* broadcast alpha */
    movq    %rdi, %rbx                /* n */
    xorq    %rdi, %rdi                /* index */
    testq   %rbx, %rbx
    jz      .vec_axpy_done
.vec_axpy_loop:
    cmpq    %rbx, %rdi
    jge     .vec_axpy_done
    movq    %rbx, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .vec_axpy_scalar
    vmovupd (%rdx,%rdi,8), %ymm1      /* load dest */
    vfmadd231pd (%rsi,%rdi,8), %ymm0, %ymm1  /* ymm1 = alpha*src + dest */
    vmovupd %ymm1, (%rdx,%rdi,8)
    addq    $4, %rdi
    jmp     .vec_axpy_loop
.vec_axpy_scalar:
    movsd   (%rsi,%rdi,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx,%rdi,8), %xmm1
    movsd   %xmm1, (%rdx,%rdi,8)
    incq    %rdi
    jmp     .vec_axpy_loop
.vec_axpy_done:
    popq    %rbx
    ret

.type vec_axpby, @function
vec_axpby:
    /* rdx = xmm1 * rsi + xmm0 * rdx, length rdi.
     * xmm1 = a (coeff for rsi), xmm0 = b (coeff for rdx) */
    pushq   %rbx
    vbroadcastsd %xmm1, %ymm1         /* a */
    vbroadcastsd %xmm0, %ymm0         /* b */
    movq    %rdi, %rbx                /* n */
    xorq    %rdi, %rdi                /* index */
    testq   %rbx, %rbx
    jz      .vec_axpby_done
.vec_axpby_loop:
    cmpq    %rbx, %rdi
    jge     .vec_axpby_done
    movq    %rbx, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .vec_axpby_scalar
    vmovupd (%rsi,%rdi,8), %ymm2      /* src */
    vmovupd (%rdx,%rdi,8), %ymm3      /* dest */
    vmulpd  %ymm1, %ymm2, %ymm2       /* a*src */
    vfmadd231pd %ymm0, %ymm3, %ymm2   /* ymm2 = b*dest + a*src */
    vmovupd %ymm2, (%rdx,%rdi,8)
    addq    $4, %rdi
    jmp     .vec_axpby_loop
.vec_axpby_scalar:
    movsd   (%rsi,%rdi,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rdx,%rdi,8), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%rdi,8)
    incq    %rdi
    jmp     .vec_axpby_loop
.vec_axpby_done:
    popq    %rbx
    ret

/* =============================================================
 * Constants
 * ============================================================= */
.section .rodata
.align 16
six:      .double 6.0
one:      .double 1.0
neg_mask: .long 0, 0x80000000, 0, 0  /* sign bit for double (low 64 bits) */

