.section .text
.align 16
.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* System V AMD64 ABI argument mapping:
     * %rdi = ni (long)
     * %rsi = nj (long)
     * %rdx = nk (long)
     * %rcx = nl (long)
     * %xmm0 = alpha (double)
     * %xmm1 = beta  (double)
     * Stack (relative to %rbp):
     *   16(%rbp) = tmp (double*)
     *   24(%rbp) = A   (const double*)
     *   32(%rbp) = B   (const double*)
     *   40(%rbp) = C   (const double*)
     *   48(%rbp) = D   (double*)
     */
    movq 16(%rbp), %r8    /* tmp */
    movq 24(%rbp), %r9    /* A */
    movq 32(%rbp), %r10   /* B */
    movq 40(%rbp), %r11   /* C */
    movq 48(%rbp), %r12   /* D */

    /* Broadcast alpha and beta to XMM registers for scalar use.
     * We keep them in %xmm5 (alpha) and %xmm6 (beta). */
    movapd %xmm0, %xmm5   /* alpha */
    movapd %xmm1, %xmm6   /* beta */

    /* Outer loop over i = 0 .. ni-1 */
    xorq %r13, %r13               /* %r13 = i */
.loop_i:
    cmpq %rdi, %r13
    jge .end_loop_i

    /* ---------------------------------------------------------------
     * Phase 1: compute tmp[i, j] = alpha * sum_k A[i, k] * B[k, j]
     * for all j = 0 .. nj-1.
     * --------------------------------------------------------------- */
    xorq %r14, %r14               /* %r14 = j */
.loop_j:
    cmpq %rsi, %r14
    jge .end_loop_j

    /* Scalar accumulator for dot product */
    xorpd %xmm0, %xmm0            /* %xmm0 = 0.0 */
    xorq %rax, %rax               /* %rax = k */

    /* Pre-compute i*nk once per (i,j) -- but we are inside j loop.
     * Since nk is constant, we can compute i*nk before the k loop. */
    movq %r13, %r15
    imulq %rdx, %r15              /* %r15 = i * nk */

.loop_k:
    cmpq %rdx, %rax
    jge .end_loop_k

    /* Load A[i*nk + k] */
    movsd (%r9, %r15, 8), %xmm1
    /* Load B[k*nj + j] */
    movq %rax, %rbx
    imulq %rsi, %rbx              /* k * nj */
    addq %r14, %rbx               /* k*nj + j */
    mulsd (%r10, %rbx, 8), %xmm1  /* A * B */
    addsd %xmm1, %xmm0            /* accumulate */

    incq %rax
    incq %r15                     /* advance i*nk + k */
    jmp .loop_k
.end_loop_k:

    /* Multiply by alpha */
    mulsd %xmm5, %xmm0

    /* Store tmp[i*nj + j] */
    movq %r13, %r15
    imulq %rsi, %r15              /* i * nj */
    addq %r14, %r15               /* i*nj + j */
    movsd %xmm0, (%r8, %r15, 8)

    incq %r14
    jmp .loop_j
.end_loop_j:

    /* ---------------------------------------------------------------
     * Phase 2: D[i, l] = beta * D[i, l] + sum_j tmp[i, j] * C[j, l]
     * for all l = 0 .. nl-1.
     * --------------------------------------------------------------- */
    xorq %r14, %r14               /* %r14 = l */
.loop_l:
    cmpq %rcx, %r14
    jge .end_loop_l

    /* Accumulator for dot product of tmp[i,:] and C[:,l] */
    xorpd %xmm0, %xmm0
    xorq %rax, %rax               /* %rax = j */

    /* Base index for tmp row i: i*nj */
    movq %r13, %r15
    imulq %rsi, %r15              /* %r15 = i * nj */

.loop_j2:
    cmpq %rsi, %rax
    jge .end_loop_j2

    /* Load tmp[i*nj + j] */
    movsd (%r8, %r15, 8), %xmm1
    incq %r15                     /* advance to next j in tmp row */

    /* Load C[j*nl + l] */
    movq %rax, %rbx
    imulq %rcx, %rbx              /* j * nl */
    addq %r14, %rbx               /* j*nl + l */
    mulsd (%r11, %rbx, 8), %xmm1  /* tmp * C */
    addsd %xmm1, %xmm0            /* accumulate */

    incq %rax
    jmp .loop_j2
.end_loop_j2:

    /* D[i*nl + l] = beta * D[i*nl + l] + accumulator */
    movq %r13, %r15
    imulq %rcx, %r15              /* i * nl */
    addq %r14, %r15               /* i*nl + l */
    movsd (%r12, %r15, 8), %xmm1  /* load D */
    mulsd %xmm6, %xmm1            /* beta * D */
    addsd %xmm0, %xmm1            /* + dot product */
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
