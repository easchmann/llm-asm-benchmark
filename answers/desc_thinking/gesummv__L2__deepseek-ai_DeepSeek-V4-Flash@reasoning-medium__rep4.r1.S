/* 
 * gesummv: y = alpha * A * x + beta * B * x
 *
 * Arguments:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = B
 *   rcx = tmp
 *   r8  = x
 *   r9  = y
 *
 * Uses AVX2 (256-bit) vectors for the inner loops, handles arbitrary n.
 */

.section .text
.globl gesummv

gesummv:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    /* Allocate 16 bytes for local copies of alpha and beta */
    subq $16, %rsp

    /* Store alpha and beta on the stack */
    movsd %xmm0, (%rsp)   /* alpha */
    movsd %xmm1, 8(%rsp)  /* beta */

    /* Save function arguments in callee-saved registers */
    movq %rdi, %r12       /* n */
    movq %rsi, %r13       /* A */
    movq %rdx, %r14       /* B */
    movq %rcx, %r15       /* tmp */
    movq %r8,  %rbx       /* x */
    movq %r9,  %rbp       /* y */

    /* ================= Pass 1: tmp = A * x ================= */
    movq %r13, %rsi       /* row_ptr = A */
    xorl %r8d, %r8d       /* i = 0 */

.L_a_row:
    cmpq %r12, %r8
    jge .L_b_begin        /* if i >= n, go to pass 2 */

    movq %rsi, %rcx       /* a_row = row_ptr */
    movq %rbx, %rdx       /* x_vec = x */
    xorq %r9, %r9         /* j = 0 */
    vxorpd %ymm5, %ymm5, %ymm5   /* vector accumulator = 0 */
    movq %r12, %r10       /* n */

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
    /* Reduce ymm5 to a scalar in xmm0 */
    vextractf128 $1, %ymm5, %xmm0
    vaddpd %xmm0, %xmm5, %xmm5    /* [s0+s2, s1+s3] */
    vunpckhpd %xmm5, %xmm5, %xmm0 /* [high, high] */
    vaddsd %xmm0, %xmm5, %xmm0    /* total sum */

.L_a_tail:
    cmpq %r9, %r10
    jle .L_a_store
    movsd (%rcx,%r9,8), %xmm1
    mulsd (%rdx,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    incq %r9
    jmp .L_a_tail

.L_a_store:
    movsd %xmm0, (%r15,%r8,8)     /* tmp[i] = dot */

    /* advance row pointer by n * sizeof(double) */
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rsi
    incq %r8
    jmp .L_a_row

    /* ================= Pass 2: y = alpha*tmp + beta*B*x ================= */
.L_b_begin:
    movq %r14, %rsi       /* row_ptr = B */
    xorl %r8d, %r8d       /* i = 0 */

.L_b_row:
    cmpq %r12, %r8
    jge .L_done

    movq %rsi, %rcx       /* b_row = row_ptr */
    movq %rbx, %rdx       /* x_vec = x */
    xorq %r9, %r9         /* j = 0 */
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
    /* Reduce ymm5 to a scalar in xmm0 */
    vextractf128 $1, %ymm5, %xmm0
    vaddpd %xmm0, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm0
    vaddsd %xmm0, %xmm5, %xmm0

.L_b_tail:
    cmpq %r9, %r10
    jle .L_b_store
    movsd (%rcx,%r9,8), %xmm1
    mulsd (%rdx,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    incq %r9
    jmp .L_b_tail

.L_b_store:
    /* y[i] = alpha * tmp[i] + beta * dot */
    movsd (%rsp), %xmm1        /* alpha */
    movsd 8(%rsp), %xmm2       /* beta */
    movsd (%r15,%r8,8), %xmm3  /* tmp[i] */
    mulsd %xmm1, %xmm3         /* alpha * tmp[i] */
    mulsd %xmm2, %xmm0         /* beta * dot */
    addsd %xmm3, %xmm0         /* sum */
    movsd %xmm0, (%rbp,%r8,8)  /* y[i] = sum */

    /* advance B row pointer */
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rsi
    incq %r8
    jmp .L_b_row

.L_done:
    vzeroupper

    /* Restore stack and callee-saved registers */
    addq $16, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
