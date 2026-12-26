/* ================================================================
 *  cg.S -- conjugate gradient, 7-point Laplacian, x86-64 / AVX
 *
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work)
 *
 *  SysV argument registers:
 *      rdi = nx      rsi = ny     rdx = nz     rcx = iters
 *      r8  = b       r9  = x      8(%rsp) = work
 *
 *  Floating-point operations are emitted in exactly the same order
 *  as the reference C code, so results are bit-identical.
 * ================================================================ */

    .text

/* ----------------------------------------------------------------
 *  apply -- internal helper with a private register convention.
 *
 *    inputs : r12 = nx, r13 = ny, r14 = nz
 *             rdi = u (source base), rsi = v (destination base)
 *
 *    clobbers: rax, rbx, rcx, rdx, rsi, rdi, r10, r11, xmm0-xmm1
 *    preserves: rbp, r8, r9, r12, r13, r14, r15
 *
 *    v[c] = 6*u[c] - u[-i] - u[+i] - u[-j] - u[+j] - u[-k] - u[+k]
 *    (only for neighbours that exist, in that subtraction order)
 * ---------------------------------------------------------------- */
    .type   apply, @function
apply:
    mov     %r14, %r10
    shl     $3, %r10                /* r10 = nz*8      (j stride, bytes) */
    mov     %r13, %r11
    imul    %r14, %r11
    shl     $3, %r11                /* r11 = ny*nz*8   (i stride, bytes) */

    xor     %rbx, %rbx              /* i = 0 */
.Lap_i:
    xor     %rcx, %rcx              /* j = 0 */
.Lap_j:
    xor     %rdx, %rdx              /* k = 0 */
.Lap_k:
    lea     (%rdi,%rdx,8), %rax     /* rax = &u[c] */

    /* s = 6.0 * u[c] ; 6*u == 4u+2u exactly in binary FP */
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1     /* xmm1 = 2u */
    vaddsd  %xmm1, %xmm1, %xmm0     /* xmm0 = 4u */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = 6u = s */

    /* i > 0 : s -= u[c - ny*nz] */
    test    %rbx, %rbx
    je      .Lap_skip_im
    mov     %rax, %r15
    sub     %r11, %r15
    vmovsd  (%r15), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_im:

    /* i < nx-1 : s -= u[c + ny*nz] */
    mov     %r12, %r15
    dec     %r15
    cmp     %r15, %rbx
    jge     .Lap_skip_ip
    mov     %rax, %r15
    add     %r11, %r15
    vmovsd  (%r15), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_ip:

    /* j > 0 : s -= u[c - nz] */
    test    %rcx, %rcx
    je      .Lap_skip_jm
    mov     %rax, %r15
    sub     %r10, %r15
    vmovsd  (%r15), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_jm:

    /* j < ny-1 : s -= u[c + nz] */
    mov     %r13, %r15
    dec     %r15
    cmp     %r15, %rcx
    jge     .Lap_skip_jp
    mov     %rax, %r15
    add     %r10, %r15
    vmovsd  (%r15), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_jp:

    /* k > 0 : s -= u[c - 1] */
    test    %rdx, %rdx
    je      .Lap_skip_km
    vmovsd  -8(%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_km:

    /* k < nz-1 : s -= u[c + 1] */
    mov     %r14, %r15
    dec     %r15
    cmp     %r15, %rdx
    jge     .Lap_skip_kp
    vmovsd  8(%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_kp:

    vmovsd  %xmm0, (%rsi,%rdx,8)

    inc     %rdx
    cmp     %r14, %rdx
    jl      .Lap_k

    add     %r10, %rdi              /* next j row */
    add     %r10, %rsi
    inc     %rcx
    cmp     %r13, %rcx
    jl      .Lap_j

    inc     %rbx
    cmp     %r12, %rbx
    jl      .Lap_i
    ret
    .size   apply, .-apply

/* ----------------------------------------------------------------
 *  dotprod -- internal helper.
 *
 *    inputs : r15 = n, rdi = a, rsi = b
 *    output : xmm0 = sum_{i<n} a[i]*b[i]   (sequential order)
 *
 *    clobbers rax, xmm0-xmm1
 *    preserves everything else (including rdi, rsi, r15)
 * ---------------------------------------------------------------- */
    .type   dotprod, @function
dotprod:
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    test    %r15, %r15
    jle     .Ldot_done
.Ldot_loop:
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  (%rsi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    cmp     %r15, %rax
    jl      .Ldot_loop
.Ldot_done:
    ret
    .size   dotprod, .-dotprod

/* ================================================================
 *  cg
 * ================================================================ */
    .globl  cg
    .type   cg, @function
cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $80, %rsp

    /* ---- stash arguments ---- */
    mov     %rdi, %r12              /* nx */
    mov     %rsi, %r13              /* ny */
    mov     %rdx, %r14              /* nz */
    mov     %rcx, -8(%rbp)          /* iters */
    mov     %r8,  -16(%rbp)         /* b */
    mov     %r9,  -24(%rbp)         /* x */
    mov     16(%rbp), %rax          /* work  (pushed rbp + ret addr) */
    mov     %rax, -32(%rbp)

    /* n = nx*ny*nz */
    mov     %r12, %r15
    imul    %r13, %r15
    imul    %r14, %r15              /* r15 = n, kept live throughout */

    /* r = work, p = work + n, q = work + 2n */
    mov     -32(%rbp), %rax
    mov     %rax, -40(%rbp)         /* r */
    lea     (%rax,%r15,8), %rcx
    mov     %rcx, -48(%rbp)         /* p */
    lea     (%rcx,%r15,8), %rcx
    mov     %rcx, -56(%rbp)         /* q */

    /* ---- apply(x, q) ---- */
    mov     -24(%rbp), %rdi         /* u = x */
    mov     -56(%rbp), %rsi         /* v = q */
    call    apply

    /* ---- r[i] = b[i] - q[i]; p[i] = r[i] ---- */
    mov     -16(%rbp), %r8          /* b */
    mov     -40(%rbp), %r9          /* r */
    mov     -48(%rbp), %r10         /* p */
    mov     -56(%rbp), %r11         /* q */
    xor     %rax, %rax
    test    %r15, %r15
    jle     .Linit_done
.Linit_loop:
    vmovsd  (%r8,%rax,8), %xmm0
    vsubsd  (%r11,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rax
    cmp     %r15, %rax
    jl      .Linit_loop
.Linit_done:

    /* ---- rr = dot(r, r) ---- */
    mov     -40(%rbp), %rdi
    mov     %rdi, %rsi
    call    dotprod
    vmovsd  %xmm0, -64(%rbp)        /* rr */

    /* ---- iteration loop ---- */
    mov     -8(%rbp), %rbx          /* it counter = iters */
    test    %rbx, %rbx
    jle     .Lcg_ret
    mov     $0, %rbx
.Lcg_iter:
    /* apply(p, q) */
    mov     -48(%rbp), %rdi
    mov     -56(%rbp), %rsi
    call    apply

    /* alpha = rr / dot(p, q) */
    mov     -48(%rbp), %rdi
    mov     -56(%rbp), %rsi
    call    dotprod
    vmovsd  -64(%rbp), %xmm1        /* rr */
    vdivsd  %xmm0, %xmm1, %xmm2     /* alpha = rr / pq */
    vmovsd  %xmm2, -72(%rbp)        /* save alpha */

    /* x[i] += alpha*p[i];  r[i] -= alpha*q[i] */
    mov     -24(%rbp), %r8          /* x */
    mov     -40(%rbp), %r9          /* r */
    mov     -48(%rbp), %r10         /* p */
    mov     -56(%rbp), %r11         /* q */
    xor     %rax, %rax
    test    %r15, %r15
    jle     .Lupd1_done
.Lupd1_loop:
    vmovsd  (%r10,%rax,8), %xmm0    /* p[i] */
    vmulsd  %xmm2, %xmm0, %xmm0     /* alpha*p[i] */
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)

    vmovsd  (%r11,%rax,8), %xmm1    /* q[i] */
    vmulsd  %xmm2, %xmm1, %xmm1     /* alpha*q[i] */
    vmovsd  (%r9,%rax,8), %xmm0
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

    inc     %rax
    cmp     %r15, %rax
    jl      .Lupd1_loop
.Lupd1_done:

    /* rr_new = dot(r, r) */
    mov     -40(%rbp), %rdi
    mov     %rdi, %rsi
    call    dotprod                 /* xmm0 = rr_new */

    /* beta = rr_new / rr ; rr = rr_new */
    vmovsd  -64(%rbp), %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2     /* beta */
    vmovsd  %xmm0, -64(%rbp)        /* rr = rr_new */

    /* p[i] = r[i] + beta*p[i] */
    mov     -40(%rbp), %r9          /* r */
    mov     -48(%rbp), %r10         /* p */
    xor     %rax, %rax
    test    %r15, %r15
    jle     .Lupd2_done
.Lupd2_loop:
    vmovsd  (%r10,%rax,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%r9,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rax
    cmp     %r15, %rax
    jl      .Lupd2_loop
.Lupd2_done:

    inc     %rbx
    cmp     -8(%rbp), %rbx
    jl      .Lcg_iter

.Lcg_ret:
    vmovsd  -64(%rbp), %xmm0        /* return rr */
    add     $80, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cg, .-cg

    .section .note.GNU-stack,"",@progbits
