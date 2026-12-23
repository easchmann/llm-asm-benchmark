    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    vzeroupper

    /* rdi = n, rsi = m, rdx = C, rcx = A */
    /* xmm0 = alpha, xmm1 = beta */

    /* Save m and compute vector count (m & -4) */
    movq    %rsi, %rbx          /* rbx = m */
    movq    %rbx, %r9           /* r9 = m (for strides) */
    andq    $-4, %rbx           /* rbx = m & -4 (vector count) */

    /* Setup pointers */
    movq    %rcx, %r8           /* r8 = A (row i) */
    movq    %rdx, %r9           /* r9 = C (current row) */
    xorl    %edi, %edi          /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %rsi          /* i < n? */
    jle     .Ldone              /* if i >= n, done */

    /* For each i, reset j pointer to A */
    movq    %rcx, %r10          /* r10 = A (row j) */
    xorl    %r11d, %r11d        /* j = 0 */

.Lcol_loop:
    cmpq    %r11, %rdi          /* j <= i? */
    jl      .Lnext_row          /* if j > i, go to next row */

    /* Compute dot product d = sum_{k} A[i][k] * A[j][k] */
    vxorpd  %ymm2, %ymm2, %ymm2 /* accumulator = 0 */
    xorl    %eax, %eax          /* k = 0 */

    /* Vector part: k < rbx, step 4 */
    cmpq    $0, %rbx
    je      .Lscalar_dot        /* if rbx == 0, skip vector part */

.Lvector_dot:
    cmpq    %rbx, %rax
    jge     .Lreduce            /* if k >= rbx, done with vector part */

    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lvector_dot

.Lreduce:
    /* Reduce ymm2 to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2   /* xmm2[0] = dot product (vector part) */

.Lscalar_dot:
    /* Scalar tail: from rax to m */
    cmpq    %rsi, %rax
    jge     .Ltail_done

.Lscalar_tail:
    vmovsd  (%r8,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_tail

.Ltail_done:
    /* Now xmm2[0] = d (dot product) */
    /* Compute C[i][j] = beta * C[i][j] + alpha * d */
    movq    %r9, %rax           /* rax = C row pointer */
    movq    %r11, %rdx          /* save j */
    shlq    $3, %rdx
    addq    %rdx, %rax          /* rax = &C[i][j] */

    vmovsd  (%rax), %xmm3       /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3 /* beta * C[i][j] */
    vmulsd  %xmm0, %xmm2, %xmm2 /* alpha * d */
    vaddsd  %xmm2, %xmm3, %xmm3 /* result */
    vmovsd  %xmm3, (%rax)       /* store back */

    /* Advance j pointer: r10 += 8*m */
    movq    %rsi, %rdx
    shlq    $3, %rdx
    addq    %rdx, %r10

    incq    %r11
    jmp     .Lcol_loop

.Lnext_row:
    /* Advance C row pointer by 8*n */
    movq    %rdi, %rax          /* save i */
    movq    %rsi, %rdx          /* save m */
    movq    %rdi, %rsi          /* rsi = n for stride computation */
    shlq    $3, %rsi
    addq    %rsi, %r9           /* C row += 8*n */
    movq    %rdx, %rsi          /* restore m */

    /* Advance row i pointer by 8*m */
    shlq    $3, %rdx
    addq    %rdx, %r8           /* A row i += 8*m */

    incq    %rdi                /* i++ */
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
