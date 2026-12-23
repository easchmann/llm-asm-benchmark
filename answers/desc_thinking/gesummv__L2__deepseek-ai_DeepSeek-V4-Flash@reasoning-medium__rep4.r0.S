/* 
 * gesummv: y = alpha * A * x + beta * B * x
 * Uses AVX2 (256-bit) operations for the inner loops.
 * Handles arbitrary n (including tail cases).
 */
.section .text
.globl gesummv

gesummv:
    /* Prologue: save callee-saved registers */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved registers and XMMs */
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* A */
    movq %rdx, %r14          /* B */
    movq %rcx, %r15          /* tmp */
    movq %r8,  %rbx          /* x */
    movq %r9,  %rbp          /* y */
    vmovsd %xmm0, %xmm14     /* alpha */
    vmovsd %xmm1, %xmm15     /* beta */

    /* ================= Pass 1: tmp = A * x ================= */
    movq %r13, %rsi          /* row_ptr = A */
    xorl %r8d, %r8d          /* i = 0 */
.L_a_row:
    cmpq %r8, %r12
    jge .L_b_begin           /* if i >= n, go to pass 2 */

    movq %rsi, %rcx          /* A row start */
    movq %rbx, %rdx          /* x pointer */
    xorq %r9, %r9            /* j = 0 */
    vxorpd %ymm5, %ymm5, %ymm5  /* vector accumulator = 0 */
    movq %r12, %r10          /* n for bounds */

.L_a_vector:
    leaq 4(%r9), %rax
    cmpq %rax, %r10
    jl .L_a_vector_done
    vmovupd (%rcx,%r9,8), %ymm0   /* A[i][j..j+3] */
    vmovupd (%rdx,%r9,8), %ymm1   /* x[j..j+3] */
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm5, %ymm5
    addq $4, %r9
    jmp .L_a_vector

.L_a_vector_done:
    /* reduce vector accumulator to scalar in xmm0 */
    vextractf128 $1, %ymm5, %xmm0
    vaddpd %xmm0, %xmm5, %xmm5
    vmovhlps %xmm5, %xmm5, %xmm0
    vaddsd %xmm0, %xmm5, %xmm0

    /* tail loop for remaining columns */
.L_a_tail:
    cmpq %r9, %r10
    jle .L_a_store
    movsd (%rcx,%r9,8), %xmm1
    mulsd (%rdx,%r9,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    jmp .L_a_tail

.L_a_store:
    movsd %xmm0, (%r15,%r8,8)   /* tmp[i] = dot */

    /* advance row pointer */
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rsi
    incq %r8
    jmp .L_a_row

    /* ================= Pass 2: y = alpha*tmp + beta*B*x ================= */
.L_b_begin:
    movq %r14, %rsi          /* B row pointer */
    xorl %r8d, %r8d          /* i = 0 */

.L_b_row:
    cmpq %r8, %r12
    jge .L_done

    movq %rsi, %rcx          /* B row start */
    movq %rbx, %rdx          /* x pointer */
    xorq %r9, %r9            /* j = 0 */
    vxorpd %ymm5, %ymm5, %ymm5
    movq %r12, %r10

.L_b_vector:
    leaq 4(%r9), %rax
    cmpq %rax, %r10
    jl .L_b_vector_done
    vmovupd (%rcx,%r9,8), %ymm0
    vmovupd (%rdx,%r9,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm5, %ymm5
    addq $4, %r9
    jmp .L_b_vector

.L_b_vector_done:
    vextractf128 $1, %ymm5, %xmm0
    vaddpd %xmm0, %xmm5, %xmm5
    vmovhlps %xmm5, %xmm5, %xmm0
    vaddsd %xmm0, %xmm5, %xmm0

.L_b_tail:
    cmpq %r9, %r10
    jle .L_b_store
    movsd (%rcx,%r9,8), %xmm1
    mulsd (%rdx,%r9,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    jmp .L_b_tail

.L_b_store:
    /* y[i] = alpha * tmp[i] + beta * dot */
    movsd (%r15,%r8,8), %xmm1     /* tmp[i] */
    vmulsd %xmm14, %xmm1, %xmm2   /* alpha * tmp */
    vmulsd %xmm15, %xmm0, %xmm0   /* beta * dot */
    vaddsd %xmm2, %xmm0, %xmm0    /* y[i] */
    movsd %xmm0, (%rbp,%r8,8)     /* y[i] = ... */

    /* advance B row pointer */
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rsi
    incq %r8
    jmp .L_b_row

.L_done:
    vzeroupper
    /* Epilogue: restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
