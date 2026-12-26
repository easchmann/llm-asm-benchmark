.section .text
.globl cg
.type cg, @function
cg:
    /* -------------------------------------------------------------
     * Prologue: save callee-saved registers, set up stack frame
     * ------------------------------------------------------------- */
    /* On entry: RDI=nx, RSI=ny, RDX=nz, RCX=iters, R8=b, R9=x,
     *           7th arg (work) at 8(%rsp)                                   */
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 104                /* Space for locals, keep 16-byte alignment */
    
    /* Save arguments */
    mov     [rbp-8], rdi            /* nx */
    mov     [rbp-16], rsi           /* ny */
    mov     [rbp-24], rdx           /* nz */
    mov     [rbp-32], rcx           /* iters */
    mov     [rbp-40], r8            /* b */
    mov     [rbp-48], r9            /* x */
    mov     r15, [rbp+16]           /* work (7th arg at 8(%rsp) -> 16(%rbp)) */
    
    /* Compute n = nx * ny * nz */
    mov     rax, [rbp-8]            /* nx */
    imul    rax, [rbp-16]           /* nx * ny */
    imul    rax, [rbp-24]           /* nx * ny * nz */
    mov     rbx, rax                /* rbx = n */
    mov     [rbp-56], rbx           /* save n */
    mov     [rbp-64], r15           /* save work base */
    
    /* Pointers into work array:
     * r = work (offset 0)
     * p = work + 8*n
     * q = work + 16*n
     */
    mov     r14, r15                /* r = work */
    lea     r13, [r15 + rbx*8]      /* p = work + 8*n */
    lea     r12, [r15 + rbx*16]     /* q = work + 16*n */
    
    /* -------------------------------------------------------------
     * Initial apply: q = A * x
     * ------------------------------------------------------------- */
    /* apply_stencil(nx, ny, nz, x, q) */
    mov     rdi, [rbp-8]            /* nx */
    mov     rsi, [rbp-16]           /* ny */
    mov     rdx, [rbp-24]           /* nz */
    mov     rcx, [rbp-48]           /* u = x */
    mov     r8, r12                 /* v = q */
    call    apply_stencil
    
    /* -------------------------------------------------------------
     * r = b - q; p = r
     * ------------------------------------------------------------- */
    /* r = b - q (vectorized) */
    mov     rdi, rbx                /* n */
    mov     rsi, [rbp-40]           /* b */
    mov     rdx, r12                /* q */
    mov     rcx, r14                /* r (output) */
    call    vec_sub
    
    /* p = r (copy) */
    mov     rdi, rbx                /* n */
    mov     rsi, r14                /* r */
    mov     rdx, r13                /* p (output) */
    call    vec_copy
    
    /* -------------------------------------------------------------
     * rr = dot(r, r)
     * ------------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    mov     rsi, r14                /* r */
    mov     rdx, r14                /* r */
    call    dot_product             /* returns in xmm0 */
    movsd   [rbp-72], xmm0          /* save rr */
    
    /* -------------------------------------------------------------
     * Main iteration loop
     * ------------------------------------------------------------- */
    xor     r9, r9                  /* iteration counter = 0 */
.iter_loop:
    cmp     r9, [rbp-32]            /* compare with iters */
    jge     .iter_done
    
    /* ---------------------------------------------------------
     * apply(p, q)  -> q = A * p
     * --------------------------------------------------------- */
    mov     rdi, [rbp-8]            /* nx */
    mov     rsi, [rbp-16]           /* ny */
    mov     rdx, [rbp-24]           /* nz */
    mov     rcx, r13                /* u = p */
    mov     r8, r12                 /* v = q */
    call    apply_stencil
    
    /* ---------------------------------------------------------
     * denom = dot(p, q)
     * --------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    mov     rsi, r13                /* p */
    mov     rdx, r12                /* q */
    call    dot_product             /* xmm0 = denom */
    movsd   [rbp-80], xmm0          /* save denom */
    
    /* ---------------------------------------------------------
     * alpha = rr / denom
     * --------------------------------------------------------- */
    movsd   xmm0, [rbp-72]          /* rr */
    divsd   xmm0, [rbp-80]          /* alpha = rr / denom */
    movsd   [rbp-88], xmm0          /* save alpha */
    
    /* ---------------------------------------------------------
     * x += alpha * p
     * --------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    movsd   xmm0, [rbp-88]          /* alpha */
    mov     rsi, r13                /* p */
    mov     rdx, [rbp-48]           /* x */
    call    vec_axpy                /* rdx += xmm0 * rsi */
    
    /* ---------------------------------------------------------
     * r -= alpha * q
     * --------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    movsd   xmm0, [rbp-88]          /* alpha */
    xorpd   xmm0, [rel neg_mask]    /* -alpha */
    mov     rsi, r12                /* q */
    mov     rdx, r14                /* r */
    call    vec_axpy                /* rdx += xmm0 * rsi */
    
    /* ---------------------------------------------------------
     * rr_new = dot(r, r)
     * --------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    mov     rsi, r14                /* r */
    mov     rdx, r14                /* r */
    call    dot_product             /* xmm0 = rr_new */
    movsd   [rbp-96], xmm0          /* save rr_new */
    
    /* ---------------------------------------------------------
     * beta = rr_new / rr
     * --------------------------------------------------------- */
    movsd   xmm0, [rbp-96]          /* rr_new */
    divsd   xmm0, [rbp-72]          /* beta = rr_new / rr */
    movsd   [rbp-96], xmm0          /* save beta (overwrite rr_new) */
    
    /* ---------------------------------------------------------
     * rr = rr_new
     * --------------------------------------------------------- */
    movsd   xmm0, [rbp-96]          /* rr_new */
    movsd   [rbp-72], xmm0          /* update rr */
    
    /* ---------------------------------------------------------
     * p = r + beta * p
     * --------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    movsd   xmm0, [rbp-96]          /* beta */
    movsd   xmm1, [rel one]         /* 1.0 */
    mov     rsi, r14                /* r */
    mov     rdx, r13                /* p */
    call    vec_axpby               /* rdx = xmm1*rsi + xmm0*rdx */
    
    /* ---------------------------------------------------------
     * Next iteration
     * --------------------------------------------------------- */
    inc     r9
    jmp     .iter_loop

.iter_done:
    /* -------------------------------------------------------------
     * Return rr in xmm0
     * ------------------------------------------------------------- */
    movsd   xmm0, [rbp-72]
    
    /* Epilogue */
    add     rsp, 104
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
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
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    
    mov     r12, rdi                /* nx */
    mov     r13, rsi                /* ny */
    mov     r14, rdx                /* nz */
    mov     r15, rcx                /* u */
    /* r8 = v */
    
    /* Precompute strides in elements (not bytes) */
    mov     rax, r13                /* ny */
    imul    rax, r14                /* ny*nz */
    mov     rdi, rax                /* rdi = stride_i = ny*nz */
    
    mov     rax, r14                /* nz */
    mov     rsi, rax                /* rsi = stride_j = nz */
    
    /* Loop over i */
    xor     rbx, rbx                /* i = 0 */
.loop_i:
    cmp     rbx, r12
    jge     .loop_i_done
    
    /* Loop over j */
    xor     r9, r9                  /* j = 0 */
.loop_j:
    cmp     r9, r13
    jge     .loop_j_done
    
    /* Compute base index for this (i,j): base = i*stride_i + j*stride_j */
    mov     rax, rbx
    imul    rax, rdi                /* i*stride_i */
    mov     rcx, r9
    imul    rcx, rsi                /* j*stride_j */
    add     rax, rcx                /* rax = base index */
    
    /* Loop over k */
    xor     r10, r10                /* k = 0 */
.loop_k:
    cmp     r10, r14
    jge     .loop_k_done
    
    /* Linear index c = base + k */
    mov     r11, rax
    add     r11, r10                /* r11 = c */
    
    /* v[c] = 6*u[c] */
    movsd   xmm0, [r15 + r11*8]     /* u[c] */
    mulsd   xmm0, [rel six]         /* 6*u[c] */
    
    /* i > 0 ? */
    test    rbx, rbx
    jz      .skip_im1
    subsd   xmm0, [r15 + (r11 - rdi)*8]   /* u[c - ny*nz] */
.skip_im1:
    /* i < nx-1 ? */
    mov     rcx, r12
    dec     rcx
    cmp     rbx, rcx
    jge     .skip_ip1
    subsd   xmm0, [r15 + (r11 + rdi)*8]   /* u[c + ny*nz] */
.skip_ip1:
    /* j > 0 ? */
    test    r9, r9
    jz      .skip_jm1
    subsd   xmm0, [r15 + (r11 - rsi)*8]   /* u[c - nz] */
.skip_jm1:
    /* j < ny-1 ? */
    mov     rcx, r13
    dec     rcx
    cmp     r9, rcx
    jge     .skip_jp1
    subsd   xmm0, [r15 + (r11 + rsi)*8]   /* u[c + nz] */
.skip_jp1:
    /* k > 0 ? */
    test    r10, r10
    jz      .skip_km1
    subsd   xmm0, [r15 + (r11 - 1)*8]     /* u[c - 1] */
.skip_km1:
    /* k < nz-1 ? */
    mov     rcx, r14
    dec     rcx
    cmp     r10, rcx
    jge     .skip_kp1
    subsd   xmm0, [r15 + (r11 + 1)*8]     /* u[c + 1] */
.skip_kp1:
    
    /* Store result */
    movsd   [r8 + r11*8], xmm0
    
    inc     r10
    jmp     .loop_k
.loop_k_done:
    
    inc     r9
    jmp     .loop_j
.loop_j_done:
    
    inc     rbx
    jmp     .loop_i
.loop_i_done:
    
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

/* =============================================================
 * Vectorized kernels (AVX2)
 * Arguments: RDI = n, RSI = src1, RDX = src2/dest, RCX = dest (for vec_sub/vec_copy)
 * All use volatile registers only.
 * ============================================================= */

.type vec_sub, @function
vec_sub:
    /* rcx = rsi - rdx (element-wise), length rdi */
    push    rbx
    mov     rbx, rdi                /* n */
    xor     rdi, rdi                /* index = 0 */
    test    rbx, rbx
    jz      .vec_sub_done
.vec_sub_loop:
    cmp     rdi, rbx
    jge     .vec_sub_done
    mov     rax, rbx
    sub     rax, rdi
    cmp     rax, 4
    jl      .vec_sub_scalar
    vmovupd ymm0, [rsi + rdi*8]
    vmovupd ymm1, [rdx + rdi*8]
    vsubpd  ymm0, ymm0, ymm1
    vmovupd [rcx + rdi*8], ymm0
    add     rdi, 4
    jmp     .vec_sub_loop
.vec_sub_scalar:
    movsd   xmm0, [rsi + rdi*8]
    subsd   xmm0, [rdx + rdi*8]
    movsd   [rcx + rdi*8], xmm0
    inc     rdi
    jmp     .vec_sub_loop
.vec_sub_done:
    pop     rbx
    ret

.type vec_copy, @function
vec_copy:
    /* rdx = rsi, length rdi */
    push    rbx
    mov     rbx, rdi                /* n */
    xor     rdi, rdi                /* index = 0 */
    test    rbx, rbx
    jz      .vec_copy_done
.vec_copy_loop:
    cmp     rdi, rbx
    jge     .vec_copy_done
    mov     rax, rbx
    sub     rax, rdi
    cmp     rax, 4
    jl      .vec_copy_scalar
    vmovupd ymm0, [rsi + rdi*8]
    vmovupd [rdx + rdi*8], ymm0
    add     rdi, 4
    jmp     .vec_copy_loop
.vec_copy_scalar:
    movsd   xmm0, [rsi + rdi*8]
    movsd   [rdx + rdi*8], xmm0
    inc     rdi
    jmp     .vec_copy_loop
.vec_copy_done:
    pop     rbx
    ret

.type dot_product, @function
dot_product:
    /* Returns dot(rsi, rdx) in xmm0, length rdi */
    push    rbx
    vxorpd  ymm0, ymm0, ymm0        /* accumulator */
    mov     rbx, rdi                /* n */
    xor     rdi, rdi                /* index */
    test    rbx, rbx
    jz      .dot_hadd
.dot_loop:
    cmp     rdi, rbx
    jge     .dot_hadd
    mov     rax, rbx
    sub     rax, rdi
    cmp     rax, 4
    jl      .dot_scalar
    vmovupd ymm1, [rsi + rdi*8]
    vmovupd ymm2, [rdx + rdi*8]
    vfmadd231pd ymm0, ymm1, ymm2    /* ymm0 += ymm1 * ymm2 */
    add     rdi, 4
    jmp     .dot_loop
.dot_scalar:
    movsd   xmm1, [rsi + rdi*8]
    mulsd   xmm1, [rdx + rdi*8]
    vaddsd  xmm0, xmm0, xmm1        /* add to low element of ymm0 */
    inc     rdi
    jmp     .dot_loop
.dot_hadd:
    /* Horizontal sum of ymm0 */
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0
    pop     rbx
    ret

.type vec_axpy, @function
vec_axpy:
    /* rdx += xmm0 * rsi, length rdi. xmm0 = alpha */
    push    rbx
    vbroadcastsd ymm0, xmm0         /* broadcast alpha */
    mov     rbx, rdi                /* n */
    xor     rdi, rdi                /* index */
    test    rbx, rbx
    jz      .vec_axpy_done
.vec_axpy_loop:
    cmp     rdi, rbx
    jge     .vec_axpy_done
    mov     rax, rbx
    sub     rax, rdi
    cmp     rax, 4
    jl      .vec_axpy_scalar
    vmovupd ymm1, [rdx + rdi*8]     /* load dest */
    vfmadd231pd ymm1, ymm0, [rsi + rdi*8]  /* ymm1 = alpha*src + dest */
    vmovupd [rdx + rdi*8], ymm1
    add     rdi, 4
    jmp     .vec_axpy_loop
.vec_axpy_scalar:
    movsd   xmm1, [rsi + rdi*8]
    mulsd   xmm1, xmm0
    addsd   xmm1, [rdx + rdi*8]
    movsd   [rdx + rdi*8], xmm1
    inc     rdi
    jmp     .vec_axpy_loop
.vec_axpy_done:
    pop     rbx
    ret

.type vec_axpby, @function
vec_axpby:
    /* rdx = xmm1 * rsi + xmm0 * rdx, length rdi.
     * xmm1 = a (coeff for rsi), xmm0 = b (coeff for rdx) */
    push    rbx
    vbroadcastsd ymm1, xmm1         /* a */
    vbroadcastsd ymm0, xmm0         /* b */
    mov     rbx, rdi                /* n */
    xor     rdi, rdi                /* index */
    test    rbx, rbx
    jz      .vec_axpby_done
.vec_axpby_loop:
    cmp     rdi, rbx
    jge     .vec_axpby_done
    mov     rax, rbx
    sub     rax, rdi
    cmp     rax, 4
    jl      .vec_axpby_scalar
    vmovupd ymm2, [rsi + rdi*8]     /* src */
    vmovupd ymm3, [rdx + rdi*8]     /* dest */
    vmulpd  ymm2, ymm2, ymm1        /* a*src */
    vfmadd231pd ymm2, ymm0, ymm3    /* ymm2 = b*dest + a*src */
    vmovupd [rdx + rdi*8], ymm2
    add     rdi, 4
    jmp     .vec_axpby_loop
.vec_axpby_scalar:
    movsd   xmm2, [rsi + rdi*8]
    mulsd   xmm2, xmm1
    movsd   xmm3, [rdx + rdi*8]
    mulsd   xmm3, xmm0
    addsd   xmm2, xmm3
    movsd   [rdx + rdi*8], xmm2
    inc     rdi
    jmp     .vec_axpby_loop
.vec_axpby_done:
    pop     rbx
    ret

/* =============================================================
 * Constants
 * ============================================================= */
.section .rodata
.align 16
six:      .double 6.0
one:      .double 1.0
neg_mask: .long 0, 0x80000000, 0, 0  /* sign bit for double (low 64 bits) */

