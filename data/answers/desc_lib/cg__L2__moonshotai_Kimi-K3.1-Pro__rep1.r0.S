    .section .rodata
    .p2align 3
.Lcg_six:
    .double 6.0

    .text
    .globl cg
    .type cg, @function

/*
 * Compute dst = A * src.
 *
 * Register use inside the macro:
 *   r8  = src                 r9  = dst
 *   r10 = i                   r11 = j
 *   rcx = k                   rdi = index of (i,j,0)
 *   rax = current flat index  rdx = temporary neighbor index
 *
 * r12, r13, r14 hold nx, ny, nz.  The i-plane stride is at -88(%rbp).
 */
    .macro APPLY src, dst
    movq    \src(%rbp), %r8
    movq    \dst(%rbp), %r9
    movsd   .Lcg_six(%rip), %xmm7
    xorl    %edi, %edi
    xorl    %r10d, %r10d
.Lcg_apply_i\@:
    xorl    %r11d, %r11d
.Lcg_apply_j\@:
    xorl    %ecx, %ecx
.Lcg_apply_k\@:
    leaq    (%rdi,%rcx), %rax
    movsd   (%r8,%rax,8), %xmm0
    mulsd   %xmm7, %xmm0

    testq   %r10, %r10
    jz      1f
    movq    %rax, %rdx
    subq    -88(%rbp), %rdx
    subsd   (%r8,%rdx,8), %xmm0
1:
    leaq    1(%r10), %rdx
    cmpq    %r12, %rdx
    jae     2f
    movq    %rax, %rdx
    addq    -88(%rbp), %rdx
    subsd   (%r8,%rdx,8), %xmm0
2:
    testq   %r11, %r11
    jz      3f
    movq    %rax, %rdx
    subq    %r14, %rdx
    subsd   (%r8,%rdx,8), %xmm0
3:
    leaq    1(%r11), %rdx
    cmpq    %r13, %rdx
    jae     4f
    movq    %rax, %rdx
    addq    %r14, %rdx
    subsd   (%r8,%rdx,8), %xmm0
4:
    testq   %rcx, %rcx
    jz      5f
    leaq    -1(%rax), %rdx
    subsd   (%r8,%rdx,8), %xmm0
5:
    leaq    1(%rcx), %rdx
    cmpq    %r14, %rdx
    jae     6f
    leaq    1(%rax), %rdx
    subsd   (%r8,%rdx,8), %xmm0
6:
    movsd   %xmm0, (%r9,%rax,8)

    incq    %rcx
    cmpq    %r14, %rcx
    jb      .Lcg_apply_k\@

    addq    %r14, %rdi
    incq    %r11
    cmpq    %r13, %r11
    jb      .Lcg_apply_j\@

    incq    %r10
    cmpq    %r12, %r10
    jb      .Lcg_apply_i\@
    .endm

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    /* Local storage, relative to rbp:
       -48: b, -56: x, -64: r, -72: p, -80: q=Ap,
       -88: i-plane stride, -96: current r^T r, -104: alpha. */
    movq    %rdi, %r12              /* nx */
    movq    %rsi, %r13              /* ny */
    movq    %rdx, %r14              /* nz */
    movq    %rcx, %r15              /* remaining iterations */
    movq    %r8, -48(%rbp)          /* b */
    movq    %r9, -56(%rbp)          /* x */

    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %rbx              /* rbx = N = nx*ny*nz */

    movq    16(%rbp), %rdx          /* seventh argument: work */
    movq    %rdx, -64(%rbp)         /* r = work */
    leaq    (%rdx,%rbx,8), %rcx
    movq    %rcx, -72(%rbp)         /* p = work + N */
    leaq    (%rcx,%rbx,8), %rcx
    movq    %rcx, -80(%rbp)         /* q = work + 2*N */

    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -88(%rbp)         /* ny*nz */

    /* q = A*x */
    APPLY   -56, -80

    /* r = b-q, p = r, and compute r^T r. */
    movq    -48(%rbp), %rsi
    movq    -64(%rbp), %r8
    movq    -72(%rbp), %r9
    movq    -80(%rbp), %r10
    xorl    %ecx, %ecx
    pxor    %xmm0, %xmm0
.Lcg_initial:
    movsd   (%rsi,%rcx,8), %xmm1
    subsd   (%r10,%rcx,8), %xmm1
    movsd   %xmm1, (%r8,%rcx,8)
    movsd   %xmm1, (%r9,%rcx,8)
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lcg_initial

    movsd   %xmm0, -96(%rbp)
    testq   %r15, %r15
    jz      .Lcg_done

.Lcg_iteration:
    /* q = A*p */
    APPLY   -72, -80

    /* Compute p^T q. */
    movq    -72(%rbp), %r8
    movq    -80(%rbp), %r9
    xorl    %ecx, %ecx
    pxor    %xmm0, %xmm0
.Lcg_denominator:
    movsd   (%r8,%rcx,8), %xmm1
    mulsd   (%r9,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lcg_denominator

    /* alpha = (r^T r)/(p^T A p) */
    movsd   -96(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -104(%rbp)

    /* x += alpha*p, r -= alpha*q, and form the new r^T r. */
    movq    -56(%rbp), %r8
    movq    -64(%rbp), %r9
    movq    -72(%rbp), %r10
    movq    -80(%rbp), %r11
    movsd   -104(%rbp), %xmm3
    xorl    %ecx, %ecx
    pxor    %xmm0, %xmm0
.Lcg_update:
    movsd   (%r8,%rcx,8), %xmm1
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r8,%rcx,8)

    movsd   (%r9,%rcx,8), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9,%rcx,8)

    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lcg_update

    /* beta = new_rho/old_rho, then p = r + beta*p. */
    movsd   -96(%rbp), %xmm4
    movsd   %xmm0, %xmm1
    divsd   %xmm4, %xmm1
    movsd   %xmm0, -96(%rbp)

    movq    -72(%rbp), %r8
    movq    -64(%rbp), %r9
    xorl    %ecx, %ecx
.Lcg_new_p:
    movsd   (%r9,%rcx,8), %xmm2
    movsd   (%r8,%rcx,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r8,%rcx,8)
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lcg_new_p

    decq    %r15
    jnz     .Lcg_iteration

.Lcg_done:
    movsd   -96(%rbp), %xmm0

    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
