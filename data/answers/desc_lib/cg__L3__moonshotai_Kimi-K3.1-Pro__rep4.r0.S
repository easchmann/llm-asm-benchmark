    /*
     * APPLY_A computes *r11 = A(*r10), advancing both pointers by
     * 8*N bytes.  The grid dimensions and row strides are kept in the
     * callee-saved registers and stack slots set up by cg.
     *
     * Clobbers: rax, rcx, rdx, rdi, rsi, r10, r11, xmm0.
     */
    .macro APPLY_A
    xorl    %edi, %edi                  /* i */
.Lmv_i_loop\@:
    xorl    %esi, %esi                  /* j */
.Lmv_j_loop\@:
    xorl    %ecx, %ecx                  /* k */
.Lmv_k_loop\@:
    movsd   (%r10), %xmm0
    mulsd   .LC_six(%rip), %xmm0        /* 6*u(i,j,k) */

    /* k-1 neighbour. */
    testq   %rcx, %rcx
    jz      .Lmv_km_done\@
    subsd   -8(%r10), %xmm0
.Lmv_km_done\@:

    /* k+1 neighbour. */
    leaq    1(%rcx), %rax
    cmpq    %r14, %rax
    jge     .Lmv_kp_done\@
    subsd   8(%r10), %xmm0
.Lmv_kp_done\@:

    /* j-1 neighbour; one j step is nz doubles. */
    testq   %rsi, %rsi
    jz      .Lmv_jm_done\@
    movq    -104(%rbp), %rax
    movq    %r10, %rdx
    subq    %rax, %rdx
    subsd   (%rdx), %xmm0
.Lmv_jm_done\@:

    /* j+1 neighbour. */
    leaq    1(%rsi), %rax
    cmpq    %r13, %rax
    jge     .Lmv_jp_done\@
    movq    -104(%rbp), %rax
    subsd   (%r10,%rax), %xmm0
.Lmv_jp_done\@:

    /* i-1 neighbour; one i step is ny*nz doubles. */
    testq   %rdi, %rdi
    jz      .Lmv_im_done\@
    movq    -112(%rbp), %rax
    movq    %r10, %rdx
    subq    %rax, %rdx
    subsd   (%rdx), %xmm0
.Lmv_im_done\@:

    /* i+1 neighbour. */
    leaq    1(%rdi), %rax
    cmpq    %r12, %rax
    jge     .Lmv_ip_done\@
    movq    -112(%rbp), %rax
    subsd   (%r10,%rax), %xmm0
.Lmv_ip_done\@:

    movsd   %xmm0, (%r11)
    addq    $8, %r10
    addq    $8, %r11

    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lmv_k_loop\@

    incq    %rsi
    cmpq    %r13, %rsi
    jl      .Lmv_j_loop\@

    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Lmv_i_loop\@
    .endm


    .section .rodata
    .p2align 3
.LC_six:
    .double 6.0


    .text
    .p2align 4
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
    subq    $88, %rsp

    /* Persistent grid information. */
    movq    %rdi, %r12                  /* nx */
    movq    %rsi, %r13                  /* ny */
    movq    %rdx, %r14                  /* nz */
    movq    %rcx, -80(%rbp)             /* iterations remaining */
    movq    %r8, -48(%rbp)              /* b */
    movq    %r9, %rbx                   /* x */

    /* N = nx*ny*nz. */
    movq    %rdi, %rax
    imulq   %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, %r15

    /*
     * work layout, in doubles:
     *   r = work
     *   p = work + N
     *   q = work + 2*N, used for A*x or A*p
     */
    movq    16(%rbp), %rax              /* seventh argument: work */
    movq    %rax, -56(%rbp)             /* r */
    leaq    (%rax,%r15,8), %rdx
    movq    %rdx, -64(%rbp)             /* p */
    leaq    (%rdx,%r15,8), %rdx
    movq    %rdx, -72(%rbp)             /* q */

    /* Byte strides for neighbours in j and i. */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, -104(%rbp)            /* nz * sizeof(double) */

    movq    %r13, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    movq    %rax, -112(%rbp)            /* ny*nz*sizeof(double) */

    /* q = A*x. */
    movq    %rbx, %r10
    movq    -72(%rbp), %r11
    APPLY_A

    /*
     * Form r = b-q = b-A*x, p = r, and rr = r.r.
     * N is nonzero because all three dimensions are at least one.
     */
    movq    -48(%rbp), %r8              /* b */
    movq    -56(%rbp), %r9              /* r */
    movq    -64(%rbp), %r10             /* p */
    movq    -72(%rbp), %r11             /* q */
    xorpd   %xmm2, %xmm2                /* rr */
    xorl    %ecx, %ecx
.Linitial_residual:
    movsd   (%r8,%rcx,8), %xmm0
    subsd   (%r11,%rcx,8), %xmm0
    movsd   %xmm0, (%r9,%rcx,8)
    movsd   %xmm0, (%r10,%rcx,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm2
    incq    %rcx
    cmpq    %r15, %rcx
    jb      .Linitial_residual

    movsd   %xmm2, -88(%rbp)            /* current r.r */
    cmpq    $0, -80(%rbp)
    je      .Ldone

    /* An exactly zero residual needs no iterations. */
    movsd   -88(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Literation                 /* propagate unordered/NaN cases */
    je      .Ldone

    .p2align 4
.Literation:
    /* q = A*p. */
    movq    -64(%rbp), %r10
    movq    -72(%rbp), %r11
    APPLY_A

    /* xmm2 = p.q = p.(A*p). */
    movq    -64(%rbp), %r8              /* p */
    movq    -72(%rbp), %r9              /* q */
    xorpd   %xmm2, %xmm2
    xorl    %ecx, %ecx
.Ldenominator_dot:
    movsd   (%r8,%rcx,8), %xmm0
    mulsd   (%r9,%rcx,8), %xmm0
    addsd   %xmm0, %xmm2
    incq    %rcx
    cmpq    %r15, %rcx
    jb      .Ldenominator_dot

    /* alpha = old_rr / p.(A*p). */
    movsd   -88(%rbp), %xmm3
    divsd   %xmm2, %xmm3
    xorpd   %xmm2, %xmm2                /* accumulator for new r.r */

    /*
     * x += alpha*p
     * r -= alpha*q
     * xmm2 accumulates the squared norm of the new residual.
     */
    movq    -56(%rbp), %r10             /* r */
    xorl    %ecx, %ecx
.Lupdate_x_r:
    movsd   (%r8,%rcx,8), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   (%rbx,%rcx,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rcx,8)

    movsd   (%r9,%rcx,8), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   (%r10,%rcx,8), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rcx,8)

    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm2

    incq    %rcx
    cmpq    %r15, %rcx
    jb      .Lupdate_x_r

    /* beta = new_rr/old_rr, then save new_rr. */
    movapd  %xmm2, %xmm3
    divsd   -88(%rbp), %xmm3
    movsd   %xmm2, -88(%rbp)

    /* p = r + beta*p. */
    xorl    %ecx, %ecx
.Lupdate_direction:
    movsd   (%r8,%rcx,8), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   (%r10,%rcx,8), %xmm0
    movsd   %xmm0, (%r8,%rcx,8)
    incq    %rcx
    cmpq    %r15, %rcx
    jb      .Lupdate_direction

    subq    $1, -80(%rbp)
    jz      .Ldone

    /* Stop if the new residual is exactly zero. */
    movsd   -88(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Literation
    jne     .Literation

.Ldone:
    movsd   -88(%rbp), %xmm0             /* return final r.r */

    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   cg, .-cg

    .section .note.GNU-stack,"",@progbits
