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
   stack+8  = r (double*)
*/

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    /* Save arguments */
    movq    %rdi, -8(%rbp)     /* m */
    movq    %rsi, -16(%rbp)    /* n */
    movq    %rdx, -24(%rbp)    /* A */
    movq    %rcx, -32(%rbp)    /* s */
    movq    %r8,  -40(%rbp)    /* q */
    movq    %r9,  -48(%rbp)    /* p */
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)    /* r */

    /* 
       Compute q = A * p (n x m matrix times m vector -> n vector)
       q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
       We do this with double loop, using AVX for inner loop
    */
    movq    -16(%rbp), %r12    /* n */
    xorq    %r13, %r13         /* i = 0 */
.Lq_outer:
    movq    -8(%rbp), %r14     /* m */
    xorl    %eax, %eax         /* sum = 0 in xmm0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    movq    -24(%rbp), %rcx    /* A */
    imulq   %r14, %r13         /* i*m */
    leaq    (%rcx,%r13,8), %rcx /* A + i*m*8 */
    movq    -48(%rbp), %rdx    /* p */
    xorq    %r15, %r15         /* j = 0 */

.Lq_inner:
    movq    %r14, %rcx_save
    /* Process 4 elements at a time if possible */
    movq    %r14, %rax
    andq    $-4, %rax
    je      .Lq_remainder

    xorq    %r9, %r9           /* jj = 0 */
.Lq_vec:
    vmovupd (%rdx,%r9,8), %ymm1
    vmovupd (%rcx,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    addq    $4, %r9
    cmpq    %rax, %r9
    jb      .Lq_vec

    /* Reduce ymm0 to scalar */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovsd  %xmm0, %xmm0, %xmm0   /* lower 64 bits */
    vzeroupper

    movq    %rax, %r15
    /* Now r15 is multiple of 4, j index */

.Lq_remainder:
    movq    %r14, %rax
    subq    %r15, %rax          /* remainder count */
    xorq    %r9, %r9
.Lq_scalar:
    cmpq    %rax, %r9
    jge     .Lq_done_inner
    movq    (%rcx,%r15,8), %xmm2
    movq    (%rdx,%r15,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r15
    incq    %r9
    jmp     .Lq_scalar

.Lq_done_inner:
    /* store q[i] */
    movq    -40(%rbp), %rax
    movsd   %xmm0, (%rax,%r13,8)

    /* restore r13 to i */
    movq    -8(%rbp), %rax
    xorq    %rdx, %rdx
    divq    %rax                /* r13 already i*m, we need i = r13/m */
    movq    %rdx, %r13
    incq    %r13
    cmpq    %r12, %r13
    jb      .Lq_outer

    /* 
       Compute s = A^T * r (m vector)
       s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
       We'll do column-wise accumulation
    */
    movq    -8(%rbp), %r12      /* m */
    xorq    %r13, %r13          /* j = 0 */

.Ls_outer:
    vxorpd  %xmm0, %xmm0, %xmm0  /* sum = 0 */
    movq    -16(%rbp), %r14      /* n */
    movq    -24(%rbp), %rcx      /* A */
    movq    -56(%rbp), %rdx      /* r */
    xorq    %r15, %r15          /* i = 0 */

.Ls_inner:
    /* Process 4 rows at a time */
    movq    %r14, %rax
    andq    $-4, %rax
    je      .Ls_remainder

    xorq    %r9, %r9
.Ls_vec:
    /* load A[i*m + j] for i = r15+r9 .. r15+r9+3 */
    movq    %r13, %rbx          /* j */
    imulq   -8(%rbp), %r15      /* i*m (but we need original i) */
    addq    %r15, %r9           /* temporary */
    /* careful, better to compute addresses each time */
    /* simpler: use scalar for transpose version, since we don't have stride */
    /* We'll do scalar for now, or use gather? Not allowed AVX-512. Use scalar */
    jmp     .Ls_scalar

.Ls_remainder:
    movq    %r14, %rax
    xorq    %r9, %r9
.Ls_scalar:
    cmpq    %rax, %r9
    jge     .Ls_done
    /* compute A[i*m + j] */
    movq    %r15, %rbx          /* i */
    imulq   -8(%rbp), %rbx      /* i*m */
    addq    %r13, %rbx          /* i*m + j */
    movq    (%rcx,%rbx,8), %xmm1
    movq    (%rdx,%r15,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r15
    incq    %r9
    jmp     .Ls_scalar

.Ls_done:
    movq    -32(%rbp), %rax
    movsd   %xmm0, (%rax,%r13,8)
    incq    %r13
    cmpq    %r12, %r13
    jb      .Ls_outer

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size bicg, .-bicg

/* The above code is not correct because I mixed up registers. Let me rewrite properly */
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    movq    %rdi, -8(%rbp)     /* m */
    movq    %rsi, -16(%rbp)    /* n */
    movq    %rdx, -24(%rbp)    /* A */
    movq    %rcx, -32(%rbp)    /* s */
    movq    %r8,  -40(%rbp)    /* q */
    movq    %r9,  -48(%rbp)    /* p */
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)    /* r */

    /* q = A p */
    movq    -16(%rbp), %r12    /* n */
    xorq    %r13, %r13         /* i = 0 */
.Lq_out:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    -8(%rbp), %r14     /* m */
    movq    -24(%rbp), %rcx    /* A */
    imulq   %r14, %r13         /* i*m */
    leaq    (%rcx,%r13,8), %r15 /* row i */
    movq    -48(%rbp), %rdx    /* p */
    xorq    %rbx, %rbx         /* j = 0 */
.Lq_inn:
    /* process 4 at a time */
    movq    %r14, %rax
    andq    $-4, %rax
    je      .Lq_scalar_start
    xorq    %r9, %r9
.Lq_vec:
    vmovupd (%rdx,%r9,8), %ymm1
    vmovupd (%r15,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    addq    $4, %r9
    cmpq    %rax, %r9
    jb      .Lq_vec
    /* reduce */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vzeroupper
    movq    %rax, %rbx
.Lq_scalar_start:
    movq    %r14, %rax
    subq    %rbx, %rax
    movq    %rbx, %r9
.Lq_scal:
    cmpq    %rax, %r9
    jge     .Lq_done
    movq    (%r15,%r9,8), %xmm2
    movq    (%rdx,%r9,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    jmp     .Lq_scal
.Lq_done:
    movq    -40(%rbp), %rax
    movsd   %xmm0, (%rax,%r13,8)
    movq    -8(%rbp), %rax
    xorq    %rdx, %rdx
    divq    %rax                /* r13 / m -> rdx remainder = i */
    movq    %rdx, %r13
    incq    %r13
    cmpq    %r12, %r13
    jb      .Lq_out

    /* s = A^T r */
    movq    -8(%rbp), %r12      /* m */
    xorq    %r13, %r13          /* j = 0 */
.Ls_out:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    -16(%rbp), %r14     /* n */
    movq    -24(%rbp), %rcx    /* A */
    movq    -56(%rbp), %rdx    /* r */
    xorq    %rbx, %rbx         /* i = 0 */
.Ls_inn:
    /* compute A[i*m + j] */
    movq    %rbx, %rax
    imulq   -8(%rbp), %rax
    addq    %r13, %rax
    movq    (%rcx,%rax,8), %xmm1
    movq    (%rdx,%rbx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rbx
    cmpq    %r14, %rbx
    jb      .Ls_inn
    movq    -32(%rbp), %rax
    movsd   %xmm0, (%rax,%r13,8)
    incq    %r13
    cmpq    %r12, %r13
    jb      .Ls_out

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size bicg, .-bicg
