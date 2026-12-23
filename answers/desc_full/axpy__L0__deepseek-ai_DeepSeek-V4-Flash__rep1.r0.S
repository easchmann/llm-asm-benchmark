/* axpy: y[i] = a * x[i] + y[i] for i = 0..n-1 */
/* System V AMD64: n (rdi), a (xmm0), x (rsi), y (rdx) */
    .text
    .globl axpy
    .type axpy, @function
axpy:
    /* Broadcast scalar a into all lanes of xmm1 (double) */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1        /* xmm1 = [a, a] */
    movapd  %xmm1, %xmm2
    unpcklpd %xmm1, %xmm2        /* xmm2 = [a, a] */
    vbroadcastsd %xmm2, %ymm0    /* ymm0 = {a, a, a, a} */

    /* Main loop with 4 elements per iteration (AVX2) */
    xorq    %rax, %rax           /* i = 0 */
    movq    %rdi, %rcx
    shrq    $2, %rcx             /* vector_count = n / 4 */
    testq   %rcx, %rcx
    je      .L_tail              /* if less than 4 elements, skip */

.L_loop:
    vmovupd (%rsi,%rax,8), %ymm1   /* load 4 x[i] */
    vfmadd231pd %ymm0, %ymm1, (%rdx,%rax,8) /* y[i] = a*x[i] + y[i] */
    addq    $4, %rax
    decq    %rcx
    jne     .L_loop

.L_tail:
    /* Handle remaining n % 4 elements (0-3) scalar */
    movq    %rdi, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .L_done

    /* scalar loop for remaining elements */
    movq    %rax, %r8            /* i = vector_index */
    leaq    (%rsi,%r8,8), %r9    /* x + i*8 */
    leaq    (%rdx,%r8,8), %r10   /* y + i*8 */
    xorl    %r11d, %r11d         /* j = 0 */
.L_scalar_loop:
    movsd   (%r9,%r11,8), %xmm1
    mulsd   %xmm0, %xmm1         /* a*x[i] */
    addsd   (%r10,%r11,8), %xmm1 /* + y[i] */
    movsd   %xmm1, (%r10,%r11,8)
    incq    %r11
    cmpq    %rcx, %r11
    jne     .L_scalar_loop

.L_done:
    vzeroupper                   /* clear upper halves of YMM registers */
    ret
    .size axpy, .-axpy
