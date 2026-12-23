.section .text
.globl cg
.type cg, @function
cg:
    /* -------------------------------------------------------------
     * Prologue: save callee-saved registers, set up stack frame
     * ------------------------------------------------------------- */
    /* On entry: RDI=nx, RSI=ny, RDX=nz, RCX=iters, R8=b, R9=x,
     *           7th arg (work) at 8(%rsp)                                   */
    mov     rbp, [rsp+8]            /* rbp = work (scratch base)            */
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 72                 /* 72 bytes for locals, keeps 16-byte alignment */
    /* Stack layout (relative to rsp after sub):
     *   0..7    : saved b (R8)
     *   8..15   : saved x (R9)
     *   16..23  : rr (double)
     *   24..31  : alpha (double)
     *   32..39  : beta (double)
     *   40..47  : temporary (e.g., denom)
     *   48..55  : n (redundant, but handy)
     *   56..63  : iters counter (redundant)
     *   64..71  : unused/padding
     */

    /* Save arguments that are in volatile registers */
    mov     [rsp+0], r8             /* save b */
    mov     [rsp+8], r9             /* save x */

    /* -------------------------------------------------------------
     * Compute n = nx * ny * nz
     * ------------------------------------------------------------- */
    mov     r12, rdi                /* r12 = nx */
    mov     r13, rsi                /* r13 = ny */
    mov     r14, rdx                /* r14 = nz */
    mov     r15, rcx                /* r15 = iters */

    mov     rax, r12
    imul    rax, r13                /* rax = nx*ny */
    imul    rax, r14                /* rax = nx*ny*nz */
    mov     rbx, rax                /* rbx = n (total elements) */
    mov     [rsp+48], rbx           /* save n */
    mov     [rsp+56], r15           /* save iters */

    /* -------------------------------------------------------------
     * Pointers into work array:
     *   r = work
     *   p = work + 8*n
     *   q = work + 16*n
     * ------------------------------------------------------------- */
    /* We'll compute these on the fly using rbx and rbp. */

    /* -------------------------------------------------------------
     * Initial apply: q = A * x
     * ------------------------------------------------------------- */
    /* apply_stencil(nx, ny, nz, x, q) */
    mov     rdi, r12                /* nx */
    mov     rsi, r13                /* ny */
    mov     rdx, r14                /* nz */
    mov     rcx, [rsp+8]            /* u = x */
    lea     r8, [rbp + rbx*8]       /* v = q = work + 8*n? Wait: q = work + 2*n elements = 16*n bytes.
                                     * But we have r = work (0), p = work + 8*n, q = work + 16*n.
                                     * So q = rbp + 16*rbx. Let's fix. */
    lea     r8, [rbp + rbx*16]      /* q = work + 16*n bytes */
    call    apply_stencil

    /* -------------------------------------------------------------
     * r = b - q; p = r
     * ------------------------------------------------------------- */
    /* Vectorized: r[i] = b[i] - q[i]; p[i] = r[i] */
    mov     rdi, rbx                /* n */
    mov     rsi, [rsp+0]            /* b */
    mov     rdx, rbp                /* r = work */
    mov     rcx, [rbp + rbx*16]     /* q = work + 16*n */
    call    vec_sub_assign          /* r = b - q; also copies r to p? We'll do separate. */
    /* Actually we need: r = b - q; p = r. We'll do a combined kernel or two calls.
     * Let's write a kernel that does r = b - q and p = r in one pass. */

    /* We'll implement a custom kernel for this specific operation to avoid extra passes.
     * But for simplicity, we'll do two vectorized loops: one for r = b - q, one for p = r (copy). */

    /* r = b - q */
    mov     rdi, rbx                /* n */
    mov     rsi, [rsp+0]            /* b */
    mov     rdx, [rbp + rbx*16]     /* q */
    mov     rcx, rbp                /* r (output) */
    call    vec_sub                 /* rcx = rsi - rdx */

    /* p = r */
    mov     rdi, rbx                /* n */
    mov     rsi, rbp                /* r */
    mov     rdx, [rbp + rbx*8]      /* p = work + 8*n */
    call    vec_copy                /* rdx = rsi */

    /* -------------------------------------------------------------
     * rr = dot(r, r)
     * ------------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    mov     rsi, rbp                /* r */
    mov     rdx, rbp                /* r */
    call    dot_product             /* returns in xmm0 */
    movsd   [rsp+16], xmm0          /* save rr */

    /* -------------------------------------------------------------
     * Main iteration loop
     * ------------------------------------------------------------- */
    xor     r9, r9                  /* iteration counter = 0 */
.iter_loop:
    cmp     r9, r15
    jge     .iter_done

    /* ---------------------------------------------------------
     * apply(p, q)  -> q = A * p
     * --------------------------------------------------------- */
    mov     rdi, r12                /* nx */
    mov     rsi, r13                /* ny */
    mov     rdx, r14                /* nz */
    mov     rcx, [rbp + rbx*8]      /* u = p */
    lea     r8, [rbp + rbx*16]      /* v = q */
    call    apply_stencil

    /* ---------------------------------------------------------
     * denom = dot(p, q)
     * --------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    mov     rsi, [rbp + rbx*8]      /* p */
    mov     rdx, [rbp + rbx*16]     /* q */
    call    dot_product             /* xmm0 = denom */
    movsd   [rsp+40], xmm0          /* save denom */

    /* ---------------------------------------------------------
     * alpha = rr / denom
     * --------------------------------------------------------- */
    movsd   xmm0, [rsp+16]          /* rr */
    divsd   xmm0, [rsp+40]          /* alpha = rr / denom */
    movsd   [rsp+24], xmm0          /* save alpha */

    /* ---------------------------------------------------------
     * x += alpha * p
     * r -= alpha * q
     * --------------------------------------------------------- */
    /* x += alpha * p */
    mov     rdi, rbx                /* n */
    movsd   xmm0, [rsp+24]          /* alpha */
    mov     rsi, [rbp + rbx*8]      /* p */
    mov     rdx, [rsp+8]            /* x */
    call    vec_axpy                /* rdx += xmm0 * rsi */

    /* r -= alpha * q  -> r += (-alpha) * q */
    mov     rdi, rbx                /* n */
    movsd   xmm0, [rsp+24]          /* alpha */
    xorpd   xmm0, [rel neg_mask]    /* -alpha */
    mov     rsi, [rbp + rbx*16]     /* q */
    mov     rdx, rbp                /* r */
    call    vec_axpy                /* rdx += xmm0 * rsi */

    /* ---------------------------------------------------------
     * rr_new = dot(r, r)
     * --------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    mov     rsi, rbp                /* r */
    mov     rdx, rbp                /* r */
    call    dot_product             /* xmm0 = rr_new */
    movsd   [rsp+32], xmm0          /* save rr_new (beta will use it) */

    /* ---------------------------------------------------------
     * beta = rr_new / rr
     * --------------------------------------------------------- */
    movsd   xmm0, [rsp+32]          /* rr_new */
    divsd   xmm0, [rsp+16]          /* beta = rr_new / rr */
    movsd   [rsp+32], xmm0          /* save beta (overwrite rr_new) */

    /* ---------------------------------------------------------
     * rr = rr_new
     * --------------------------------------------------------- */
    movsd   xmm0, [rsp+32]          /* rr_new */
    movsd   [rsp+16], xmm0          /* update rr */

    /* ---------------------------------------------------------
     * p = r + beta * p
     * --------------------------------------------------------- */
    mov     rdi, rbx                /* n */
    movsd   xmm0, [rsp+32]          /* beta */
    movsd   xmm1, [rsp+24]          /* alpha? No, we need 1.0 for r coefficient.
                                     * Actually p = r + beta * p.
                                     * We'll use a kernel: y = a*x + b*y.
                                     * Here y = p, x = r, a = 1.0, b = beta.
                                     * But we can do: p = beta * p; p += r.
                                     * Simpler: call vec_axpby with a=1.0, b=beta.
                                     * We'll load 1.0 into xmm1. */
    movsd   xmm1, [rel one]         /* 1.0 */
    mov     rsi, rbp                /* r */
    mov     rdx, [rbp + rbx*8]      /* p */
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
    movsd   xmm0, [rsp+16]

    /* Epilogue */
    add     rsp, 72
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

/* =============================================================
 * Helper: apply_stencil
 * Computes v = A*u for 3D 7-point stencil (Laplacian).
 * Arguments (System V):
 *   RDI = nx, RSI = ny, RDX = nz, RCX = u (const double*), R8 = v (double*)
 * Uses only volatile registers (rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11).
 * Preserves rbx, rbp, r12-r15.
 * ============================================================= */
.apply_stencil:
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r12, rdi                /* nx */
    mov     r13, rsi                /* ny */
    mov     r14, rdx                /* nz */
    mov     r15, rcx                /* u */
    /* r8 = v */

    /* Precompute strides in bytes */
    mov     rax, r13                /* ny */
    imul    rax, r14                /* ny*nz */
    shl     rax, 3                  /* stride_i_byte = 8*ny*nz */
    mov     rdi, rax                /* rdi = stride_i_byte */

    mov     rax, r14                /* nz */
    shl     rax, 3                  /* stride_j_byte = 8*nz */
    mov     rsi, rax                /* rsi = stride_j_byte */

    mov     rax, r14                /* nz */
    shl     rax, 3                  /* nz_byte = 8*nz (same as stride_j_byte) */
    /* we'll keep nz_byte in r9? but r9 is free. Let's use r9 for nz_byte. */
    mov     r9, rax                 /* r9 = nz_byte */

    /* Loop over i */
    xor     r10, r10                /* i = 0 */
.loop_i:
    cmp     r10, r12
    jge     .loop_i_done

    /* Loop over j */
    xor     r11, r11                /* j = 0 */
.loop_j:
    cmp     r11, r13
    jge     .loop_j_done

    /* Compute base byte offset for this (i,j): base = i*stride_i_byte + j*stride_j_byte */
    mov     rax, r10
    imul    rax, rdi                /* i*stride_i_byte */
    mov     rcx, r11
    imul    rcx, rsi                /* j*stride_j_byte */
    add     rax, rcx                /* rax = base_byte */

    /* Scalar loop over k (vectorization is complex with boundaries; scalar is simpler) */
    xor     rdx, rdx                /* k = 0 */
.loop_k:
    cmp     rdx, r14
    jge     .loop_k_done

    /* Linear index c = base/8 + k. We'll compute neighbor addresses directly. */
    /* v[c] = 6*u[c] */
    movsd   xmm0, [r15 + rax + rdx*8]   /* u[c] */
    mulsd   xmm0, [rel six]             /* 6*u[c] */

    /* i > 0 ? */
    test    r10, r10
    jz      .skip_im1
    subsd   xmm0, [r15 + rax + rdx*8 - rdi]   /* u[c - ny*nz] */
.skip_im1:
    /* i < nx-1 ? */
    mov     rcx, r12
    dec     rcx
    cmp     r10, rcx
    jge     .skip_ip1
    addsd   xmm0, [r15 + rax + rdx*8 + rdi]   /* wait: subtract u[c+ny*nz] */
    subsd   xmm0, [r15 + rax + rdx*8 + rdi]
.skip_ip1:
    /* j > 0 ? */
    test    r11, r11
    jz      .skip_jm1
    subsd   xmm0, [r15 + rax + rdx*8 - rsi]   /* u[c - nz] */
.skip_jm1:
    /* j < ny-1 ? */
    mov     rcx, r13
    dec     rcx
    cmp     r11, rcx
    jge     .skip_jp1
    subsd   xmm0, [r15 + rax + rdx*8 + rsi]   /* u[c + nz] */
.skip_jp1:
    /* k > 0 ? */
    test    rdx, rdx
    jz      .skip_km1
    subsd   xmm0, [r15 + rax + rdx*8 - 8]     /* u[c - 1] */
.skip_km1:
    /* k < nz-1 ? */
    mov     rcx, r14
    dec     rcx
    cmp     rdx, rcx
    jge     .skip_kp1
    subsd   xmm0, [r15 + rax + rdx*8 + 8]     /* u[c + 1] */
.skip_kp1:

    /* Store result */
    movsd   [r8 + rax + rdx*8], xmm0

    inc     rdx
    jmp     .loop_k
.loop_k_done:

    inc     r11
    jmp     .loop_j
.loop_j_done:

    inc     r10
    jmp     .loop_i
.loop_i_done:

    pop     r15
    pop     r14
    pop     r13
    pop     r12
    ret

/* =============================================================
 * Vectorized kernels (AVX2)
 * All use volatile registers only, preserve rbx,rbp,r12-r15.
 * ============================================================= */

.vec_sub:
    /* rcx = rsi - rdx (element-wise), length rdi.
     * rdi = n, rsi = src1, rdx = src2, rcx = dest */
    push    r10
    push    r11
    mov     r10, rdi                /* n */
    xor     r11, r11                /* index = 0 */
    test    r10, r10
    jz      .vec_sub_done
.vec_sub_loop:
    cmp     r11, r10
    jge     .vec_sub_done
    /* Process 4 doubles at a time with AVX2 */
    mov     rax, r10
    sub     rax, r11
    cmp     rax, 4
    jl      .vec_sub_scalar
    vmovupd ymm0, [rsi + r11*8]
    vmovupd ymm1, [rdx + r11*8]
    vsubpd  ymm0, ymm0, ymm1
    vmovupd [rcx + r11*8], ymm0
    add     r11, 4
    jmp     .vec_sub_loop
.vec_sub_scalar:
    movsd   xmm0, [rsi + r11*8]
    subsd   xmm0, [rdx + r11*8]
    movsd   [rcx + r11*8], xmm0
    inc     r11
    jmp     .vec_sub_loop
.vec_sub_done:
    pop     r11
    pop     r10
    ret

.vec_copy:
    /* rdx = rsi, length rdi */
    push    r10
    push    r11
    mov     r10, rdi
    xor     r11, r11
    test    r10, r10
    jz      .vec_copy_done
.vec_copy_loop:
    cmp     r11, r10
    jge     .vec_copy_done
    mov     rax, r10
    sub     rax, r11
    cmp     rax, 4
    jl      .vec_copy_scalar
    vmovupd ymm0, [rsi + r11*8]
    vmovupd [rdx + r11*8], ymm0
    add     r11, 4
    jmp     .vec_copy_loop
.vec_copy_scalar:
    movsd   xmm0, [rsi + r11*8]
    movsd   [rdx + r11*8], xmm0
    inc     r11
    jmp     .vec_copy_loop
.vec_copy_done:
    pop     r11
    pop     r10
    ret

.dot_product:
    /* Returns dot(rsi, rdx) in xmm0, length rdi */
    push    r10
    push    r11
    vxorpd  ymm0, ymm0, ymm0        /* accumulator */
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3
    mov     r10, rdi                /* n */
    xor     r11, r11                /* index */
    test    r10, r10
    jz      .dot_hadd
.dot_loop:
    cmp     r11, r10
    jge     .dot_hadd
    mov     rax, r10
    sub     rax, r11
    cmp     rax, 4
    jl      .dot_scalar
    vmovupd ymm4, [rsi + r11*8]
    vmovupd ymm5, [rdx + r11*8]
    vfmadd231pd ymm0, ymm4, ymm5    /* ymm0 += ymm4 * ymm5 */
    add     r11, 4
    jmp     .dot_loop
.dot_scalar:
    movsd   xmm4, [rsi + r11*8]
    mulsd   xmm4, [rdx + r11*8]
    vaddsd  xmm0, xmm0, xmm4        /* add to low element of ymm0 */
    inc     r11
    jmp     .dot_loop
.dot_hadd:
    /* Horizontal sum of ymm0 */
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0
    pop     r11
    pop     r10
    ret

.vec_axpy:
    /* rdx += xmm0 * rsi, length rdi. xmm0 = alpha */
    push    r10
    push    r11
    vbroadcastsd ymm0, xmm0         /* broadcast alpha */
    mov     r10, rdi
    xor     r11, r11
    test    r10, r10
    jz      .vec_axpy_done
.vec_axpy_loop:
    cmp     r11, r10
    jge     .vec_axpy_done
    mov     rax, r10
    sub     rax, r11
    cmp     rax, 4
    jl      .vec_axpy_scalar
    vmovupd ymm1, [rsi + r11*8]
    vfmadd231pd ymm1, ymm0, [rdx + r11*8]  /* ymm1 = alpha*ymm1 + ymm_dest? Wait: vfmadd231pd a,b,c -> a*b+c.
                                             * We want dest = alpha*src + dest.
                                             * So: vmovupd ymm1, [rdx+r11*8]; vfmadd231pd ymm1, ymm0, [rsi+r11*8] */
    vmovupd ymm1, [rdx + r11*8]
    vfmadd231pd ymm1, ymm0, [rsi + r11*8]
    vmovupd [rdx + r11*8], ymm1
    add     r11, 4
    jmp     .vec_axpy_loop
.vec_axpy_scalar:
    movsd   xmm1, [rsi + r11*8]
    mulsd   xmm1, xmm0
    addsd   xmm1, [rdx + r11*8]
    movsd   [rdx + r11*8], xmm1
    inc     r11
    jmp     .vec_axpy_loop
.vec_axpy_done:
    pop     r11
    pop     r10
    ret

.vec_axpby:
    /* rdx = xmm1 * rsi + xmm0 * rdx, length rdi.
     * xmm1 = a (coeff for rsi), xmm0 = b (coeff for rdx) */
    push    r10
    push    r11
    vbroadcastsd ymm1, xmm1         /* a */
    vbroadcastsd ymm0, xmm0         /* b */
    mov     r10, rdi
    xor     r11, r11
    test    r10, r10
    jz      .vec_axpby_done
.vec_axpby_loop:
    cmp     r11, r10
    jge     .vec_axpby_done
    mov     rax, r10
    sub     rax, r11
    cmp     rax, 4
    jl      .vec_axpby_scalar
    vmovupd ymm2, [rsi + r11*8]
    vfmadd231pd ymm2, ymm1, [rdx + r11*8]  /* ymm2 = a*ymm2 + b*ymm_dest? No, vfmadd231pd ymm2, ymm1, [rdx] -> ymm2 = ymm2*ymm1 + [rdx].
                                             * We want dest = a*src + b*dest.
                                             * So load dest into ymm3, compute a*src in ymm2, then ymm2 = ymm2 + b*ymm3. */
    vmovupd ymm3, [rdx + r11*8]
    vmulpd  ymm2, ymm2, ymm1        /* a*src */
    vfmadd231pd ymm2, ymm0, ymm3    /* ymm2 = b*dest + a*src */
    vmovupd [rdx + r11*8], ymm2
    add     r11, 4
    jmp     .vec_axpby_loop
.vec_axpby_scalar:
    movsd   xmm2, [rsi + r11*8]
    mulsd   xmm2, xmm1
    movsd   xmm3, [rdx + r11*8]
    mulsd   xmm3, xmm0
    addsd   xmm2, xmm3
    movsd   [rdx + r11*8], xmm2
    inc     r11
    jmp     .vec_axpby_loop
.vec_axpby_done:
    pop     r11
    pop     r10
    ret

/* =============================================================
 * Constants
 * ============================================================= */
.section .rodata
.align 16
six:      .double 6.0
one:      .double 1.0
neg_mask: .long 0, 0x80000000, 0, 0  /* sign bit for double (low 64 bits) */

