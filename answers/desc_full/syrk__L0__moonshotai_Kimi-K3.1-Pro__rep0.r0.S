    .text
    .globl syrk
    .type syrk, @function
    .p2align 4
syrk:
    pushq %r12
    pushq %r13
    pushq %r14

    /* Arguments:
       rdi = n, rsi = m, rdx = C, rcx = A
       xmm0 = alpha, xmm1 = beta */

    cmpq $1, %rsi
    je .Lm_one

    /* Replicate alpha for the vector dot products. */
    vmovddup %xmm0, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7

    xorl %r8d, %r8d                 /* i = 0 */

.Lrow:
    /* r12 = &A[i*m], r14 = &C[i*n]. */
    movq %r8, %r12
    imulq %rsi, %r12
    leaq (%rcx,%r12,8), %r12

    movq %r8, %r14
    imulq %rdi, %r14
    leaq (%rdx,%r14,8), %r14

    movq %rcx, %r13                 /* r13 = &A[j*m], j = 0 */
    xorl %r9d, %r9d

.Lcolumn:
    movq %r12, %rax                 /* current A[i][k] */
    movq %r13, %r10                 /* current A[j][k] */
    movq %rsi, %r11                 /* remaining k count */

    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5

    cmpq $16, %r11
    jb .Ldot_after_16

    /* Sixteen k values per iteration, using four accumulators. */
    .p2align 4
.Ldot_16:
    vmovupd 0(%rax), %ymm6
    vmulpd %ymm7, %ymm6, %ymm6
    vmulpd 0(%r10), %ymm6, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    vmovupd 32(%rax), %ymm6
    vmulpd %ymm7, %ymm6, %ymm6
    vmulpd 32(%r10), %ymm6, %ymm6
    vaddpd %ymm6, %ymm3, %ymm3

    vmovupd 64(%rax), %ymm6
    vmulpd %ymm7, %ymm6, %ymm6
    vmulpd 64(%r10), %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4

    vmovupd 96(%rax), %ymm6
    vmulpd %ymm7, %ymm6, %ymm6
    vmulpd 96(%r10), %ymm6, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5

    addq $128, %rax
    addq $128, %r10
    subq $16, %r11
    cmpq $16, %r11
    jae .Ldot_16

.Ldot_after_16:
    cmpq $4, %r11
    jb .Ldot_reduce

    .p2align 4
.Ldot_4:
    vmovupd (%rax), %ymm6
    vmulpd %ymm7, %ymm6, %ymm6
    vmulpd (%r10), %ymm6, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    addq $32, %rax
    addq $32, %r10
    subq $4, %r11
    cmpq $4, %r11
    jae .Ldot_4

.Ldot_reduce:
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    testq %r11, %r11
    jz .Ldot_done

    /* Zero to three scalar k values remain. */
.Ldot_tail:
    vmovsd (%rax), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd (%r10), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    addq $8, %rax
    addq $8, %r10
    decq %r11
    jne .Ldot_tail

.Ldot_done:
    /* C[i*n+j] = beta*C[i*n+j] + dot. */
    vmovsd (%r14,%r9,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r14,%r9,8)

    movq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r13                 /* next A row */

    incq %r9
    cmpq %r8, %r9
    jle .Lcolumn                    /* j <= i */

    incq %r8
    cmpq %rdi, %r8
    jl .Lrow
    jmp .Lfinished

    /* For m == 1, A is a single column.  Update four adjacent
       lower-triangle C elements at a time. */
.Lm_one:
    vmovddup %xmm1, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7

    xorl %r8d, %r8d                 /* i = 0 */

.Lm1_row:
    movq %r8, %r14
    imulq %rdi, %r14
    leaq (%rdx,%r14,8), %r14        /* C row i */

    vmovsd (%rcx,%r8,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2      /* alpha * A[i] */
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    xorl %r9d, %r9d                 /* j = 0 */
    leaq 1(%r8), %r10               /* number of columns to update */

.Lm1_vector_test:
    movq %r10, %r11
    subq %r9, %r11
    cmpq $4, %r11
    jb .Lm1_tail_test

    vmovupd (%r14,%r9,8), %ymm3
    vmulpd %ymm7, %ymm3, %ymm3
    vmovupd (%rcx,%r9,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%r9,8)

    addq $4, %r9
    jmp .Lm1_vector_test

.Lm1_tail_test:
    cmpq %r10, %r9
    jae .Lm1_next_row

.Lm1_tail:
    vmovsd (%r14,%r9,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd (%rcx,%r9,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r14,%r9,8)

    incq %r9
    cmpq %r10, %r9
    jb .Lm1_tail

.Lm1_next_row:
    incq %r8
    cmpq %rdi, %r8
    jl .Lm1_row

.Lfinished:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
