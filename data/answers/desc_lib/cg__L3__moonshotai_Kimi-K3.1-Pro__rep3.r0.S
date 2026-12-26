        .section .rodata
        .align 8
.LC_six:
        .double 6.0

        .text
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
        subq    $120, %rsp

        /* Save dimensions and pointers. */
        movq    %rdi, -48(%rbp)          /* nx */
        movq    %rsi, -56(%rbp)          /* ny */
        movq    %rdx, -64(%rbp)          /* nz */
        movq    %rcx, %rbx               /* iterations remaining */
        movq    %r8, %r12                /* b */
        movq    %r9, %r13                /* x */
        movq    16(%rbp), %r14           /* work, also used for p */

        /* plane = ny*nz, N = nx*ny*nz. */
        movq    %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, -72(%rbp)          /* plane stride in elements */
        imulq   %rdi, %rax
        movq    %rax, %r15               /* N */

        /* work = [ p(N), r(N), q(N) ], where q holds A*p or A*x. */
        leaq    (%r14,%r15,8), %rax
        movq    %rax, -88(%rbp)          /* r */
        leaq    (%rax,%r15,8), %rax
        movq    %rax, -96(%rbp)          /* q */

        /* Compute q = A*x. */
        movq    %r13, -144(%rbp)
        movq    %rax, -152(%rbp)
        movl    $0, -160(%rbp)
        jmp     .Lapply_A

.Linitial_residual:
        /* r = b-q, p = r, and rr = r.r. */
        pxor    %xmm2, %xmm2
        xorl    %ecx, %ecx
        movq    -88(%rbp), %r8
        movq    -96(%rbp), %r9
.Linitial_residual_loop:
        movsd   (%r12,%rcx,8), %xmm0
        subsd   (%r9,%rcx,8), %xmm0
        movsd   %xmm0, (%r8,%rcx,8)
        movsd   %xmm0, (%r14,%rcx,8)
        movapd  %xmm0, %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm2
        incq    %rcx
        cmpq    %r15, %rcx
        jl      .Linitial_residual_loop
        movsd   %xmm2, -104(%rbp)        /* current r.r */

        testq   %rbx, %rbx
        jz      .Lreturn_old

        /* An exactly zero initial residual is already converged. */
        movq    -104(%rbp), %rax
        testq   %rax, %rax
        jz      .Lreturn_old

.Lnext_iteration:
        /* Compute q = A*p. */
        movq    %r14, -144(%rbp)
        movq    -96(%rbp), %rax
        movq    %rax, -152(%rbp)
        movl    $1, -160(%rbp)
        jmp     .Lapply_A

.Lafter_iteration_A:
        /* denom = p.q. */
        pxor    %xmm2, %xmm2
        xorl    %ecx, %ecx
        movq    -96(%rbp), %r9
.Ldenominator_loop:
        movsd   (%r14,%rcx,8), %xmm0
        mulsd   (%r9,%rcx,8), %xmm0
        addsd   %xmm0, %xmm2
        incq    %rcx
        cmpq    %r15, %rcx
        jl      .Ldenominator_loop
        movsd   %xmm2, -120(%rbp)

        /* alpha = old_rr / denom. */
        movsd   -104(%rbp), %xmm0
        divsd   -120(%rbp), %xmm0
        movsd   %xmm0, -112(%rbp)

        /* x += alpha*p, r -= alpha*q, and form the new r.r. */
        pxor    %xmm2, %xmm2
        xorl    %ecx, %ecx
        movq    -88(%rbp), %r8
        movq    -96(%rbp), %r9
.Lupdate_x_r_loop:
        movsd   (%r13,%rcx,8), %xmm0
        movsd   (%r14,%rcx,8), %xmm1
        mulsd   -112(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r13,%rcx,8)

        movsd   (%r8,%rcx,8), %xmm0
        movsd   (%r9,%rcx,8), %xmm1
        mulsd   -112(%rbp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   %xmm0, (%r8,%rcx,8)

        movapd  %xmm0, %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm2

        incq    %rcx
        cmpq    %r15, %rcx
        jl      .Lupdate_x_r_loop
        movsd   %xmm2, -128(%rbp)        /* new r.r */

        decq    %rbx
        jz      .Lreturn_new

        /* Avoid a 0/0 beta if the residual became exactly zero. */
        movq    -128(%rbp), %rax
        testq   %rax, %rax
        jz      .Lreturn_new

        /* beta = new_rr/old_rr, then p = r + beta*p. */
        movsd   -128(%rbp), %xmm0
        divsd   -104(%rbp), %xmm0
        movsd   %xmm0, -120(%rbp)

        xorl    %ecx, %ecx
        movq    -88(%rbp), %r8
.Lupdate_p_loop:
        movsd   (%r8,%rcx,8), %xmm0
        movsd   (%r14,%rcx,8), %xmm1
        mulsd   -120(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r14,%rcx,8)
        incq    %rcx
        cmpq    %r15, %rcx
        jl      .Lupdate_p_loop

        movq    -128(%rbp), %rax
        movq    %rax, -104(%rbp)
        jmp     .Lnext_iteration

        /*
         * q = A*source.
         *
         * The source and destination line pointers advance contiguously
         * through the grid.  Each neighbor is accessed only when it lies
         * inside the grid, so no padding or out-of-bounds access is needed.
         */
.Lapply_A:
        movq    -144(%rbp), %r10         /* source line */
        movq    -152(%rbp), %r11         /* destination line */
        xorl    %r8d, %r8d               /* i */
.LA_i_loop:
        xorl    %r9d, %r9d               /* j */
.LA_j_loop:
        xorl    %eax, %eax               /* k */
.LA_k_loop:
        leaq    (%r10,%rax,8), %rdx       /* address of source(i,j,k) */
        movsd   (%rdx), %xmm0
        mulsd   .LC_six(%rip), %xmm0

        /* k-1 neighbor. */
        testq   %rax, %rax
        jz      .LA_no_k_minus
        movsd   -8(%rdx), %xmm1
        subsd   %xmm1, %xmm0
.LA_no_k_minus:

        /* k+1 neighbor. */
        movq    -64(%rbp), %rcx
        decq    %rcx
        cmpq    %rax, %rcx
        je      .LA_no_k_plus
        movsd   8(%rdx), %xmm1
        subsd   %xmm1, %xmm0
.LA_no_k_plus:

        /* i-1 neighbor. */
        testq   %r8, %r8
        jz      .LA_no_i_minus
        movq    -72(%rbp), %rcx
        shlq    $3, %rcx
        movq    %rdx, %rsi
        subq    %rcx, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
.LA_no_i_minus:

        /* i+1 neighbor. */
        movq    -48(%rbp), %rcx
        decq    %rcx
        cmpq    %r8, %rcx
        je      .LA_no_i_plus
        movq    -72(%rbp), %rcx
        shlq    $3, %rcx
        movq    %rdx, %rsi
        addq    %rcx, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
.LA_no_i_plus:

        /* j-1 neighbor. */
        testq   %r9, %r9
        jz      .LA_no_j_minus
        movq    -64(%rbp), %rcx
        shlq    $3, %rcx
        movq    %rdx, %rsi
        subq    %rcx, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
.LA_no_j_minus:

        /* j+1 neighbor. */
        movq    -56(%rbp), %rcx
        decq    %rcx
        cmpq    %r9, %rcx
        je      .LA_no_j_plus
        movq    -64(%rbp), %rcx
        shlq    $3, %rcx
        movq    %rdx, %rsi
        addq    %rcx, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
.LA_no_j_plus:

        movsd   %xmm0, (%r11,%rax,8)
        incq    %rax
        cmpq    -64(%rbp), %rax
        jl      .LA_k_loop

        /* Advance to the next (i,j) line. */
        movq    -64(%rbp), %rcx
        shlq    $3, %rcx
        addq    %rcx, %r10
        addq    %rcx, %r11

        incq    %r9
        cmpq    -56(%rbp), %r9
        jl      .LA_j_loop

        incq    %r8
        cmpq    -48(%rbp), %r8
        jl      .LA_i_loop

        cmpl    $0, -160(%rbp)
        jne     .Lafter_iteration_A
        jmp     .Linitial_residual

.Lreturn_new:
        movsd   -128(%rbp), %xmm0
        jmp     .Lepilogue
.Lreturn_old:
        movsd   -104(%rbp), %xmm0
.Lepilogue:
        addq    $120, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   cg, .-cg
        .section .note.GNU-stack,"",@progbits
