    .text
    .globl atax
    .type atax, @function
atax:
    /* rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp */

    movq    %rdi, %r15          /* r15 = m (rows remaining) */
    movq    %rsi, %r14          /* r14 = n */
    movq    %rdx, %r13          /* r13 = A row pointer */
    movq    %rcx, %r12          /* r12 = x base */
    movq    %r8,  %r11          /* r11 = y base */
    movq    %r9,  %r10          /* r10 = tmp base (unused after init) */
    movq    %r9,  %rbx          /* rbx = moving tmp pointer */

    vpxor   %ymm0, %ymm0, %ymm0

    /* ---- zero y[0..n) ---- */
    testq   %r14, %r14
    jle     .L_y_done
    movq    %r11, %rdi
    xorl    %eax, %eax
    movq    %r14, %rcx
    rep     stosq
.L_y_done:

    testq   %r15, %r15
    jle     .L_done

.L_row_loop:
    /* ===== tmp[i] = dot(row_i, x) ===== */
    vxorpd  %ymm4, %ymm4, %ymm4
    movq    %r13, %rsi           /* A row cursor */
    movq    %r12, %rdi           /* x cursor */
    movq    %r14, %rdx           /* n */
    movq    %rdx, %rcx
    shrq    $2, %rcx             /* n/4 */
    jz      .L_i1_tail

.L_i1_vec:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .L_i1_vec

.L_i1_tail:
    movq    %rdx, %rcx
    andq    $3, %rcx
    jz      .L_i1_hsum

.L_i1_tail_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_i1_tail_loop

.L_i1_hsum:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4    /* xmm4[0] = sum */

    /* tmp[i] = xmm4[0]; rbx is &tmp[i] */
    vmovsd  %xmm4, (%rbx)

    /* broadcast scalar into ymm7 */
    vbroadcastsd (%rbx), %ymm7

    /* ===== y += A_i * tmp[i] ===== */
    movq    %r13, %rsi           /* A row cursor */
    movq    %r11, %rdi           /* y cursor */
    movq    %r14, %rdx
    movq    %rdx, %rcx
    shrq    $2, %rcx
    jz      .L_i2_tail

.L_i2_vec:
    vmovupd (%rsi), %ymm1        /* A row */
    vmovupd (%rdi), %ymm2        /* y */
    vmulpd  %ymm1, %ymm7, %ymm3  /* A * t */
    vaddpd  %ymm2, %ymm3, %ymm2  /* y + A*t */
    vmovupd %ymm2, (%rdi)        /* store back */
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .L_i2_vec

.L_i2_tail:
    movq    %rdx, %rcx
    andq    $3, %rcx
    jz      .L_row_next

.L_i2_tail_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm7, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_i2_tail_loop

.L_row_next:
    /* advance A row pointer by n*8, tmp pointer by 8 */
    leaq    (%r13, %r14, 8), %r13
    addq    $8, %rbx
    decq    %r15
    jnz     .L_row_loop

.L_done:
    vzeroupper
    ret

    .size atax, .-atax
