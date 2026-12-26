    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    vzeroupper

    /* rdi = n, rsi = m, rdx = C, rcx = A */
    /* xmm0 = alpha, xmm1 = beta */

    /* Save m and n for later; rbx = m & -4 (vector count) */
    movq    %rsi, %rbx
    andq    $-4, %rbx          /* rbx = m & -4 */

    /* Save original m for pointer strides */
    movq    %rsi, %r12         /* r12 = m */
    movq    %rdi, %r13         /* r13 = n */

    /* Set up row pointers */
    movq    %rdx, %r9          /* r9 = C (current row) */
    movq    %rcx, %r8          /* r8 = A (row i) */
    xorl    %edi, %edi         /* i = 0 */

.Lrow_loop:
    cmpq    %r13, %rdi         /* i < n ? */
    jge     .Ldone

    /* For each i, reset j pointer to A */
    movq    %rcx, %r10         /* r10 = A (row j) */
    xorl    %r11d, %r11d       /* j = 0 */

.Lcol_loop:
    cmpq    %r11, %rdi         /* j <= i ? */
    jl      .Lnext_row

    /* Compute dot product d = sum A[i][k] * A[j][k] */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax         /* k = 0 */

    /* Vector part: k < rbx, step 4 */
    testq   %rbx, %rbx
    jz      .Lscalar_dot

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
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2   /* xmm2[0] = partial dot */

.Lscalar_dot:
    cmpq    %r12, %rax
    jge     .Ltail_done
.Lscalar_tail:
    vmovsd  (%r8,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lscalar_tail

.Ltail_done:
    /* xmm2[0] = full dot product */
    /* C[i][j] = beta * C[i][j] + alpha * d */
    movq    %r9, %rax           /* C row pointer */
    movq    %r11, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax          /* &C[i][j] */

    vmovsd  (%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)

    /* Advance j pointer by 8*m */
    movq    %r12, %rdx
    shlq    $3, %rdx
    addq    %rdx, %r10
    incq    %r11
    jmp     .Lcol_loop

.Lnext_row:
    /* Advance C row by 8*n */
    movq    %r13, %rdx
    shlq    $3, %rdx
    addq    %rdx, %r9

    /* Advance A row i by 8*m */
    movq    %r12, %rdx
    shlq    $3, %rdx
    addq    %rdx, %r8

    incq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
