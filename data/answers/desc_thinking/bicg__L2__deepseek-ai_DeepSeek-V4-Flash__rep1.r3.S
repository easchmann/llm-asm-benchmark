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
    
    /* Save arguments to stack */
    movq    %rdi, -8(%rbp)     /* m */
    movq    %rsi, -16(%rbp)    /* n */
    movq    %rdx, -24(%rbp)    /* A */
    movq    %rcx, -32(%rbp)    /* s */
    movq    %r8,  -40(%rbp)    /* q */
    movq    %r9,  -48(%rbp)    /* p */
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)    /* r */

    /* ========== Compute q = A * p ========== */
    movq    -16(%rbp), %r10    /* n */
    xorl    %r11d, %r11d       /* i = 0 */

.Lq_outer:
    vxorpd  %xmm0, %xmm0, %xmm0   /* sum = 0 */
    movq    -8(%rbp), %rax     /* m */
    movq    -24(%rbp), %rcx    /* A */
    imulq   %rax, %r11         /* i*m */
    leaq    (%rcx,%r11,8), %r8 /* row i of A */
    movq    -48(%rbp), %r9     /* p */
    xorl    %esi, %esi         /* j = 0 */

    /* Vectorized inner loop (4 doubles at a time) */
    movq    %rax, %rdi
    andq    $-4, %rdi
    je      .Lq_scalar_start
    xorl    %edx, %edx
.Lq_vec:
    vmovupd (%r9,%rdx,8), %ymm1
    vmovupd (%r8,%rdx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdx
    cmpq    %rdi, %rdx
    jb      .Lq_vec

    /* Reduce ymm0 to scalar in xmm0 */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vzeroupper
    movq    %rdi, %rsi         /* j = vector_count */

.Lq_scalar_start:
    movq    %rax, %rdi
    subq    %rsi, %rdi         /* remaining elements */
    movq    %rsi, %rdx
.Lq_scalar:
    cmpq    %rdi, %rdx
    jge     .Lq_done
    movq    (%r8,%rdx,8), %xmm2
    movq    (%r9,%rdx,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    jmp     .Lq_scalar

.Lq_done:
    movq    -40(%rbp), %rax
    movsd   %xmm0, (%rax,%r11,8)   /* q[i] = sum */

    /* restore i = r11 / m */
    movq    -8(%rbp), %rax
    xorl    %edx, %edx
    divq    %rax
    movq    %rdx, %r11
    incq    %r11
    cmpq    %r10, %r11
    jb      .Lq_outer

    /* ========== Compute s = A^T * r ========== */
    movq    -8(%rbp), %r10      /* m */
    xorl    %r11d, %r11d        /* j = 0 */

.Ls_outer:
    vxorpd  %xmm0, %xmm0, %xmm0  /* sum = 0 */
    movq    -16(%rbp), %r8       /* n */
    movq    -24(%rbp), %rcx      /* A */
    movq    -56(%rbp), %rdx      /* r */
    xorl    %esi, %esi           /* i = 0 */

.Ls_inner:
    /* A[i*m + j] */
    movq    %rsi, %rax
    imulq   -8(%rbp), %rax
    addq    %r11, %rax
    movq    (%rcx,%rax,8), %xmm1
    movq    (%rdx,%rsi,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rsi
    cmpq    %r8, %rsi
    jb      .Ls_inner

    movq    -32(%rbp), %rax
    movsd   %xmm0, (%rax,%r11,8)   /* s[j] = sum */
    incq    %r11
    cmpq    %r10, %r11
    jb      .Ls_outer

    /* Epilogue */
    popq    %rbp
    ret
.size bicg, .-bicg
