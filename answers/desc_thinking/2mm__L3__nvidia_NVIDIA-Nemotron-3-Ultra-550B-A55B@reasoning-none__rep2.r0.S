.section .text
.balign 32
.globl mm2
.type mm2, @function
mm2:
    /* Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta, r8=tmp, r9=A, [rsp+8]=B, [rsp+16]=C, [rsp+24]=D */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $40, %rsp            /* align stack and spill space */

    /* Save arguments into callee-saved registers */
    movq %rdi, %rbp           /* ni */
    movq %rsi, %r12           /* nj */
    movq %rdx, %r13           /* nk */
    movq %rcx, %r14           /* nl */

    movq 48(%rsp), %rdi       /* B */
    movq 56(%rsp), %rsi       /* C */
    movq 64(%rsp), %rbx       /* D */

    movq %r8, %r8             /* tmp (already) */
    movq %r9, %r9             /* A (already) */

    /* Broadcast alpha to ymm4, beta to ymm5 */
    vbroadcastsd %xmm0, %ymm4
    vbroadcastsd %xmm1, %ymm5

    /* ================================
     * TMP = alpha * (A * B)
     * tmp is ni x nj, row-major
     * ================================
     */
    xorq %r15, %r15           /* i = 0 */
.L_i_loop:
    /* r15 = i */
    xorq %r10, %r10           /* j = 0 */
.L_j_loop:
    /* r10 = j */
    vxorpd %ymm0, %ymm0, %ymm0    /* acc0 = 0 */
    vxorpd %ymm1, %ymm1, %ymm1    /* acc1 = 0 */
    vxorpd %ymm2, %ymm2, %ymm2    /* acc2 = 0 */
    vxorpd %ymm3, %ymm3, %ymm3    /* acc3 = 0 */

    xorq %r11, %r11           /* k = 0 */
.L_k_loop:
    /* Load A[i, k] - broadcast to ymm6 */
    /* A + i*nk*8 + k*8 */
    movq %rbp, %rax
    imulq %r13, %rax          /* i * nk */
    addq %r11, %rax           /* + k */
    leaq (%r9,%rax,8), %rax   /* &A[i*nk + k] */
    vbroadcastsd (%rax), %ymm6

    /* Process 4 columns of B per iteration (B is nk x nj) */
    /* B + k*nj*8 + j*8 */
    movq %r13, %rax
    imulq %r12, %rax          /* k * nj */
    addq %r10, %rax           /* + j */
    leaq (%rdi,%rax,8), %rax  /* &B[k*nj + j] */

    vmovupd (%rax), %ymm7
    vfmadd231pd %ymm6, %ymm7, %ymm0

    vmovupd 32(%rax), %ymm7
    vfmadd231pd %ymm6, %ymm7, %ymm1

    vmovupd 64(%rax), %ymm7
    vfmadd231pd %ymm6, %ymm7, %ymm2

    vmovupd 96(%rax), %ymm7
    vfmadd231pd %ymm6, %ymm7, %ymm3

    incq %r11
    cmpq %r13, %r11
    jl .L_k_loop

    /* Horizontal sum of each ymm accumulator */
    /* acc0 */
    vextractf128 $1, %ymm0, %xmm6
    vaddpd %xmm6, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* acc1 */
    vextractf128 $1, %ymm1, %xmm6
    vaddpd %xmm6, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    /* acc2 */
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    /* acc3 */
    vextractf128 $1, %ymm3, %xmm6
    vaddpd %xmm6, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    /* Multiply by alpha */
    vmulsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm4, %xmm1, %xmm1
    vmulsd %xmm4, %xmm2, %xmm2
    vmulsd %xmm4, %xmm3, %xmm3

    /* Store to tmp[i*nj + j ... j+3] */
    movq %rbp, %rax
    imulq %r12, %rax          /* i * nj */
    addq %r10, %rax           /* + j */
    leaq (%r8,%rax,8), %rax
    vmovsd %xmm0, (%rax)
    vmovsd %xmm1, 8(%rax)
    vmovsd %xmm2, 16(%rax)
    vmovsd %xmm3, 24(%rax)

    addq $4, %r10
    cmpq %r12, %r10
    jl .L_j_loop

    /* Remainder columns for this row */
    cmpq %r12, %r10
    jge .L_i_next
.L_j_rem:
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %r11, %r11
.L_k_rem:
    movq %rbp, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%r9,%rax,8), %rax
    vmovsd (%rax), %xmm1

    movq %r13, %rax
    imulq %r12, %rax
    addq %r10, %rax
    leaq (%rdi,%rax,8), %rax
    vmovsd (%rax), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq %r11
    cmpq %r13, %r11
    jl .L_k_rem

    vmulsd %xmm4, %xmm0, %xmm0
    movq %rbp, %rax
    imulq %r12, %rax
    addq %r10, %rax
    leaq (%r8,%rax,8), %rax
    vmovsd %xmm0, (%rax)

    incq %r10
    cmpq %r12, %r10
    jl .L_j_rem

.L_i_next:
    incq %r15
    cmpq %rbp, %r15
    jl .L_i_loop

    /* ================================
     * D = beta * D + tmp * C
     * tmp is ni x nj, C is nj x nl, D is ni x nl
     * ================================
     */
    xorq %r15, %r15           /* i = 0 */
.L_i2_loop:
    xorq %r10, %r10           /* l = 0 */
.L_l_loop:
    /* D[i, l] *= beta */
    movq %rbp, %rax
    imulq %r14, %rax          /* i * nl */
    addq %r10, %rax           /* + l */
    leaq (%rbx,%rax,8), %rax  /* &D[i*nl + l] */
    vmovsd (%rax), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0

    vxorpd %xmm1, %xmm1, %xmm1    /* acc = 0 */
    xorq %r11, %r11           /* j = 0 */
.L_j2_loop:
    /* tmp[i, j] */
    movq %rbp, %rax
    imulq %r12, %rax          /* i * nj */
    addq %r11, %rax
    leaq (%r8,%rax,8), %rax
    vmovsd (%rax), %xmm2

    /* C[j, l] */
    movq %r12, %rax
    imulq %r14, %rax          /* j * nl */
    addq %r10, %rax
    leaq (%rsi,%rax,8), %rax
    vmovsd (%rax), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm1
    incq %r11
    cmpq %r12, %r11
    jl .L_j2_loop

    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)      /* store to D (rax still points to D[i*nl+l]) */

    incq %r10
    cmpq %r14, %r10
    jl .L_l_loop

    incq %r15
    cmpq %rbp, %r15
    jl .L_i2_loop

    addq $40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
