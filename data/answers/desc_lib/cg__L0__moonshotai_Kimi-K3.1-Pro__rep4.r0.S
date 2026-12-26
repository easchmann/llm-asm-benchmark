    .section .rodata
    .p2align 3
.LC_six:
    .double 6.0

    .text

/*
 * Inline apply(nx, ny, nz, u, v).
 *
 * Input registers:
 *   rsi = u
 *   rdi = v
 *   r12 = nx, r13 = ny, r14 = nz
 *
 * Clobbers rax, rcx, rdx, r8-r11 and xmm0.
 */
    .macro CG_APPLY
    movq    %r13, %r8
    imulq   %r14, %r8              /* r8 = ny * nz */

    xorl    %eax, %eax             /* linear index c */
    xorl    %r9d, %r9d             /* i */
.Lapply_i\@:
    xorl    %r10d, %r10d           /* j */
.Lapply_j\@:
    xorl    %r11d, %r11d           /* k */
.Lapply_k\@:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   .LC_six(%rip), %xmm0

    testq   %r9, %r9
    jz      .Lapply_no_im\@
    movq    %rax, %rcx
    subq    %r8, %rcx
    subsd   (%rsi,%rcx,8), %xmm0
.Lapply_no_im\@:

    leaq    1(%r9), %rcx
    cmpq    %r12, %rcx
    jge     .Lapply_no_ip\@
    movq    %rax, %rdx
    addq    %r8, %rdx
    subsd   (%rsi,%rdx,8), %xmm0
.Lapply_no_ip\@:

    testq   %r10, %r10
    jz      .Lapply_no_jm\@
    movq    %rax, %rcx
    subq    %r14, %rcx
    subsd   (%rsi,%rcx,8), %xmm0
.Lapply_no_jm\@:

    leaq    1(%r10), %rcx
    cmpq    %r13, %rcx
    jge     .Lapply_no_jp\@
    movq    %rax, %rdx
    addq    %r14, %rdx
    subsd   (%rsi,%rdx,8), %xmm0
.Lapply_no_jp\@:

    testq   %r11, %r11
    jz      .Lapply_no_km\@
    leaq    -1(%rax), %rcx
    subsd   (%rsi,%rcx,8), %xmm0
.Lapply_no_km\@:

    leaq    1(%r11), %rcx
    cmpq    %r14, %rcx
    jge     .Lapply_no_kp\@
    leaq    1(%rax), %rdx
    subsd   (%rsi,%rdx,8), %xmm0
.Lapply_no_kp\@:

    movsd   %xmm0, (%rdi,%rax,8)

    incq    %rax
    incq    %r11
    cmpq    %r14, %r11
    jl      .Lapply_k\@

    incq    %r10
    cmpq    %r13, %r10
    jl      .Lapply_j\@

    incq    %r9
    cmpq    %r12, %r9
    jl      .Lapply_i\@
    .endm

    .globl  cg
    .type   cg, @function
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /*
     * Local stack slots:
     *   -48(%rbp)  = b
     *   -56(%rbp)  = x
     *   -64(%rbp)  = r / work
     *   -72(%rbp)  = p
     *   -80(%rbp)  = q
     *   -88(%rbp)  = rr
     *   -96(%rbp)  = alpha
     */

    movq    %rdi, %r12             /* nx */
    movq    %rsi, %r13             /* ny */
    movq    %rdx, %r14             /* nz */
    movq    %rcx, %rbx             /* iters */
    movq    %r8, -48(%rbp)         /* b */
    movq    %r9, -56(%rbp)         /* x */

    movq    %r12, %r15
    imulq   %r13, %r15
    imulq   %r14, %r15             /* n = nx * ny * nz */

    movq    16(%rbp), %rax         /* seventh argument: work */
    movq    %rax, -64(%rbp)        /* r = work */
    leaq    (%rax,%r15,8), %rcx
    movq    %rcx, -72(%rbp)        /* p = work + n */
    leaq    (%rcx,%r15,8), %rdx
    movq    %rdx, -80(%rbp)        /* q = work + 2*n */

    /* apply(nx, ny, nz, x, q) */
    movq    -56(%rbp), %rsi
    movq    -80(%rbp), %rdi
    CG_APPLY

    /*
     * r[i] = b[i] - q[i]
     * p[i] = r[i]
     * rr = dot(n, r, r)
     */
    movq    -48(%rbp), %rsi        /* b */
    movq    -80(%rbp), %rdi        /* q */
    movq    -64(%rbp), %rdx        /* r */
    movq    -72(%rbp), %rcx        /* p */
    xorl    %eax, %eax
    pxor    %xmm0, %xmm0           /* rr accumulator */
.Lcg_initialize:
    movsd   (%rsi,%rax,8), %xmm1
    subsd   (%rdi,%rax,8), %xmm1
    movsd   %xmm1, (%rdx,%rax,8)
    movsd   %xmm1, (%rcx,%rax,8)

    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rax
    cmpq    %r15, %rax
    jl      .Lcg_initialize

    movsd   %xmm0, -88(%rbp)
    testq   %rbx, %rbx
    jle     .Lcg_done

.Lcg_iteration:
    /* apply(nx, ny, nz, p, q) */
    movq    -72(%rbp), %rsi
    movq    -80(%rbp), %rdi
    CG_APPLY

    /* Compute dot(n, p, q). */
    movq    -72(%rbp), %rsi
    movq    -80(%rbp), %rdi
    xorl    %eax, %eax
    pxor    %xmm0, %xmm0
.Lcg_dot_pq:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdi,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lcg_dot_pq

    /* alpha = rr / dot(n, p, q) */
    movsd   -88(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -96(%rbp)

    /*
     * Update x and r, and accumulate rr_new in the same index order
     * as dot(n, r, r).
     */
    movq    -56(%rbp), %rsi        /* x */
    movq    -72(%rbp), %rdi        /* p */
    movq    -64(%rbp), %rdx        /* r */
    movq    -80(%rbp), %rcx        /* q */
    movsd   -96(%rbp), %xmm2       /* alpha */
    pxor    %xmm3, %xmm3           /* rr_new */
    xorl    %eax, %eax

.Lcg_update_xr:
    movsd   (%rsi,%rax,8), %xmm0
    movsd   (%rdi,%rax,8), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi,%rax,8)

    movsd   (%rdx,%rax,8), %xmm0
    movsd   (%rcx,%rax,8), %xmm1
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx,%rax,8)

    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm3

    incq    %rax
    cmpq    %r15, %rax
    jl      .Lcg_update_xr

    /* beta = rr_new / rr; rr = rr_new */
    movsd   -88(%rbp), %xmm0
    movapd  %xmm3, %xmm1
    divsd   %xmm0, %xmm1           /* xmm1 = beta */
    movsd   %xmm3, -88(%rbp)

    /* p[i] = r[i] + beta * p[i] */
    movq    -72(%rbp), %rsi        /* p */
    movq    -64(%rbp), %rdi        /* r */
    xorl    %eax, %eax
.Lcg_update_p:
    movsd   (%rdi,%rax,8), %xmm0
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rsi,%rax,8)

    incq    %rax
    cmpq    %r15, %rax
    jl      .Lcg_update_p

    decq    %rbx
    jnz     .Lcg_iteration

.Lcg_done:
    movsd   -88(%rbp), %xmm0

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   cg, .-cg
    .section .note.GNU-stack,"",@progbits
