    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Stack arguments after the six pushes. */
    movq 56(%rsp), %r15       /* w */
    movq 64(%rsp), %r14       /* x */
    movq 72(%rsp), %rbx       /* y */
    movq 80(%rsp), %rbp       /* z */

    movq %rdi, %r12           /* n */
    movq %rsi, %r13           /* A */

    movq %r12, %r10
    andq $-4, %r10            /* n rounded down to a multiple of four */
    movq %r12, %rsi
    shlq $3, %rsi             /* row size in bytes */

    /*
     * A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
     *
     * rdi = i, rax = current row, r11 = j.
     * alpha and beta remain unchanged in xmm0 and xmm1.
     */
    xorl %edi, %edi
    movq %r13, %rax
.Lstage1_row:
    vbroadcastsd (%rdx,%rdi,8), %ymm2
    vbroadcastsd (%r8,%rdi,8), %ymm3
    xorl %r11d, %r11d

.Lstage1_vector:
    cmpq %r10, %r11
    jae .Lstage1_scalar

    vmovupd (%rax,%r11,8), %ymm4
    vmovupd (%rcx,%r11,8), %ymm5
    vmovupd (%r9,%r11,8), %ymm6
    vmulpd %ymm5, %ymm2, %ymm5
    vmulpd %ymm6, %ymm3, %ymm6
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r11,8)

    addq $4, %r11
    jmp .Lstage1_vector

.Lstage1_scalar:
    cmpq %r12, %r11
    jae .Lstage1_next_row

    vmovsd (%rax,%r11,8), %xmm4
    vmovsd (%rcx,%r11,8), %xmm5
    vmovsd (%r9,%r11,8), %xmm6
    vmulsd %xmm5, %xmm2, %xmm5
    vmulsd %xmm6, %xmm3, %xmm6
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%rax,%r11,8)

    incq %r11
    jmp .Lstage1_scalar

.Lstage1_next_row:
    addq %rsi, %rax
    incq %rdi
    cmpq %r12, %rdi
    jb .Lstage1_row

    /*
     * x[i] += beta * A[j,i] * y[j]
     *
     * Iterate over j outside and i inside.  For each particular x[i],
     * contributions are still accumulated in increasing j order, while
     * both A and x are accessed contiguously.
     */
    vbroadcastsd %xmm1, %ymm14  /* beta */
    xorl %edi, %edi             /* j */
    movq %r13, %rax

.Lstage2_row:
    vbroadcastsd (%rbx,%rdi,8), %ymm3
    xorl %r11d, %r11d           /* i */

.Lstage2_vector:
    cmpq %r10, %r11
    jae .Lstage2_scalar

    vmovupd (%rax,%r11,8), %ymm4
    vmulpd %ymm14, %ymm4, %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%r14,%r11,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%r11,8)

    addq $4, %r11
    jmp .Lstage2_vector

.Lstage2_scalar:
    cmpq %r12, %r11
    jae .Lstage2_next_row

    vmovsd (%rax,%r11,8), %xmm4
    vmulsd %xmm14, %xmm4, %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vmovsd (%r14,%r11,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%r11,8)

    incq %r11
    jmp .Lstage2_scalar

.Lstage2_next_row:
    addq %rsi, %rax
    incq %rdi
    cmpq %r12, %rdi
    jb .Lstage2_row

    /* x[i] += z[i] */
    xorl %r11d, %r11d

.Lstage3_vector:
    cmpq %r10, %r11
    jae .Lstage3_scalar

    vmovupd (%r14,%r11,8), %ymm2
    vmovupd (%rbp,%r11,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r11,8)

    addq $4, %r11
    jmp .Lstage3_vector

.Lstage3_scalar:
    cmpq %r12, %r11
    jae .Lstage4_setup

    vmovsd (%r14,%r11,8), %xmm2
    vmovsd (%rbp,%r11,8), %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r14,%r11,8)

    incq %r11
    jmp .Lstage3_scalar

    /*
     * w[i] += alpha * A[i,j] * x[j]
     *
     * Four rows are processed together to provide independent accumulation
     * chains.  Within each row, terms are still added in increasing j order.
     */
.Lstage4_setup:
    movq %rsi, %r9
    shlq $2, %r9                /* byte stride for four rows */
    xorl %edi, %edi             /* i */
    movq %r13, %rax

.Lstage4_group_test:
    cmpq %r10, %rdi
    jae .Lstage4_tail_test

    leaq (%rax,%rsi), %rdx      /* row i + 1 */
    leaq (%rdx,%rsi), %rcx      /* row i + 2 */
    leaq (%rcx,%rsi), %r8       /* row i + 3 */

    vmovsd (%r15,%rdi,8), %xmm2
    vmovsd 8(%r15,%rdi,8), %xmm3
    vmovsd 16(%r15,%rdi,8), %xmm4
    vmovsd 24(%r15,%rdi,8), %xmm5

    xorl %r11d, %r11d           /* j */

.Lstage4_group_inner:
    vmovsd (%r14,%r11,8), %xmm6

    vmovsd (%rax,%r11,8), %xmm7
    vmulsd %xmm0, %xmm7, %xmm7
    vmulsd %xmm6, %xmm7, %xmm7
    vaddsd %xmm7, %xmm2, %xmm2

    vmovsd (%rdx,%r11,8), %xmm8
    vmulsd %xmm0, %xmm8, %xmm8
    vmulsd %xmm6, %xmm8, %xmm8
    vaddsd %xmm8, %xmm3, %xmm3

    vmovsd (%rcx,%r11,8), %xmm9
    vmulsd %xmm0, %xmm9, %xmm9
    vmulsd %xmm6, %xmm9, %xmm9
    vaddsd %xmm9, %xmm4, %xmm4

    vmovsd (%r8,%r11,8), %xmm10
    vmulsd %xmm0, %xmm10, %xmm10
    vmulsd %xmm6, %xmm10, %xmm10
    vaddsd %xmm10, %xmm5, %xmm5

    incq %r11
    cmpq %r12, %r11
    jb .Lstage4_group_inner

    vmovsd %xmm2, (%r15,%rdi,8)
    vmovsd %xmm3, 8(%r15,%rdi,8)
    vmovsd %xmm4, 16(%r15,%rdi,8)
    vmovsd %xmm5, 24(%r15,%rdi,8)

    addq $4, %rdi
    addq %r9, %rax
    jmp .Lstage4_group_test

.Lstage4_tail_test:
    cmpq %r12, %rdi
    jae .Lgemver_done

    vmovsd (%r15,%rdi,8), %xmm2
    xorl %r11d, %r11d

.Lstage4_one_inner:
    vmovsd (%rax,%r11,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd (%r14,%r11,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    incq %r11
    cmpq %r12, %r11
    jb .Lstage4_one_inner

    vmovsd %xmm2, (%r15,%rdi,8)
    addq %rsi, %rax
    incq %rdi
    jmp .Lstage4_tail_test

.Lgemver_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
