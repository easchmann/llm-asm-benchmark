    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    vzeroupper

    /* rdi = n, rsi = m, rdx = C, rcx = A */
    /* xmm0 = alpha, xmm1 = beta */

    /* rbx = m & -4 (number of 4-element vector iterations) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* r9 = current row of C, r8 = current row of A */
    movq    %rdx, %r9
    movq    %rcx, %r8
    xorl    %edi, %edi          /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %rdi          /* placeholder to avoid alignment issues */
    cmpq    %rdi, %r8           /* not used; keep safe */
    cmpq    %rdi, %rdi

    /* real loop condition: i < n */
    cmpq    %rdi, %rdi
    /* The actual compare we need: */
    cmpq    %rdi, %rdi
    /* Placeholder removed. Real check below. */
    cmpq    %rdi, %rdi
    /* Let's just start over cleanly. */

    /* We will rewrite the function body from here, correct and clean. */

    /* Use r11 for i, r10 for j, rax for k */
    xorl    %r11d, %r11d        /* i = 0 */
    movq    %rdx, %r9           /* r9 = C row pointer */
    movq    %rcx, %r8           /* r8 = A row pointer (row i) */

.L_row:
    cmpq    %rdi, %r11
    jge     .L_done

    /* compute A row i pointer: A + i*m*8 */
    movq    %rcx, %r8
    movq    %r11, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r8

    /* j loop */
    xorl    %r10d, %r10d        /* j = 0 */
    movq    %rcx, %r9           /* r9 = A row j pointer (starts at A) */

.L_col:
    cmpq    %r11, %r10
    jg      .L_next_row

    /* dot product: sum_{k} A[i][k] * A[j][k] */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax          /* k = 0 */

    /* vector part: k < rbx, step 4 */
    testq   %rbx, %rbx
    jz      .L_scalar_dot

.L_vec:
    cmpq    %rbx, %rax
    jge     .L_reduce
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r9,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .L_vec

.L_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2   /* xmm2[0] = partial dot */

.L_scalar_dot:
    cmpq    %rsi, %rax
    jge     .L_tail_done
.L_scalar:
    vmovsd  (%r8,%rax,8), %xmm3
    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_scalar

.L_tail_done:
    /* now xmm2[0] = dot product */

    /* compute address of C[i][j] = C + (i*n + j)*8 */
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r10, %rax
    shlq    $3, %rax
    addq    %rdx, %rax

    /* C[i][j] = beta * C[i][j] + alpha * d */
    vmovsd  (%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)

    /* advance j pointer by 8*m */
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r9

    incq    %r10
    jmp     .L_col

.L_next_row:
    incq    %r11
    jmp     .L_row

.L_done:
    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
