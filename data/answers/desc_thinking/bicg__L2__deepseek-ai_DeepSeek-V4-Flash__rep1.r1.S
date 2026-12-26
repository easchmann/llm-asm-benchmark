/* bicg.S - Compute s = A^T r and q = A p */
.globl bicg
.type bicg, @function

.text

/*
   Arguments:
   rdi = m
   rsi = n
   rdx = A (double*)
   rcx = s (double*)
   r8  = q (double*)
   r9  = p (double*)
   stack+8 = r (double*)
*/

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /* Save arguments */
    movq    %rdi, -8(%rbp)     /* m */
    movq    %rsi, -16(%rbp)    /* n */
    movq    %rdx, -24(%rbp)    /* A */
    movq    %rcx, -32(%rbp)    /* s */
    movq    %r8,  -40(%rbp)    /* q */
    movq    %r9,  -48(%rbp)    /* p */
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)    /* r */

    /* ========== Compute q = A * p ========== */
    movq    -16(%rbp), %r12    /* n */
    xorq    %r13, %r13         /* i = 0 */

.Lq_outer:
    vxorpd  %xmm0, %xmm0, %xmm0   /* sum = 0 */
    movq    -8(%rbp), %r14     /* m */
    movq    -24(%rbp), %rcx    /* A */
    imulq   %r14, %r13         /* i*m */
    leaq    (%rcx,%r13,8), %r15 /* row i of A */
    movq    -48(%rbp), %rdx    /* p */
    xorq    %rbx, %rbx         /* j = 0 */

    /* Vectorized inner loop (4 doubles at a time) */
    movq    %r14, %rax
    andq    $-4, %rax
    je      .Lq_scalar_start
    xorq    %r9, %r9
.Lq_vec:
    vmovupd (%rdx,%r9,8), %ymm1
    vmovupd (%r15,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %rax, %r9
    jb      .Lq_vec

    /* Reduce ymm0 to scalar in xmm0 */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vzeroupper
    movq    %rax, %rbx         /* j = vector_count */

.Lq_scalar_start:
    movq    %r14, %rax
    subq    %rbx, %rax         /* remaining elements */
    movq    %rbx, %r9
.Lq_scalar:
    cmpq    %rax, %r9
    jge     .Lq_done
    movq    (%r15,%r9,8), %xmm2
    movq    (%rdx,%r9,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    jmp     .Lq_scalar

.Lq_done:
    movq    -40(%rbp), %rax
    movsd   %xmm0, (%rax,%r13,8)   /* q[i] = sum */

    /* restore i = r13 / m */
    movq    -8(%rbp), %rax
    xorq    %rdx, %rdx
    divq    %rax
    movq    %rdx, %r13
    incq    %r13
    cmpq    %r12, %r13
    jb      .Lq_outer

    /* ========== Compute s = A^T * r ========== */
    movq    -8(%rbp), %r12      /* m */
    xorq    %r13, %r13          /* j = 0 */

.Ls_outer:
    vxorpd  %xmm0, %xmm0, %xmm0  /* sum = 0 */
    movq    -16(%rbp), %r14      /* n */
    movq    -24(%rbp), %rcx      /* A */
    movq    -56(%rbp), %rdx      /* r */
    xorq    %rbx, %rbx          /* i = 0 */

.Ls_inner:
    /* A[i*m + j] */
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    %r13, %rax
    movq    (%rcx,%rax,8), %xmm1
    movq    (%rdx,%rbx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rbx
    cmpq    %r14, %rbx
    jb      .Ls_inner

    movq    -32(%rbp), %rax
    movsd   %xmm0, (%rax,%r13,8)   /* s[j] = sum */
    incq    %r13
    cmpq    %r12, %r13
    jb      .Ls_outer

    /* Epilogue */
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size bicg, .-bicg
