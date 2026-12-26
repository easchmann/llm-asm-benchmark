/* ================================================================
 *  cg.S -- conjugate gradient, 7-point Laplacian, x86-64 / AVX
 *
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work)
 *
 *  SysV argument registers:
 *      rdi = nx      rsi = ny     rdx = nz     rcx = iters
 *      r8  = b       r9  = x      16(%rbp) = work
 *
 *  Floating-point operations are emitted in exactly the same order
 *  as the reference C code, so results are bit-identical.
 *
 *  Register discipline
 *  -------------------
 *  All long-lived state lives in stack slots.  The internal helpers
 *  "apply" and "dotprod" use ONLY caller-saved scratch registers
 *  (rax, rcx, rdx, rsi, rdi, r8-r11) plus xmm0-xmm3, so they can
 *  never destroy the caller's bookkeeping.  rbx/r12-r15/rbp are
 *  saved on entry, left untouched by the helpers, and restored on
 *  exit, satisfying the SysV callee-saved rules.
 * ================================================================ */

    .text

/* ----------------------------------------------------------------
 *  Stack frame of cg (relative to %rbp)
 *
 *    -8  : iters
 *   -16  : b
 *   -24  : x
 *   -32  : work
 *   -40  : r pointer
 *   -48  : p pointer
 *   -56  : q pointer
 *   -64  : rr
 *   -72  : alpha / beta
 *   -80  : n
 *   -88  : nx
 *   -96  : ny
 *  -104  : nz
 *  -112  : ny*nz*8   (i stride in bytes)
 *  -120  : nz*8      (j stride in bytes)
 *  -128  : iteration counter "it"
 *  -136  : (pad / alignment)
 * ---------------------------------------------------------------- */

/* ----------------------------------------------------------------
 *  apply -- v = A*u  (7-point Laplacian, Dirichlet-ish boundaries)
 *
 *    inputs : rdi = u (source base), rsi = v (destination base)
 *             grid sizes and strides read from cg's frame via rbp
 *
 *    clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0-xmm1
 *    preserves: rbx, rbp, r12, r13, r14, r15
 * ---------------------------------------------------------------- */
    .type   apply, @function
apply:
    mov     -112(%rbp), %r10        /* r10 = ny*nz*8  (i stride) */
    mov     -120(%rbp), %r11        /* r11 = nz*8     (j stride) */

    xor     %r8, %r8                /* r8 = i = 0 */
.Lap_i:
    xor     %r9, %r9                /* r9 = j = 0 */
.Lap_j:
    xor     %rdx, %rdx              /* rdx = k = 0 */
.Lap_k:
    lea     (%rdi,%rdx,8), %rax     /* rax = &u[c] */

    /* s = 6.0 * u[c]   (4u + 2u is exact in binary FP) */
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1     /* xmm1 = 2u */
    vaddsd  %xmm1, %xmm1, %xmm0     /* xmm0 = 4u */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = 6u = s */

    /* if (i > 0)       s -= u[c - ny*nz] */
    test    %r8, %r8
    je      .Lap_skip_im
    mov     %rax, %rcx
    sub     %r10, %rcx
    vmovsd  (%rcx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_im:

    /* if (i < nx-1)    s -= u[c + ny*nz] */
    mov     -88(%rbp), %rcx         /* nx */
    dec     %rcx
    cmp     %rcx, %r8
    jge     .Lap_skip_ip
    mov     %rax, %rcx
    add     %r10, %rcx
    vmovsd  (%rcx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_ip:

    /* if (j > 0)       s -= u[c - nz] */
    test    %r9, %r9
    je      .Lap_skip_jm
    mov     %rax, %rcx
    sub     %r11, %rcx
    vmovsd  (%rcx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_jm:

    /* if (j < ny-1)    s -= u[c + nz] */
    mov     -96(%rbp), %rcx         /* ny */
    dec     %rcx
    cmp     %rcx, %r9
    jge     .Lap_skip_jp
    mov     %rax, %rcx
    add     %r11, %rcx
    vmovsd  (%rcx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_jp:

    /* if (k > 0)       s -= u[c - 1] */
    test    %rdx, %rdx
    je      .Lap_skip_km
    vmovsd  -8(%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_km:

    /* if (k < nz-1)    s -= u[c + 1] */
    mov     -104(%rbp), %rcx        /* nz */
    dec     %rcx
    cmp     %rcx, %rdx
    jge     .Lap_skip_kp
    vmovsd  8(%rax), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lap_skip_kp:

    vmovsd  %xmm0, (%rsi,%rdx,8)

    inc     %rdx
    cmp     -104(%rbp), %rdx        /* k < nz ? */
    jl      .Lap_k

    add     %r11, %rdi              /* advance to next j row */
    add     %r11, %rsi
    inc     %r9
    cmp     -96(%rbp), %r9          /* j < ny ? */
    jl      .Lap_j

    inc     %r8
    cmp     -88(%rbp), %r8          /* i < nx ? */
    jl      .Lap_i
    ret
    .size   apply, .-apply

/* ----------------------------------------------------------------
 *  dotprod -- xmm0 = sum_{i<n} a[i]*b[i], strictly sequential
 *
 *    inputs : rdi = a, rsi = b, n read from -80(%rbp)
 *    clobbers: rax, rcx, xmm0, xmm1
 *    preserves: rbx, rbp, r12-r15, rdi, rsi, rdx, r8-r11
 * ---------------------------------------------------------------- */
    .type   dotprod, @function
dotprod:
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     -80(%rbp), %rcx         /* n */
    xor     %rax, %rax
    test    %rcx, %rcx
    jle     .Ldot_done
.Ldot_loop:
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  (%rsi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    cmp     %rcx, %rax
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
    sub     $160, %rsp              /* keeps rsp 16-byte aligned */

    /* ---- stash arguments into the frame ---- */
    mov     %rdi, -88(%rbp)         /* nx */
    mov     %rsi, -96(%rbp)         /* ny */
    mov     %rdx, -104(%rbp)        /* nz */
    mov     %rcx, -8(%rbp)          /* iters */
    mov     %r8,  -16(%rbp)         /* b */
    mov     %r9,  -24(%rbp)         /* x */
    mov     16(%rbp), %rax          /* work: [rbp]=saved rbp, [rbp+8]=ret */
    mov     %rax, -32(%rbp)

    /* strides: j stride = nz*8, i stride = ny*nz*8 */
    mov     %rdx, %rax
    shl     $3, %rax
    mov     %rax, -120(%rbp)        /* nz*8 */
    mov     %rsi, %rcx
    imul    %rdx, %rcx              /* ny*nz */
    mov     %rcx, %rax
    shl     $3, %rax
    mov     %rax, -112(%rbp)        /* ny*nz*8 */

    /* n = nx*ny*nz */
    mov     %rcx, %rax
    imul    %rdi, %rax
    mov     %rax, -80(%rbp)         /* n */

    /* r = work, p = work + n, q = work + 2n */
    mov     -32(%rbp), %rcx
    mov     %rcx, -40(%rbp)         /* r */
    lea     (%rcx,%rax,8), %rcx
    mov     %rcx, -48(%rbp)         /* p */
    lea     (%rcx,%rax,8), %rcx
    mov     %rcx, -56(%rbp)         /* q */

    /* ---- apply(nx,ny,nz, x, q) ---- */
    mov     -24(%rbp), %rdi         /* u = x */
    mov     -56(%rbp), %rsi         /* v = q */
    call    apply

    /* ---- r[i] = b[i] - q[i];  p[i] = r[i] ---- */
    mov     -16(%rbp), %r8          /* b */
    mov     -40(%rbp), %r9          /* r */
    mov     -48(%rbp), %r10         /* p */
    mov     -56(%rbp), %r11         /* q */
    mov     -80(%rbp), %rcx         /* n */
    xor     %rax, %rax
    test    %rcx, %rcx
    jle     .Linit_done
.Linit_loop:
    vmovsd  (%r8,%rax,8), %xmm0
    vsubsd  (%r11,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Linit_loop
.Linit_done:

    /* ---- rr = dot(n, r, r) ---- */
    mov     -40(%rbp), %rdi
    mov     %rdi, %rsi
    call    dotprod
    vmovsd  %xmm0, -64(%rbp)        /* rr */

    /* ---- for (it = 0; it < iters; it++) ---- */
    movq    $0, -128(%rbp)
    mov     -8(%rbp), %rax
    test    %rax, %rax
    jle     .Lcg_ret
.Lcg_iter:
    /* apply(nx,ny,nz, p, q) */
    mov     -48(%rbp), %rdi
    mov     -56(%rbp), %rsi
    call    apply

    /* alpha = rr / dot(n, p, q) */
    mov     -48(%rbp), %rdi
    mov     -56(%rbp), %rsi
    call    dotprod                 /* xmm0 = p.q */
    vmovsd  -64(%rbp), %xmm1        /* rr */
    vdivsd  %xmm0, %xmm1, %xmm2     /* alpha = rr / (p.q) */
    vmovsd  %xmm2, -72(%rbp)        /* save alpha */

    /* x[i] += alpha*p[i];  r[i] -= alpha*q[i] */
    mov     -24(%rbp), %r8          /* x */
    mov     -40(%rbp), %r9          /* r */
    mov     -48(%rbp), %r10         /* p */
    mov     -56(%rbp), %r11         /* q */
    mov     -80(%rbp), %rcx         /* n */
    xor     %rax, %rax
    test    %rcx, %rcx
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
    cmp     %rcx, %rax
    jl      .Lupd1_loop
.Lupd1_done:

    /* rr_new = dot(n, r, r) */
    mov     -40(%rbp), %rdi
    mov     %rdi, %rsi
    call    dotprod                 /* xmm0 = rr_new */

    /* beta = rr_new / rr ;  rr = rr_new */
    vmovsd  -64(%rbp), %xmm1        /* old rr */
    vdivsd  %xmm1, %xmm0, %xmm2     /* beta = rr_new / rr */
    vmovsd  %xmm0, -64(%rbp)        /* rr = rr_new */
    vmovsd  %xmm2, -72(%rbp)

    /* p[i] = r[i] + beta*p[i] */
    mov     -40(%rbp), %r9          /* r */
    mov     -48(%rbp), %r10         /* p */
    mov     -80(%rbp), %rcx         /* n */
    xor     %rax, %rax
    test    %rcx, %rcx
    jle     .Lupd2_done
.Lupd2_loop:
    vmovsd  (%r10,%rax,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%r9,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lupd2_loop
.Lupd2_done:

    /* it++ ; loop while it < iters */
    mov     -128(%rbp), %rax
    inc     %rax
    mov     %rax, -128(%rbp)
    cmp     -8(%rbp), %rax
    jl      .Lcg_iter

.Lcg_ret:
    vmovsd  -64(%rbp), %xmm0        /* return rr */
    add     $160, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cg, .-cg

    .section .note.GNU-stack,"",@progbits
