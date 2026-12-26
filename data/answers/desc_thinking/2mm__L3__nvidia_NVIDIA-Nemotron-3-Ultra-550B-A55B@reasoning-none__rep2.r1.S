.section .text
.balign 32
.globl mm2
.type mm2, @function
mm2:
    /* System V ABI: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
     * r8=tmp, r9=A. Stack: 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D
     * Save callee-saved registers and stack arguments first.
     */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $40, %rsp            /* align stack to 16-byte boundary */

    /* Save stack arguments (B, C, D) to callee-saved registers */
    movq 64(%rsp), %rdi       /* B (64 = 6*8 pushed + 8 ret + 40 sub) */
    movq 72(%rsp), %rsi       /* C */
    movq 80(%rsp), %rbx       /* D */

    /* Save register arguments */
    movq %rdi, %rbp           /* ni -> rbp */
    movq %rsi, %r12           /* nj -> r12 */
    movq %rdx, %r13           /* nk -> r13 */
    movq %rcx, %r14           /* nl -> r14 */
    /* r8 = tmp (already), r9 = A (already) */

    /* Broadcast scalars to vector registers */
    vbroadcastsd %xmm0, %ymm4 /* alpha */
    vbroadcastsd %xmm1, %ymm5 /* beta */

    /* =========================================
     * Phase 1: tmp = alpha * (A * B)
     * tmp: ni x nj,  A: ni x nk,  B: nk x nj
     * =========================================
     */
    xorq %r15, %r15           /* i = 0 */
.L_i_loop:
    xorq %r10, %r10           /* j = 0 */
.L_j_loop:
    /* Vector accumulators (4 per j-loop iteration) */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xorq %r11, %r11           /* k = 0 */
.L_k_loop:
    /* Load A[i, k] and broadcast to YMM */
    /* Address: A + (i * nk + k) * 8 */
    movq %rbp, %rax
    imulq %r13, %rax          /* i * nk */
    addq %r11, %rax           /* + k */
    leaq (%r9,%rax,8), %rax   /* &A[i*nk + k] */
    vbroadcastsd (%rax), %ymm6

    /* Load 4 doubles from B[k, j..j+3] */
    /* Address: B + (k * nj + j) * 8 */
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

    /* Horizontal sum of each YMM accumulator -> XMM scalar */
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

    /* Scale by alpha */
    vmulsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm4, %xmm1, %xmm1
    vmulsd %xmm4, %xmm2, %xmm2
    vmulsd %xmm4, %xmm3, %xmm3

    /* Store 4 results to tmp[i, j..j+3] */
    /* Address: tmp + (i * nj + j) * 8 */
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

    /* Remainder loop for nj % 4 != 0 */
    cmpq %r12, %r10
    jge .L_i_next
.L_j_rem:
    vxorpd %xmm0, %xmm0, %xmm0    /* scalar accumulator */
    xorq %r11, %r11
.L_k_rem:
    /* Load A[i, k] */
    movq %rbp, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%r9,%rax,8), %rax
    vmovsd (%rax), %xmm1

    /* Load B[k, j] */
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
    /* Store to tmp[i, j] */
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

    /* =========================================
     * Phase 2: D = beta * D + tmp * C
     * D: ni x nl, tmp: ni x nj, C: nj x nl
     * =========================================
     */
    xorq %r15, %r15           /* i = 0 */
.L_i2_loop:
    xorq %r10, %r10           /* l = 0 */
.L_l_loop:
    /* Load D[i, l] and scale by beta */
    movq %rbp, %rax
    imulq %r14, %rax          /* i * nl */
    addq %r10, %rax           /* + l */
    leaq (%rbx,%rax,8), %rax  /* &D[i*nl + l] */
    vmovsd (%rax), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0

    vxorpd %xmm1, %xmm1, %xmm1    /* accumulator for tmp[i,:] * C[:,l] */
    xorq %r11, %r11           /* j = 0 */
.L_j2_loop:
    /* Load tmp[i, j] */
    movq %rbp, %rax
    imulq %r12, %rax          /* i * nj */
    addq %r11, %rax
    leaq (%r8,%rax,8), %rax
    vmovsd (%rax), %xmm2

    /* Load C[j, l] */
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
    vmovsd %xmm0, (%rax)      /* rax still holds &D[i*nl+l] */

    incq %r10
    cmpq %r14, %r10
    jl .L_l_loop

    incq %r15
    cmpq %rbp, %r15
    jl .L_i2_loop

    /* Epilogue */
    addq $40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
