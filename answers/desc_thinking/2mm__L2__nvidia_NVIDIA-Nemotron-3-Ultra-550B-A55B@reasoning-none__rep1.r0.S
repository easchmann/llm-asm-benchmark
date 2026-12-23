.section .text
.align 16
.globl mm2
.type mm2, @function
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Register assignment:
     * %rdi = ni
     * %rsi = nj
     * %rdx = nk
     * %rcx = nl
     * %r8  = &alpha
     * %r9  = &beta
     * 16(%rbp) = tmp
     * 24(%rbp) = A
     * 32(%rbp) = B
     * 40(%rbp) = C
     * 48(%rbp) = D
     */
    movq 16(%rbp), %r8    /* tmp base */
    movq 24(%rbp), %r9    /* A base */
    movq 32(%rbp), %r10   /* B base */
    movq 40(%rbp), %r11   /* C base */
    movq 48(%rbp), %r12   /* D base */

    movsd (%r8), %xmm7    /* Wait, %r8 is tmp, alpha is in %r8 argument register */
    /* Fix: alpha is in %r8 (register), beta in %r9 (register) */
    movsd %r8, %xmm5      /* No, %r8 is pointer to alpha. System V: 5th arg in %r8, 6th in %r9 */
    /* Actually, the function signature: void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, ...)
     * So alpha is 5th argument (double), passed in %xmm0? No, integer/pointer args in registers, floating point in %xmm.
     * System V AMD64 ABI: floating point arguments in %xmm0-%xmm7.
     * But the first four arguments are integers (ni, nj, nk, nl) in %rdi, %rsi, %rdx, %rcx.
     * Then alpha (double) in %xmm0, beta (double) in %xmm1.
     * Then tmp, A, B, C, D (pointers) on stack.
     * So we must read alpha from %xmm0, beta from %xmm1.
     */
    /* Let's restart with correct ABI. */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

/* Correct implementation below */
.section .text
.align 16
.globl mm2
.type mm2, @function
mm2:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments per System V AMD64 ABI:
     * %rdi = ni (long)
     * %rsi = nj (long)
     * %rdx = nk (long)
     * %rcx = nl (long)
     * %xmm0 = alpha (double)
     * %xmm1 = beta (double)
     * Stack: tmp, A, B, C, D (pointers)
     */
    movq 16(%rbp), %r8    /* tmp */
    movq 24(%rbp), %r9    /* A */
    movq 32(%rbp), %r10   /* B */
    movq 40(%rbp), %r11   /* C */
    movq 48(%rbp), %r12   /* D */

    /* Broadcast alpha and beta to YMM for vector ops */
    vmovsd %xmm0, %xmm5
    vbroadcastsd %xmm5, %ymm5   /* ymm5 = alpha */
    vmovsd %xmm1, %xmm6
    vbroadcastsd %xmm6, %ymm6   /* ymm6 = beta */

    /* Outer loop over i (0..ni-1) */
    xorq %r13, %r13       /* i = 0 */
.loop_i:
    cmpq %rdi, %r13
    jge .end_loop_i

    /* Middle loop over j (0..nj-1) to compute tmp[i*nj + j] = alpha * sum_k A[i*nk+k] * B[k*nj+j] */
    xorq %r14, %r14       /* j = 0 */
.loop_j:
    cmpq %rsi, %r14
    jge .end_loop_j

    /* Compute dot product of A[i,:] and B[:,j] */
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator */
    xorq %rax, %rax       /* k = 0 */
    /* Precompute base indices */
    movq %r13, %r15
    imulq %rdx, %r15      /* i*nk */
    /* k loop */
.loop_k:
    cmpq %rdx, %rax
    jge .end_loop_k

    /* Load A[i*nk + k] */
    movsd (%r9, %r15, 8), %xmm1
    addq $1, %r15         /* increment for next k, but we need original for each k */
    /* Better: use %rax as k index */
    movq %rax, %r15
    addq %r13, %r15       /* Not correct. Let's do: A index = i*nk + k */
    /* We have i in %r13, nk in %rdx, k in %rax */
    movq %r13, %r15
    imulq %rdx, %r15      /* i*nk */
    addq %rax, %r15       /* i*nk + k */
    movsd (%r9, %r15, 8), %xmm1   /* A[i*nk+k] */

    /* Load B[k*nj + j] */
    movq %rax, %r15
    imulq %rsi, %r15      /* k*nj */
    addq %r14, %r15       /* k*nj + j */
    mulsd (%r10, %r15, 8), %xmm1  /* * B[k*nj+j] */

    addsd %xmm1, %xmm0
    incq %rax
    jmp .loop_k
.end_loop_k:
    /* Multiply by alpha */
    mulsd %xmm5, %xmm0
    /* Store to tmp[i*nj + j] */
    movq %r13, %r15
    imulq %rsi, %r15      /* i*nj */
    addq %r14, %r15       /* i*nj + j */
    movsd %xmm0, (%r8, %r15, 8)

    incq %r14
    jmp .loop_j
.end_loop_j:

    /* Now compute D[i,:] = beta*D[i,:] + tmp[i,:] * C
     * tmp[i,:] is row i of tmp (length nj)
     * C is nj x nl
     * D[i,:] length nl
     * We'll loop over l (0..nl-1) and compute dot product of tmp[i,:] and C[:,l]
     */
    xorq %r14, %r14       /* l = 0 */
.loop_l:
    cmpq %rcx, %r14
    jge .end_loop_l

    /* Compute dot product of tmp[i,:] and C[:,l] */
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator */
    xorq %rax, %rax       /* j = 0 */
    /* tmp[i*nj + j] base */
    movq %r13, %r15
    imulq %rsi, %r15      /* i*nj */
    /* C base for column l: C[j*nl + l] */
.loop_j2:
    cmpq %rsi, %rax
    jge .end_loop_j2

    /* Load tmp[i*nj + j] */
    movsd (%r8, %r15, 8), %xmm1
    incq %r15
    /* Load C[j*nl + l] */
    movq %rax, %r15
    imulq %rcx, %r15      /* j*nl */
    addq %r14, %r15       /* j*nl + l */
    mulsd (%r11, %r15, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .loop_j2
.end_loop_j2:
    /* Now D[i*nl + l] = beta * D[i*nl + l] + accumulator */
    movq %r13, %r15
    imulq %rcx, %r15      /* i*nl */
    addq %r14, %r15       /* i*nl + l */
    movsd (%r12, %r15, 8), %xmm1   /* D[i*nl+l] */
    mulsd %xmm6, %xmm1    /* beta * D */
    addsd %xmm0, %xmm1    /* + dot product */
    movsd %xmm1, (%r12, %r15, 8)  /* store back */

    incq %r14
    jmp .loop_l
.end_loop_l:

    incq %r13
    jmp .loop_i
.end_loop_i:

    /* Epilogue */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2

