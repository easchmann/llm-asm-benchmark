/* gesummv: y = alpha * A * x + beta * B * x
   rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
   xmm0 = alpha, xmm1 = beta
   Uses SSE2 only. */
    .text
    .globl gesummv
gesummv:
    pushq %rbx          /* callee-saved */
    movq %rcx, %rbx     /* save tmp base */
    movq %rdi, %r10     /* r10 = n */

    /* ---- tmp = A * x ---- */
    xorl %edi, %edi     /* i = 0 */
.Lloop_i:
    cmpq %r10, %rdi
    jge .Ldone_tmp

    /* dot product for row i */
    movq %r8, %rax      /* xp = x */
    movq %r10, %r11     /* j = n */
    xorpd %xmm2, %xmm2  /* acc = 0 */

    /* vector loop (2 at a time) */
    jmp .Ltest_vec
.Lvec:
    movupd (%rsi), %xmm3    /* A[i][j..j+1] */
    movupd (%rax), %xmm4    /* x[j..j+1] */
    mulpd %xmm4, %xmm3
    addpd %xmm3, %xmm2
    addq $16, %rsi
    addq $16, %rax
    subq $2, %r11
.Ltest_vec:
    cmpq $2, %r11
    jge .Lvec

    /* scalar tail */
    testq %r11, %r11
    jz .Lafter_vec
    movsd (%rsi), %xmm3
    movsd (%rax), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rsi
    addq $8, %rax
.Lafter_vec:
    /* reduce acc to scalar */
    movapd %xmm2, %xmm3
    unpckhpd %xmm2, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rcx)      /* tmp[i] = acc */
    addq $8, %rcx

    incq %rdi
    jmp .Lloop_i
.Ldone_tmp:

    /* ---- y = alpha * tmp + beta * (B * x) ---- */
    movq %rdx, %rsi         /* rsi = B row pointer */
    movq %rbx, %rcx         /* rcx = tmp pointer */
    xorl %edi, %edi         /* i = 0 */

.Lloop_i2:
    cmpq %r10, %rdi
    jge .Ldone

    /* dot product: B[i] * x */
    movq %r8, %rax
    movq %r10, %r11
    xorpd %xmm2, %xmm2      /* accb = 0 */

    jmp .Ltest_vec2
.Lvec2:
    movupd (%rsi), %xmm3    /* B[i][j..j+1] */
    movupd (%rax), %xmm4    /* x[j..j+1] */
    mulpd %xmm4, %xmm3
    addpd %xmm3, %xmm2
    addq $16, %rsi
    addq $16, %rax
    subq $2, %r11
.Ltest_vec2:
    cmpq $2, %r11
    jge .Lvec2

    testq %r11, %r11
    jz .Lafter_vec2
    movsd (%rsi), %xmm3
    movsd (%rax), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rsi
    addq $8, %rax
.Lafter_vec2:
    /* reduce to scalar sumB */
    movapd %xmm2, %xmm3
    unpckhpd %xmm2, %xmm3
    addsd %xmm3, %xmm2      /* sumB in xmm2[0] */

    /* load tmp[i] */
    movsd (%rcx), %xmm3

    /* y[i] = alpha * tmp[i] + beta * sumB */
    mulsd %xmm0, %xmm3      /* alpha * tmp */
    mulsd %xmm1, %xmm2      /* beta * sumB */
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9)

    /* advance pointers */
    addq $8, %rcx
    addq $8, %r9
    incq %rdi
    jmp .Lloop_i2
.Ldone:
    popq %rbx
    ret

    .section .note.GNU-stack,"",@progbits
