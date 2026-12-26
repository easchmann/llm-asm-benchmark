    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    vzeroupper

    /* rdi = n, rsi = m, rdx = C, rcx = A */
    /* xmm0 = alpha, xmm1 = beta */

    /* Save m in rbx and compute m & -4 (round down to multiple of 4) */
    movq    %rsi, %rbx          /* rbx = m */
    movq    %rbx, %r9           /* r9 = m (used for stride) */
    andq    $-4, %rbx           /* rbx = m & -4 (vector count) */

    /* Check if m < 4: skip vector dot products */
    cmpq    $4, %rsi
    jl      .Lscalar_only

    /* Setup row i pointer */
    movq    %rcx, %r8           /* r8 = A (row i) */
    movq    %rdx, %r9           /* r9 = C (row i start) */
    xorl    %edi, %edi          /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %rdi          /* dummy to keep align; actual comparison below */
    cmpq    %rdi, %rsi          /* compare i with n? Actually we compare i < n */
    jge     .Ldone              /* if i >= n, exit */

    /* For each i, reset j pointer to A */
    movq    %rcx, %r10          /* r10 = A (row j) */
    xorl    %r11d, %r11d        /* j = 0 */

.Lcol_loop:
    cmpq    %r11, %rdi          /* compare j <= i */
    jg      .Lnext_row          /* if j > i, go to next row */

    /* Compute dot product d = sum_{k} A[i][k] * A[j][k] */
    vxorpd  %ymm2, %ymm2, %ymm2 /* accumulator = 0 */
    xorl    %eax, %eax          /* k = 0 */

    /* Vector part: k < rbx, step 4 */
    cmpq    $0, %rbx
    je      .Lscalar_dot

.Lvector_dot:
    cmpq    %rbx, %rax
    jge     .Lreduce

    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lvector_dot

.Lreduce:
    /* Reduce ymm2 to scalar in xmm5 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2   /* xmm2[0] = dot product */

    /* Scalar tail: from rbx to m */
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
    /* Now ymm2[0] = d (dot product) */
    /* Compute C[i][j] = beta * C[i][j] + alpha * d */
    movq    %r9, %rax           /* rax = C row pointer */
    shlq    $3, %r11
    addq    %r11, %rax          /* rax = &C[i][j] */
    shrq    $3, %r11            /* restore j */

    vmovsd  (%rax), %xmm3       /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3 /* beta * C[i][j] */
    vmovsd  %xmm2, %xmm4, %xmm4 /* move d to xmm4 */
    vmulsd  %xmm0, %xmm4, %xmm4 /* alpha * d */
    vaddsd  %xmm4, %xmm3, %xmm3 /* result */
    vmovsd  %xmm3, (%rax)       /* store back */

    /* Advance j pointer: r10 += 8*m */
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r10

    incq    %r11
    jmp     .Lcol_loop

.Lnext_row:
    /* Advance C row pointer by 8*n */
    movq    %rdi, %rax          /* n */
    shlq    $3, %rax
    addq    %rax, %r9

    /* Advance row i pointer by 8*m */
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r8

    incq    %rdi
    jmp     .Lrow_loop

.Lscalar_only:
    /* m < 4: just scalar dot product */
    movq    %rcx, %r8
    movq    %rdx, %r9
    xorl    %edi, %edi

.Lscalar_row_loop:
    cmpq    %rdi, %rsi
    jge     .Ldone
    movq    %rcx, %r10
    xorl    %r11d, %r11d

.Lscalar_col_loop:
    cmpq    %r11, %rdi
    jg      .Lscalar_next_row

    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %eax, %eax
.Lscalar_dot_loop:
    cmpq    %rsi, %rax
    jge     .Lscalar_dot_done
    vmovsd  (%r8,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lscalar_dot_loop

.Lscalar_dot_done:
    movq    %r9, %rax
    shlq    $3, %r11
    addq    %r11, %rax
    shrq    $3, %r11
    vmovsd  (%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)

    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r10
    incq    %r11
    jmp     .Lscalar_col_loop

.Lscalar_next_row:
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r9
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r8
    incq    %rdi
    jmp     .Lscalar_row_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
