    .equ CG_NX,     0
    .equ CG_NY,     8
    .equ CG_NZ,    16
    .equ CG_PLANE, 24
    .equ CG_ITERS, 32

/*
 * Apply the seven-point Laplacian.
 *
 *   src: source array register
 *   dst: destination array register
 *
 * Clobbers rax, rdi, rsi, rdx, rcx, r8-r11, xmm0 and xmm1.
 */
    .macro APPLY_A src, dst
    xorl    %r8d, %r8d                  /* i = 0 */
.Lcg_i\@:
    cmpq    CG_NX(%rsp), %r8
    jae     .Lcg_stencil_done\@
    xorl    %r9d, %r9d                  /* j = 0 */

.Lcg_j\@:
    cmpq    CG_NY(%rsp), %r9
    jae     .Lcg_next_i\@

    /* row index = (i * ny + j) * nz */
    movq    %r8, %rax
    imulq   CG_NY(%rsp), %rax
    addq    %r9, %rax
    imulq   CG_NZ(%rsp), %rax
    leaq    (%\src,%rax,8), %rdi
    leaq    (%\dst,%rax,8), %rsi

    movq    CG_NZ(%rsp), %rdx
    shlq    $3, %rdx                    /* bytes between j neighbors */
    movq    CG_PLANE(%rsp), %rcx
    shlq    $3, %rcx                    /* bytes between i neighbors */

    xorl    %r10d, %r10d                /* k = 0 */
.Lcg_k\@:
    cmpq    CG_NZ(%rsp), %r10
    jae     .Lcg_next_j\@

    leaq    (%rdi,%r10,8), %rax         /* &src[i,j,k] */
    movsd   (%rax), %xmm0
    mulsd   .Lcg_six(%rip), %xmm0

    /* Subtract src[i-1,j,k], if present. */
    testq   %r8, %r8
    je      .Lcg_no_im\@
    movq    %rax, %r11
    subq    %rcx, %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_im\@:

    /* Subtract src[i+1,j,k], if present. */
    leaq    1(%r8), %r11
    cmpq    CG_NX(%rsp), %r11
    jae     .Lcg_no_ip\@
    leaq    (%rax,%rcx), %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_ip\@:

    /* Subtract src[i,j-1,k], if present. */
    testq   %r9, %r9
    je      .Lcg_no_jm\@
    movq    %rax, %r11
    subq    %rdx, %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_jm\@:

    /* Subtract src[i,j+1,k], if present. */
    leaq    1(%r9), %r11
    cmpq    CG_NY(%rsp), %r11
    jae     .Lcg_no_jp\@
    leaq    (%rax,%rdx), %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_jp\@:

    /* Subtract src[i,j,k-1], if present. */
    testq   %r10, %r10
    je      .Lcg_no_km\@
    movsd   -8(%rax), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_km\@:

    /* Subtract src[i,j,k+1], if present. */
    leaq    1(%r10), %r11
    cmpq    CG_NZ(%rsp), %r11
    jae     .Lcg_no_kp\@
    movsd   8(%rax), %xmm1
    subsd   %xmm1, %xmm0
.Lcg_no_kp\@:

    movsd   %xmm0, (%rsi,%r10,8)
    incq    %r10
    jmp     .Lcg_k\@

.Lcg_next_j\@:
    incq    %r9
    jmp     .Lcg_j\@

.Lcg_next_i\@:
    incq    %r8
    jmp     .Lcg_i\@

.Lcg_stencil_done\@:
    .endm

    .text
    .globl  cg
    .type   cg, @function
cg:
    /* The seventh argument, work, is at 8(%rsp) on entry. */
    movq    8(%rsp), %rax

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    movq    %rdi, CG_NX(%rsp)
    movq    %rsi, CG_NY(%rsp)
    movq    %rdx, CG_NZ(%rsp)
    movq    %rcx, CG_ITERS(%rsp)

    movq    %r8, %r12                   /* r12 = b */
    movq    %r9, %r13                   /* r13 = x */

    movq    %rsi, %r11
    imulq   %rdx, %r11                  /* ny * nz */
    movq    %r11, CG_PLANE(%rsp)
    imulq   %rdi, %r11                  /* N = nx * ny * nz */
    movq    %r11, %rbp                  /* rbp = N */

    movq    %rax, %r14                  /* r14 = r = work */
    leaq    (%r14,%rbp,8), %r15         /* r15 = p = work + N */
    leaq    (%r15,%rbp,8), %rbx         /* rbx = q = work + 2*N */

    /* q = A*x */
    APPLY_A r13, rbx

    /* r = b - q, p = r, and rho = r' r. */
    xorl    %eax, %eax
    pxor    %xmm15, %xmm15
.Lcg_initial:
    cmpq    %rbp, %rax
    jae     .Lcg_initial_done

    movsd   (%r12,%rax,8), %xmm0
    subsd   (%rbx,%rax,8), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    movsd   %xmm0, (%r15,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm15

    incq    %rax
    jmp     .Lcg_initial

.Lcg_initial_done:
    cmpq    $0, CG_ITERS(%rsp)
    je      .Lcg_done

.Lcg_iteration:
    /* q = A*p */
    APPLY_A r15, rbx

    /* xmm14 = p' q = p' A p */
    xorl    %eax, %eax
    pxor    %xmm14, %xmm14
.Lcg_pap_loop:
    cmpq    %rbp, %rax
    jae     .Lcg_pap_done

    movsd   (%r15,%rax,8), %xmm0
    mulsd   (%rbx,%rax,8), %xmm0
    addsd   %xmm0, %xmm14

    incq    %rax
    jmp     .Lcg_pap_loop

.Lcg_pap_done:
    /* xmm13 = alpha = rho / (p' A p) */
    movapd  %xmm15, %xmm13
    divsd   %xmm14, %xmm13

    /*
     * x += alpha*p
     * r -= alpha*q
     * xmm14 = new_rho = r' r
     */
    xorl    %eax, %eax
    pxor    %xmm14, %xmm14
.Lcg_update_loop:
    cmpq    %rbp, %rax
    jae     .Lcg_update_done

    movsd   (%r15,%rax,8), %xmm0
    mulsd   %xmm13, %xmm0
    addsd   (%r13,%rax,8), %xmm0
    movsd   %xmm0, (%r13,%rax,8)

    movsd   (%r14,%rax,8), %xmm1
    movsd   (%rbx,%rax,8), %xmm2
    mulsd   %xmm13, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r14,%rax,8)

    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm14

    incq    %rax
    jmp     .Lcg_update_loop

.Lcg_update_done:
    /* xmm12 = beta = new_rho / old_rho */
    movapd  %xmm14, %xmm12
    divsd   %xmm15, %xmm12
    movapd  %xmm14, %xmm15              /* rho = new_rho */

    subq    $1, CG_ITERS(%rsp)
    je      .Lcg_done                   /* p is not needed after last step */

    /* p = r + beta*p */
    xorl    %eax, %eax
.Lcg_p_update:
    cmpq    %rbp, %rax
    jae     .Lcg_iteration

    movsd   (%r15,%rax,8), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   (%r14,%rax,8), %xmm0
    movsd   %xmm0, (%r15,%rax,8)

    incq    %rax
    jmp     .Lcg_p_update

.Lcg_done:
    movapd  %xmm15, %xmm0

    addq    $56, %rsp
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
