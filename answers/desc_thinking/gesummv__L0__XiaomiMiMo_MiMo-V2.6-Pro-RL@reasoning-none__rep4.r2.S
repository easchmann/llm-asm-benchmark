    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    /* System V AMD64 ABI:
       %rdi = n
       %xmm0 = alpha
       %xmm1 = beta
       %rsi = A
       %rdx = B
       %rcx = tmp
       %r8  = x
       %r9  = y
    */

    /* Save callee-saved registers we'll use */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* On entry rsp%16 == 8.  After 6 pushes: rsp%16 == 8.
       Subtract 24 to make rsp%16 == 0 (aligned) and give 24 bytes scratch. */
    sub $24, %rsp

    /* Save alpha and beta for later use */
    vmovsd %xmm0, (%rsp)        /* alpha */
    vmovsd %xmm1, 8(%rsp)       /* beta  */

    /* Move args into callee-saved registers */
    mov %rdi, %r15              /* r15 = n */
    mov %rsi, %r14              /* r14 = A */
    mov %rdx, %r13              /* r13 = B */
    mov %rcx, %r12              /* r12 = tmp (unused, but kept to match ABI use) */
    mov %r8,  %rbx              /* rbx = x */
    mov %r9,  %rbp              /* rbp = y */

    xor %r10, %r10              /* i = 0 */
.Louter:
    cmp %r15, %r10
    jge .Ldone

    /* Compute &A[i*n] and &B[i*n] */
    mov %r10, %rax
    imul %r15, %rax             /* rax = i*n */
    lea (%r14, %rax, 8), %rsi   /* rsi = &A[i*n] */
    lea (%r13, %rax, 8), %rdx   /* rdx = &B[i*n] */

    /* Initialize accumulators */
    vxorpd %xmm0, %xmm0, %xmm0  /* tmp_acc = 0 */
    vxorpd %xmm1, %xmm1, %xmm1  /* y_acc   = 0 */

    /* Inner loop setup */
    mov %r15, %rdi              /* rdi = n (j counter) */
    mov %rbx, %rcx              /* rcx = x pointer */
    mov %rsi, %r8               /* r8  = A row pointer */
    mov %rdx, %r9               /* r9  = B row pointer */

.Linner:
    test %rdi, %rdi
    jz .Linner_done

    vmovsd (%rcx), %xmm2        /* x[j] */
    vmovsd (%r8), %xmm3         /* A[i,j] */
    vmovsd (%r9), %xmm4         /* B[i,j] */

    /* tmp_acc += A[i,j] * x[j] */
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0

    /* y_acc += B[i,j] * x[j] */
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm1, %xmm4, %xmm1

    add $8, %rcx
    add $8, %r8
    add $8, %r9
    dec %rdi
    jnz .Linner

.Linner_done:
    /* y[i] = alpha * tmp_acc + beta * y_acc */
    vmulsd (%rsp), %xmm0, %xmm0  /* * alpha */
    vmulsd 8(%rsp), %xmm1, %xmm1 /* * beta  */
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp, %r10, 8) /* y[i] = result */

    inc %r10
    jmp .Louter

.Ldone:
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .section .note.GNU-stack, "", @progbits
