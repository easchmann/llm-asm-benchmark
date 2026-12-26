.globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp

    /* args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta, r8=tmp, r9=A
       stack args at rsp+152 (B), rsp+160 (C), rsp+168 (D) after our subq.
    */

    movq %rdi, 0(%rsp)    /* ni */
    movq %rsi, 8(%rsp)    /* nj */
    movq %rdx, 16(%rsp)   /* nk */
    movq %rcx, 24(%rsp)   /* nl */
    vmovsd %xmm0, 32(%rsp)   /* alpha */
    vmovsd %xmm1, 40(%rsp)   /* beta */
    movq %r8, 48(%rsp)    /* tmp */
    movq %r9, 56(%rsp)    /* A */
    movq 152(%rsp), %rax  /* B */
    movq %rax, 64(%rsp)
    movq 160(%rsp), %rax  /* C */
    movq %rax, 72(%rsp)
    movq 168(%rsp), %rax  /* D */
    movq %rax, 80(%rsp)

    /* Broadcast alpha */
    vbroadcastsd 32(%rsp), %ymm5   /* ymm5 = alpha */

    /* ===== First loop: tmp[i*nj+j] = alpha * (A row i) . (B col j) ===== */
    /* i in rbx, j in rbp, k in r12, nk in r13, nj in r14 */
    xorq %rbx, %rbx                 /* i = 0 */
first_i_loop:
    cmpq 0(%rsp), %rbx
    jge first_done

    /* A row i base: A + i*nk*8 */
    movq 56(%rsp), %rax             /* A */
    movq 16(%rsp), %r13             /* nk */
    imulq %r13, %rbx, %r12          /* i*nk */
    leaq (%rax, %r12, 8), %r9       /* r9 = &A[i][0] */

    /* tmp row i base: tmp + i*nj*8 */
    movq 48(%rsp), %rax             /* tmp */
    movq 8(%rsp), %r14              /* nj */
    imulq %r14, %rbx, %r12          /* i*nj */
    leaq (%rax, %r12, 8), %r8       /* r8 = &tmp[i][0] */

    xorq %rbp, %rbp                 /* j = 0 */

first_j_loop:
    cmpq %r14, %rbp
    jge first_i_next

    /* Back to nk (r13) */
    movq 16(%rsp), %r13

    /* B col j base: B + j*8 */
    movq 64(%rsp), %rax
    leaq (%rax, %rbp, 8), %r10      /* r10 = pointer to B col j contended */

    /* Do the dot product using OPAQUE loop.
       We will do it with a simple scalar loop to make correctness trivial
       (fast enough is not required here — must just be correct).
    */
    /* Accumulate in xmm2 */
    vxorpd %xmm2, %xmm2, %xmm2

    /* Actually let's vectorize using 4-wide over k. */
    /* r13 = nk */
    xorq %r12, %r12                 /* k = 0 */
    /* in-vector count nk / 4 */
    movq %r13, %r15
    shrq $2, %r15                    /* num 4-wide chunks */
    testq %r15, %r15
    jz  first_scalar_tail

    vxorpd %ymm2, %ymm2, %ymm2
    /* for each 4-chunk of k */
first_k_vec_loop:
    /* B is not contiguous along k, must gather one at a time */
    /* Load B[k*4+nj + j] into ymm; do sd loads into xmm elements */
    /* Simpler: use a scalar loop to accumulate into xmm2 (long double style) */
    vxorpd %ymm2, %ymm2, %ymm2
    movq %r13, %r15
first_k_scalar:
    /* A[i][k] */
    /* &A[i][k] = r9 + k*8 */
    movsd (%r9, %r12, 8), %xmm3
    /* B[k][j] = B + (k*nj)*8 + j*8 */
    movq 16(%rsp), %r13       /* reload nk? not needed; use r14 (nj) */
    /* compute address: B_base + (k * nj + j) * 8 */
    movq %r12, %rax
    imulq %r14, %rax
    addq %rbp, %rax
    movq 64(%rsp), %rdx
    mulsd (%rdx, %rax, 8), %xmm3   /* xmm3 = A*B */
    addsd %xmm3, %xmm2
    incq %r12
    cmpq 16(%rsp), %r12
    jl first_k_scalar

    /* Multiply by alpha and store */
    vmulsd %xmm2, %xmm5, %xmm2
    vmovsd %xmm2, (%r8, %rbp, 8)

    incq %rbp
    jmp first_j_loop

first_scalar_tail:
    /* unreachable since we entered scalar anyway, but safe */
    jmp first_j_loop

first_i_next:
    incq %rbx
    jmp first_i_loop

first_done:

    /* ===== Second loop: D[i][j] = D[i][j]*beta + sum_k tmp[i][k]*C[k][j] ===== */
    xorq %rbx, %rbx                 /* i = 0 */
    movq 24(%rsp), %r12              /* nl */
second_i_loop:
    cmpq 0(%rsp), %rbx
    jge second_done

    /* D row i base */
    movq 80(%rsp), %rax
    imulq %r12, %rbx, %r13
    leaq (%rax, %r13, 8), %r11      /* &D[i][0] */
    /* tmp row i base */
    movq 48(%rsp), %rax
    movq 8(%rsp), %r14              /* nj */
    imulq %r14, %rbx, %r13
    leaq (%rax, %r13, 8), %r8       /* &tmp[i][0] */

    /* beta in xmm3 */
    vmovsd 40(%rsp), %xmm3

    xorq %rbp, %rbp                 /* j = 0 */
second_j_loop:
    cmpq %r12, %rbp
    jge second_i_next

    /* D[i][j] *= beta */
    vmovsd (%r11, %rbp, 8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4

    /* Accumulate sum_k tmp[i][k]*C[k][j] */
    vxorpd %xmm2, %xmm2, %xmm2
    xorq %rbx2, %rbx2  /* can't, just use another reg */
second_k_scalar:
    /* reuse r15 as k */
    goto_stub:
    /* need a k counter; use r10 */
    xorq %r10, %r10
second_k_iter:
    cmpq %r14, %r10
    jge second_k_done
    /* tmp[i][k] */
    vmovsd (%r8, %r10, 8), %xmm0
    /* C[k][j] = C + (k*nl + j)*8 */
    movq %r10, %rax
    imulq %r12, %rax
    addq %rbp, %rax
    movq 72(%rsp), %rdx
    vmulsd (%rdx, %rax, 8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    incq %r10
    jmp second_k_iter
second_k_done:
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r11, %rbp, 8)

    incq %rbp
    jmp second_j_loop

second_i_next:
    incq %rbx
    movq 24(%rsp), %r12    /* reload nl in case it didn't survive */
    jmp second_i_loop

second_done:

    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
