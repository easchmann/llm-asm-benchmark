    .text

    /*
     * Apply A to the vector addressed by r10 and store the result at r11.
     *
     * r12 = total number of points
     * r13 = ny*nz
     * nx, ny, nz are stored at -48, -56, -64(%rbp), respectively.
     * Clobbers rax, rcx, rdx, r8, r9 and xmm0-xmm1.
     */
    .macro APPLY_A
    xorl    %eax, %eax              /* linear grid index */
    xorl    %r8d, %r8d              /* i */
.Lcg_i_loop\@:
    xorl    %r9d, %r9d              /* j */
.Lcg_j_loop\@:
    xorl    %ecx, %ecx              /* k */
.Lcg_k_loop\@:
    movsd   (%r10,%rax,8), %xmm0
    mulsd   .Lcg_six(%rip), %xmm0

    /* i-1 neighbour */
    testq   %r8, %r8
    je      .Lcg_no_im\@
    movq    %rax, %rdx
    subq    %r13, %rdx
    movsd   (%r10,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_im\@:

    /* i+1 neighbour */
    leaq    1(%r8), %rdx
    cmpq    -48(%rbp), %rdx
    jae     .Lcg_no_ip\@
    movq    %rax, %rdx
    addq    %r13, %rdx
    movsd   (%r10,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_ip\@:

    /* j-1 neighbour */
    testq   %r9, %r9
    je      .Lcg_no_jm\@
    movq    %rax, %rdx
    subq    -64(%rbp), %rdx
    movsd   (%r10,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_jm\@:

    /* j+1 neighbour */
    leaq    1(%r9), %rdx
    cmpq    -56(%rbp), %rdx
    jae     .Lcg_no_jp\@
    movq    %rax, %rdx
    addq    -64(%rbp), %rdx
    movsd   (%r10,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_jp\@:

    /* k-1 neighbour */
    testq   %rcx, %rcx
    je      .Lcg_no_km\@
    movq    %rax, %rdx
    decq    %rdx
    movsd   (%r10,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_km\@:

    /* k+1 neighbour */
    leaq    1(%rcx), %rdx
    cmpq    -64(%rbp), %rdx
    jae     .Lcg_no_kp\@
    movq    %rax, %rdx
    incq    %rdx
    movsd   (%r10,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_kp\@:

    movsd   %xmm0, (%r11,%rax,8)
    incq    %rax

    incq    %rcx
    cmpq    -64(%rbp), %rcx
    jb      .Lcg_k_loop\@

    incq    %r9
    cmpq    -56(%rbp), %r9
    jb      .Lcg_j_loop\@

    incq    %r8
    cmpq    -48(%rbp), %r8
    jb      .Lcg_i_loop\@
    .endm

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
    subq    $64, %rsp

    /* Save runtime dimensions and the iteration count. */
    movq    %rdi, -48(%rbp)         /* nx */
    movq    %rsi, -56(%rbp)         /* ny */
    movq    %rdx, -64(%rbp)         /* nz */
    movq    %rcx, -72(%rbp)         /* remaining iterations */

    movq    %r8, %r15               /* b */
    movq    %r9, %rbx               /* x */
    movq    16(%rbp), %r14          /* work; also the r vector */

    movq    %rsi, %r13
    imulq   %rdx, %r13              /* plane size = ny*nz */
    movq    %rdi, %r12
    imulq   %r13, %r12              /* N = nx*ny*nz */

    /* r <- A(x), using work[0..N) temporarily for A(x). */
    movq    %rbx, %r10
    movq    %r14, %r11
    APPLY_A

    /*
     * r <- b-r, p <- r, and rr <- r.r.
     * p occupies work[N..2N).
     */
    leaq    (%r14,%r12,8), %r9
    xorl    %eax, %eax
    pxor    %xmm15, %xmm15
.Lcg_initial_r:
    movsd   (%r15,%rax,8), %xmm0
    subsd   (%r14,%rax,8), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    movsd   %xmm0, (%r9,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm15
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lcg_initial_r

    cmpq    $0, -72(%rbp)
    je      .Lcg_return

    .p2align 4
.Lcg_iteration:
    /* q <- A(p), with p=work[N..2N), q=work[2N..3N). */
    leaq    (%r14,%r12,8), %r10
    leaq    (%r10,%r12,8), %r11
    APPLY_A

    /* Compute p.q. */
    leaq    (%r14,%r12,8), %r8
    leaq    (%r8,%r12,8), %r9
    xorl    %eax, %eax
    pxor    %xmm14, %xmm14
.Lcg_pq_loop:
    movsd   (%r8,%rax,8), %xmm0
    mulsd   (%r9,%rax,8), %xmm0
    addsd   %xmm0, %xmm14
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lcg_pq_loop

    /* xmm13 = alpha = rr/(p.q). */
    movapd  %xmm15, %xmm13
    divsd   %xmm14, %xmm13

    /*
     * x <- x + alpha*p
     * r <- r - alpha*q
     * xmm14 <- rr_new = r.r
     */
    xorl    %eax, %eax
    pxor    %xmm14, %xmm14
.Lcg_update_xr:
    movsd   (%r8,%rax,8), %xmm0
    mulsd   %xmm13, %xmm0
    addsd   (%rbx,%rax,8), %xmm0
    movsd   %xmm0, (%rbx,%rax,8)

    movsd   (%r9,%rax,8), %xmm1
    mulsd   %xmm13, %xmm1
    movsd   (%r14,%rax,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r14,%rax,8)

    movapd  %xmm2, %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm14

    incq    %rax
    cmpq    %r12, %rax
    jb      .Lcg_update_xr

    /* xmm13 = beta = rr_new/rr. */
    movapd  %xmm14, %xmm13
    divsd   %xmm15, %xmm13

    /* p <- r + beta*p. */
    leaq    (%r14,%r12,8), %r8
    xorl    %eax, %eax
.Lcg_update_p:
    movsd   (%r8,%rax,8), %xmm0
    mulsd   %xmm13, %xmm0
    addsd   (%r14,%rax,8), %xmm0
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lcg_update_p

    movapd  %xmm14, %xmm15          /* rr <- rr_new */
    subq    $1, -72(%rbp)
    jne     .Lcg_iteration

.Lcg_return:
    movapd  %xmm15, %xmm0

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   cg, .-cg

    .section .rodata
    .p2align 3
.Lcg_six:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
