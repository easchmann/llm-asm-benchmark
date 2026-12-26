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
    movq    -8(%rbp), %rdi            /* nx */
    movq    -16(%rbp), %rsi           /* ny */
    movq    -24(%rbp), %rdx           /* nz */
    movq    -48(%rbp), %rcx           /* u = x */
    movq    %r12, %r8                 /* v = q */
    call    apply_stencil
    
    /* -------------------------------------------------------------
     * r = b - q; p = r
     * ------------------------------------------------------------- */
    movq    %rbx, %rdi                /* n */
    movq    -40(%rbp), %rsi           /* b */
    movq    %r12, %rdx                /* q */
    movq    %r14, %rcx                /* r (output) */
    call    vec_sub
    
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
    movsd   -96(%rbp), %xmm0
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
 * Arguments (System V): RDI=nx, RSI=ny, RDX=nz, RCX=u, R8=v
 * Uses ONLY volatile registers: RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11
 * ============================================================= */
.type apply_stencil, @function
apply_stencil:
    /* Save arguments to stack (loop-invariant) */
    subq    $64, %rsp
    movq    %rcx, 0(%rsp)             /* u */
    movq    %r8, 8(%rsp)              /* v */
    movq    %rdi, 16(%rsp)            /* nx */
    movq    %rsi, 24(%rsp)            /* ny */
    movq    %rdx, 32(%rsp)            /* nz */
    
    /* stride_i = ny * nz */
    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, 40(%rsp)            /* stride_i */
    movq    %rdx, 48(%rsp)            /* stride_j = nz */
    
    /* Load u, v pointers once */
    movq    0(%rsp), %r8              /* u */
    movq    8(%rsp), %r9              /* v */
    
    /* i loop (RAX) */
    xorq    %rax, %rax                /* i = 0 */
.loop_i:
    cmpq    16(%rsp), %rax            /* nx */
    jge     .loop_i_done
    
    /* j loop (RCX) */
    xorq    %rcx, %rcx                /* j = 0 */
.loop_j:
    cmpq    24(%rsp), %rcx            /* ny */
    jge     .loop_j_done
    
    /* base = i*stride_i + j*stride_j */
    movq    %rax, %rdx                /* i */
    imulq   40(%rsp), %rdx            /* i*stride_i */
    movq    %rcx, %rsi                /* j */
    imulq   48(%rsp), %rsi            /* j*stride_j */
    addq    %rsi, %rdx                /* rdx = base */
    
    /* k loop (RSI) */
    xorq    %rsi, %rsi                /* k = 0 */
.loop_k:
    cmpq    32(%rsp), %rsi            /* nz */
    jge     .loop_k_done
    
    /* c = base + k */
    leaq    (%rdx,%rsi), %rdi         /* rdi = c */
    
    /* s = 6.0 * u[c] */
    movsd   (%r8,%rdi,8), %xmm0       /* u[c] */
    mulsd   six(%rip), %xmm0          /* 6*u[c] */
    
    /* i > 0 */
    testq   %rax, %rax
    jz      .skip_im1
    leaq    (%rdi), %r10
    subq    40(%rsp), %r10            /* c - stride_i */
    movsd   (%r8,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_im1:
    
    /* i < nx-1 */
    movq    16(%rsp), %r10            /* nx */
    decq    %r10
    cmpq    %r10, %rax
    jge     .skip_ip1
    leaq    (%rdi), %r10
    addq    40(%rsp), %r10            /* c + stride_i */
    movsd   (%r8,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_ip1:
    
    /* j > 0 */
    testq   %rcx, %rcx
    jz      .skip_jm1
    leaq    (%rdi), %r10
    subq    48(%rsp), %r10            /* c - stride_j */
    movsd   (%r8,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_jm1:
    
    /* j < ny-1 */
    movq    24(%rsp), %r10            /* ny */
    decq    %r10
    cmpq    %r10, %rcx
    jge     .skip_jp1
    leaq    (%rdi), %r10
    addq    48(%rsp), %r10            /* c + stride_j */
    movsd   (%r8,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
.skip_jp1:
    
    /* k > 0 */
    testq   %rsi, %rsi
    jz      .skip_km1
    movsd   -8(%r8,%rdi,8), %xmm1     /* u[c-1] */
    subsd   %xmm1, %xmm0
.skip_km1:
    
    /* k < nz-1 */
    movq    32(%rsp), %r10            /* nz */
    decq    %r10
    cmpq    %r10, %rsi
    jge     .skip_kp1
    movsd   8(%r8,%rdi,8), %xmm1      /* u[c+1] */
    subsd   %xmm1, %xmm0
.skip_kp1:
    
    /* Store v[c] = s */
    movsd   %xmm0, (%r9,%rdi,8)
    
    incq    %rsi                      /* k++ */
    jmp     .loop_k
.loop_k_done:
    
    incq    %rcx                      /* j++ */
    jmp     .loop_j
.loop_j_done:
    
    incq    %rax                      /* i++ */
    jmp     .loop_i
.loop_i_done:
    
    addq    $64, %rsp
    ret

/* =============================================================
 * Vectorized kernels (AVX2) - using ONLY volatile registers
 * ============================================================= */

.type vec_sub, @function
vec_sub:
    /* RDI=n, RSI=src1, RDX=src2, RCX=dest */
    movq    %rdi, %r8                 /* n */
    xorq    %rdi, %rdi                /* index = 0 */
    testq   %r8, %r8
    jz      .vec_sub_done
.vec_sub_loop:
    cmpq    %r8, %rdi
    jge     .vec_sub_done
    movq    %r8, %rax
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
    ret

.type vec_copy, @function
vec_copy:
    /* RDI=n, RSI=src, RDX=dest */
    movq    %rdi, %r8                 /* n */
    xorq    %rdi, %rdi                /* index = 0 */
    testq   %r8, %r8
    jz      .vec_copy_done
.vec_copy_loop:
    cmpq    %r8, %rdi
    jge     .vec_copy_done
    movq    %r8, %rax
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
    ret

.type dot_product, @function
dot_product:
    /* RDI=n, RSI=src1, RDX=src2 -> XMM0 */
    vxorpd  %ymm0, %ymm0, %ymm0       /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3       /* scalar accumulator */
    movq    %rdi, %r8                 /* n */
    xorq    %rdi, %rdi                /* index */
    testq   %r8, %r8
    jz      .dot_hadd
.dot_loop:
    cmpq    %r8, %rdi
    jge     .dot_scalar
    movq    %r8, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .dot_scalar
    vmovupd (%rsi,%rdi,8), %ymm1
    vmovupd (%rdx,%rdi,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rdi
    jmp     .dot_loop
.dot_scalar:
    cmpq    %r8, %rdi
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
    ret

.type vec_axpy, @function
vec_axpy:
    /* RDI=n, XMM0=alpha, RSI=src, RDX=dest (dest += alpha*src) */
    vbroadcastsd %xmm0, %ymm0         /* broadcast alpha */
    movq    %rdi, %r8                 /* n */
    xorq    %rdi, %rdi                /* index */
    testq   %r8, %r8
    jz      .vec_axpy_done
.vec_axpy_loop:
    cmpq    %r8, %rdi
    jge     .vec_axpy_done
    movq    %r8, %rax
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
    ret

.type vec_axpby, @function
vec_axpby:
    /* RDI=n, XMM1=a, XMM0=b, RSI=src1, RDX=src2/dest (dest = a*src1 + b*dest) */
    vbroadcastsd %xmm1, %ymm1         /* a */
    vbroadcastsd %xmm0, %ymm0         /* b */
    movq    %rdi, %r8                 /* n */
    xorq    %rdi, %rdi                /* index */
    testq   %r8, %r8
    jz      .vec_axpby_done
.vec_axpby_loop:
    cmpq    %r8, %rdi
    jge     .vec_axpby_done
    movq    %r8, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .vec_axpby_scalar
    vmovupd (%rsi,%rdi,8), %ymm2      /* src1 */
    vmovupd (%rdx,%rdi,8), %ymm3      /* dest */
    vmulpd  %ymm1, %ymm2, %ymm2       /* a*src1 */
    vfmadd231pd %ymm0, %ymm3, %ymm2   /* ymm2 = b*dest + a*src1 */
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
    ret

/* =============================================================
 * Constants
 * ============================================================= */
.section .rodata
.align 16
six:      .double 6.0
one:      .double 1.0
neg_mask: .long 0, 0x80000000, 0, 0  /* sign bit for double (low 64 bits) */
