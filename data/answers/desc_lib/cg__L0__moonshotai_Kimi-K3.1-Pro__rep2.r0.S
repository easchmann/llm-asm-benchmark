    .section .rodata
    .p2align 3
.LCcg_six:
    .double 6.0

    /*
     * Apply the stencil.
     * Input:  rsi = source array, rdi = destination array
     *         r12 = nx, r13 = ny, r14 = nz
     * Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0, xmm1
     */
    .macro CG_APPLY
    movq    %r13, %r11
    imulq   %r14, %r11
    shlq    $3, %r11              /* ny*nz*sizeof(double) */
    movq    %r14, %rcx
    shlq    $3, %rcx              /* nz*sizeof(double) */
    movsd   .LCcg_six(%rip), %xmm1

    xorl    %r8d, %r8d            /* i = 0 */
.Lcg_apply_i\@:
    xorl    %r9d, %r9d            /* j = 0 */
.Lcg_apply_j\@:
    xorl    %r10d, %r10d          /* k = 0 */
.Lcg_apply_k\@:
    movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0          /* s = 6.0 * u[c] */

    testq   %r8, %r8
    jz      .Lcg_apply_no_im\@
    movq    %rsi, %rdx
    subq    %r11, %rdx
    subsd   (%rdx), %xmm0         /* u[c-ny*nz] */
.Lcg_apply_no_im\@:
    leaq    1(%r8), %rdx
    cmpq    %r12, %rdx
    jge     .Lcg_apply_no_ip\@
    subsd   (%rsi,%r11), %xmm0    /* u[c+ny*nz] */
.Lcg_apply_no_ip\@:

    testq   %r9, %r9
    jz      .Lcg_apply_no_jm\@
    movq    %rsi, %rdx
    subq    %rcx, %rdx
    subsd   (%rdx), %xmm0         /* u[c-nz] */
.Lcg_apply_no_jm\@:
    leaq    1(%r9), %rdx
    cmpq    %r13, %rdx
    jge     .Lcg_apply_no_jp\@
    subsd   (%rsi,%rcx), %xmm0    /* u[c+nz] */
.Lcg_apply_no_jp\@:

    testq   %r10, %r10
    jz      .Lcg_apply_no_km\@
    subsd   -8(%rsi), %xmm0       /* u[c-1] */
.Lcg_apply_no_km\@:
    leaq    1(%r10), %rdx
    cmpq    %r14, %rdx
    jge     .Lcg_apply_no_kp\@
    subsd   8(%rsi), %xmm0        /* u[c+1] */
.Lcg_apply_no_kp\@:

    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi

    incq    %r10
    cmpq    %r14, %r10
    jl      .Lcg_apply_k\@
    incq    %r9
    cmpq    %r13, %r9
    jl      .Lcg_apply_j\@
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lcg_apply_i\@
    .endm

    .text
    .p2align 4
    .globl cg
    .type cg, @function
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $88, %rsp

    movq    %rdi, %r12            /* nx */
    movq    %rsi, %r13            /* ny */
    movq    %rdx, %r14            /* nz */
    movq    %rcx, %rbx            /* iters */
    movq    %r8, -48(%rbp)        /* b */
    movq    %r9, -56(%rbp)        /* x */

    movq    %r12, %r15
    imulq   %r13, %r15
    imulq   %r14, %r15            /* n = nx*ny*nz */

    movq    16(%rbp), %rax        /* work */
    movq    %rax, -64(%rbp)       /* r = work */
    leaq    (%rax,%r15,8), %rdx
    movq    %rdx, -72(%rbp)       /* p = work+n */
    leaq    (%rdx,%r15,8), %rcx
    movq    %rcx, -80(%rbp)       /* q = work+2*n */

    /* q = A*x */
    movq    -56(%rbp), %rsi
    movq    -80(%rbp), %rdi
    CG_APPLY

    /*
     * r[i] = b[i]-q[i], p[i] = r[i].
     * Accumulate rr = dot(r,r) in the same traversal.
     */
    movq    -48(%rbp), %rsi       /* b */
    movq    -80(%rbp), %r8        /* q */
    movq    -64(%rbp), %rdx       /* r */
    movq    -72(%rbp), %rdi       /* p */
    pxor    %xmm2, %xmm2
    xorl    %eax, %eax
.Lcg_init_loop:
    movsd   (%rsi,%rax,8), %xmm0
    subsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    movsd   %xmm0, (%rdi,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm2
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lcg_init_loop
    movsd   %xmm2, -104(%rbp)     /* rr */

    testq   %rbx, %rbx
    jle     .Lcg_done

.Lcg_iteration:
    /* q = A*p */
    movq    -72(%rbp), %rsi
    movq    -80(%rbp), %rdi
    CG_APPLY

    /* denominator = dot(p,q) */
    movq    -72(%rbp), %rsi
    movq    -80(%rbp), %rdi
    pxor    %xmm2, %xmm2
    xorl    %eax, %eax
.Lcg_dot_pq:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   (%rdi,%rax,8), %xmm0
    addsd   %xmm0, %xmm2
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lcg_dot_pq

    movsd   -104(%rbp), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, -112(%rbp)     /* alpha = rr/dot(p,q) */

    /* x[i] += alpha*p[i]; r[i] -= alpha*q[i] */
    movq    -56(%rbp), %r8        /* x */
    movq    -64(%rbp), %r9        /* r */
    movq    -72(%rbp), %r10       /* p */
    movq    -80(%rbp), %r11       /* q */
    movsd   -112(%rbp), %xmm2     /* alpha */
    xorl    %eax, %eax
.Lcg_update_xr:
    movsd   (%r10,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r8,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%rax,8)

    movsd   (%r11,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r9,%rax,8), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9,%rax,8)

    incq    %rax
    cmpq    %r15, %rax
    jl      .Lcg_update_xr

    /* rr_new = dot(r,r) */
    pxor    %xmm2, %xmm2
    xorl    %eax, %eax
.Lcg_dot_rr:
    movsd   (%r9,%rax,8), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm2
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lcg_dot_rr

    /* beta = rr_new/rr; rr = rr_new */
    movapd  %xmm2, %xmm0
    divsd   -104(%rbp), %xmm0
    movsd   %xmm0, -112(%rbp)     /* beta */
    movsd   %xmm2, -104(%rbp)     /* rr = rr_new */

    /* p[i] = r[i] + beta*p[i] */
    movq    -72(%rbp), %r10       /* p */
    movq    -64(%rbp), %r9        /* r */
    movsd   -112(%rbp), %xmm2     /* beta */
    xorl    %eax, %eax
.Lcg_update_p:
    movsd   (%r10,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r9,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lcg_update_p

    decq    %rbx
    jne     .Lcg_iteration

.Lcg_done:
    movsd   -104(%rbp), %xmm0
    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
