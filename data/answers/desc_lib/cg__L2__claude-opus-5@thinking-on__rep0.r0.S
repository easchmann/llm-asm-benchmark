/* call-id: 247739
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Conjugate gradient for the 7-point Laplacian with zero Dirichlet BC.
 *
 * work layout:  r = work, p = work + n, ap = work + 2n   (n = nx*ny*nz)
 *
 * Stack frame (rbp relative):
 *   -8 ..-40 : saved rbx, r12, r13, r14, r15
 *   -48 : nx          -56 : ny          -64 : nz
 *   -72 : ny*nz       -80 : n           -88 : iters
 *   -96 : b          -104 : x          -112 : r
 *  -120 : p          -128 : ap         -136 : rr
 *  -144 : alpha      -152 : rrnew
 *  -160 : lap src    -168 : lap dst
 */

    .section .rodata
    .align 8
.LC6:
    .double 6.0

    .text
    .globl cg
    .type   cg, @function
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $152, %rsp

    movq    %rdi, -48(%rbp)             /* nx    */
    movq    %rsi, -56(%rbp)             /* ny    */
    movq    %rdx, -64(%rbp)             /* nz    */
    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, -72(%rbp)             /* ny*nz */
    imulq   %rdi, %rax
    movq    %rax, -80(%rbp)             /* n     */
    movq    %rcx, -88(%rbp)             /* iters */
    movq    %r8,  -96(%rbp)             /* b     */
    movq    %r9,  -104(%rbp)            /* x     */
    movq    16(%rbp), %rbx              /* work  */
    movq    %rbx, -112(%rbp)            /* r  = work      */
    leaq    (%rbx,%rax,8), %rcx
    movq    %rcx, -120(%rbp)            /* p  = work + n  */
    leaq    (%rcx,%rax,8), %rcx
    movq    %rcx, -128(%rbp)            /* ap = work + 2n */

    /* ap = A * x */
    movq    -104(%rbp), %rdi
    movq    -128(%rbp), %rsi
    call    .Llap

    /* r = b - ap ; p = r */
    movq    -96(%rbp),  %rdi
    movq    -128(%rbp), %rsi
    movq    -112(%rbp), %rdx
    movq    -120(%rbp), %r8
    movq    -80(%rbp),  %rcx
    xorq    %rax, %rax
.Linit:
    vmovsd  (%rdi,%rax,8), %xmm0
    vsubsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Linit

    /* rr = r.r */
    movq    -112(%rbp), %rdi
    movq    %rdi, %rsi
    movq    -80(%rbp), %rdx
    call    .Ldot
    vmovsd  %xmm0, -136(%rbp)

    movq    -88(%rbp), %r15
    testq   %r15, %r15
    jle     .Lfinish

.Liter:
    /* ap = A * p */
    movq    -120(%rbp), %rdi
    movq    -128(%rbp), %rsi
    call    .Llap

    /* pap = p.ap */
    movq    -120(%rbp), %rdi
    movq    -128(%rbp), %rsi
    movq    -80(%rbp), %rdx
    call    .Ldot

    /* alpha = rr / pap */
    vmovsd  -136(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -144(%rbp)

    /* x += alpha * p */
    movq    -104(%rbp), %rdi
    movq    -120(%rbp), %rsi
    movq    -80(%rbp), %rdx
    vmovsd  -144(%rbp), %xmm0
    call    .Laxpy

    /* r += (-alpha) * ap */
    movq    -112(%rbp), %rdi
    movq    -128(%rbp), %rsi
    movq    -80(%rbp), %rdx
    vxorpd  %xmm0, %xmm0, %xmm0
    vsubsd  -144(%rbp), %xmm0, %xmm0
    call    .Laxpy

    /* rrnew = r.r */
    movq    -112(%rbp), %rdi
    movq    %rdi, %rsi
    movq    -80(%rbp), %rdx
    call    .Ldot
    vmovsd  %xmm0, -152(%rbp)

    /* beta = rrnew / rr ; p = r + beta * p */
    vdivsd  -136(%rbp), %xmm0, %xmm0
    movq    -120(%rbp), %rdi
    movq    -112(%rbp), %rsi
    movq    -80(%rbp), %rdx
    call    .Lxpay

    vmovsd  -152(%rbp), %xmm0
    vmovsd  %xmm0, -136(%rbp)

    decq    %r15
    jnz     .Liter

.Lfinish:
    vmovsd  -136(%rbp), %xmm0
    addq    $152, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

/* ------------------------------------------------------------------ */
/*  v = A * u        rdi = u, rsi = v                                 */
/*  (internal helper, uses the caller's frame through rbp)            */
/* ------------------------------------------------------------------ */
.Llap:
    movq    %rdi, -160(%rbp)
    movq    %rsi, -168(%rbp)
    vbroadcastsd .LC6(%rip), %ymm11
    xorq    %r10, %r10                  /* i = 0 */
.Llap_i:
    /* mask for i-1 plane (valid if i > 0) */
    movl    $0, %eax
    testq   %r10, %r10
    setne   %al
    negl    %eax
    vmovd   %eax, %xmm0
    vpbroadcastd %xmm0, %ymm12
    /* mask for i+1 plane (valid if i < nx-1) */
    movq    -48(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r10
    movl    $0, %eax
    setne   %al
    negl    %eax
    vmovd   %eax, %xmm0
    vpbroadcastd %xmm0, %ymm13

    xorq    %r11, %r11                  /* j = 0 */
.Llap_j:
    /* mask for j-1 line (valid if j > 0) */
    movl    $0, %eax
    testq   %r11, %r11
    setne   %al
    negl    %eax
    vmovd   %eax, %xmm0
    vpbroadcastd %xmm0, %ymm14
    /* mask for j+1 line (valid if j < ny-1) */
    movq    -56(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r11
    movl    $0, %eax
    setne   %al
    negl    %eax
    vmovd   %eax, %xmm0
    vpbroadcastd %xmm0, %ymm15

    /* rax = (i*ny + j)*nz + nz   (one past the end of this line) */
    movq    -56(%rbp), %rax
    imulq   %r10, %rax
    addq    %r11, %rax
    imulq   -64(%rbp), %rax
    addq    -64(%rbp), %rax
    movq    -160(%rbp), %rcx
    leaq    (%rcx,%rax,8), %rcx         /* rcx = end of u line */
    movq    -168(%rbp), %r9
    leaq    (%r9,%rax,8), %r9           /* r9  = end of v line */

    /* x-direction neighbour lines */
    movq    -72(%rbp), %rax
    shlq    $3, %rax                    /* ny*nz*8 */
    movq    %rcx, %rdx
    subq    %rax, %rdx
    leaq    (%rcx,%rax), %rsi
    testq   %r10, %r10
    cmoveq  %rcx, %rdx
    movq    -48(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r10
    cmoveq  %rcx, %rsi

    /* y-direction neighbour lines */
    movq    -64(%rbp), %rax
    shlq    $3, %rax                    /* nz*8 */
    movq    %rcx, %rdi
    subq    %rax, %rdi
    leaq    (%rcx,%rax), %r8
    testq   %r11, %r11
    cmoveq  %rcx, %rdi
    movq    -56(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r11
    cmoveq  %rcx, %r8

    movq    -64(%rbp), %rax
    negq    %rax                        /* k = -nz */

.Llap_k4:
    cmpq    $-4, %rax
    jg      .Llap_k1
    vmovupd (%rcx,%rax,8), %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0
    vmovupd (%rdx,%rax,8), %ymm1
    vandpd  %ymm12, %ymm1, %ymm1
    vmovupd (%rsi,%rax,8), %ymm2
    vandpd  %ymm13, %ymm2, %ymm2
    vmovupd (%rdi,%rax,8), %ymm3
    vandpd  %ymm14, %ymm3, %ymm3
    vmovupd (%r8,%rax,8),  %ymm4
    vandpd  %ymm15, %ymm4, %ymm4
    vsubpd  %ymm1, %ymm0, %ymm0
    vsubpd  %ymm2, %ymm0, %ymm0
    vsubpd  %ymm3, %ymm0, %ymm0
    vsubpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    addq    $4, %rax
    jmp     .Llap_k4

.Llap_k1:
    testq   %rax, %rax
    jz      .Lline_fix
.Llap_k1l:
    vmovsd  (%rcx,%rax,8), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vandpd  %xmm12, %xmm1, %xmm1
    vmovsd  (%rsi,%rax,8), %xmm2
    vandpd  %xmm13, %xmm2, %xmm2
    vmovsd  (%rdi,%rax,8), %xmm3
    vandpd  %xmm14, %xmm3, %xmm3
    vmovsd  (%r8,%rax,8),  %xmm4
    vandpd  %xmm15, %xmm4, %xmm4
    vsubsd  %xmm1, %xmm0, %xmm0
    vsubsd  %xmm2, %xmm0, %xmm0
    vsubsd  %xmm3, %xmm0, %xmm0
    vsubsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    incq    %rax
    jnz     .Llap_k1l

/* subtract the k-direction neighbours (rcx = u line end, r9 = v line end) */
.Lline_fix:
    movq    -64(%rbp), %rdx
    cmpq    $2, %rdx
    jl      .Lline_end
    negq    %rdx                        /* -nz */
    /* k = 0 : v[0] -= u[1] */
    vmovsd  (%r9,%rdx,8), %xmm0
    vsubsd  8(%rcx,%rdx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rdx,8)
    /* k = nz-1 : v[nz-1] -= u[nz-2] */
    vmovsd  -8(%r9), %xmm0
    vsubsd  -16(%rcx), %xmm0, %xmm0
    vmovsd  %xmm0, -8(%r9)
    /* 1 <= k <= nz-2 : v[k] -= u[k-1] ; v[k] -= u[k+1] */
    leaq    1(%rdx), %rax
.Lfix4:
    cmpq    $-5, %rax
    jg      .Lfix1
    vmovupd (%r9,%rax,8), %ymm0
    vsubpd  -8(%rcx,%rax,8), %ymm0, %ymm0
    vsubpd  8(%rcx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    addq    $4, %rax
    jmp     .Lfix4
.Lfix1:
    cmpq    $-1, %rax
    jge     .Lline_end
    vmovsd  (%r9,%rax,8), %xmm0
    vsubsd  -8(%rcx,%rax,8), %xmm0, %xmm0
    vsubsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    incq    %rax
    jmp     .Lfix1

.Lline_end:
    incq    %r11
    cmpq    -56(%rbp), %r11
    jl      .Llap_j
    incq    %r10
    cmpq    -48(%rbp), %r10
    jl      .Llap_i
    ret

/* ------------------------------------------------------------------ */
/*  xmm0 = sum a[i]*b[i]     rdi = a, rsi = b, rdx = n                */
/* ------------------------------------------------------------------ */
.Ldot:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xorq    %rax, %rax
    leaq    -7(%rdx), %rcx
.Ldot8:
    cmpq    %rcx, %rax
    jge     .Ldot_red
    vmovupd (%rdi,%rax,8), %ymm2
    vmulpd  (%rsi,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rdi,%rax,8), %ymm3
    vmulpd  32(%rsi,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    jmp     .Ldot8
.Ldot_red:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldot_t:
    cmpq    %rdx, %rax
    jge     .Ldot_done
    vmovsd  (%rdi,%rax,8), %xmm2
    vmulsd  (%rsi,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot_t
.Ldot_done:
    ret

/* ------------------------------------------------------------------ */
/*  y += a * x       rdi = y, rsi = x, rdx = n, xmm0 = a              */
/* ------------------------------------------------------------------ */
.Laxpy:
    vbroadcastsd %xmm0, %ymm5
    xorq    %rax, %rax
    leaq    -3(%rdx), %rcx
.Lax4:
    cmpq    %rcx, %rax
    jge     .Lax_t
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  (%rdi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .Lax4
.Lax_t:
    cmpq    %rdx, %rax
    jge     .Lax_done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lax_t
.Lax_done:
    ret

/* ------------------------------------------------------------------ */
/*  y = x + a * y    rdi = y, rsi = x, rdx = n, xmm0 = a              */
/* ------------------------------------------------------------------ */
.Lxpay:
    vbroadcastsd %xmm0, %ymm5
    xorq    %rax, %rax
    leaq    -3(%rdx), %rcx
.Lxp4:
    cmpq    %rcx, %rax
    jge     .Lxp_t
    vmovupd (%rdi,%rax,8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  (%rsi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .Lxp4
.Lxp_t:
    cmpq    %rdx, %rax
    jge     .Lxp_done
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lxp_t
.Lxp_done:
    ret

    .size   cg, .-cg
    .section .note.GNU-stack,"",@progbits
