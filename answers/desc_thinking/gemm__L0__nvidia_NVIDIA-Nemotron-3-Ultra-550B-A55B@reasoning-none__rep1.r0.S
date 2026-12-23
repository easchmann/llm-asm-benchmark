/*
 * General Matrix-Matrix Multiply (GEMM) kernel
 * C := beta * C + alpha * A * B
 * A: ni x nk (row-major)
 * B: nk x nj (row-major)
 * C: ni x nj (row-major)
 */
.section .text
.global gemm
.type gemm, @function

gemm:
    /* Register usage (System V AMD64 ABI):
     * RDI  = ni
     * RSI  = nj
     * RDX  = nk
     * RCX  = &alpha
     * R8   = &beta
     * R9   = C
     * [RSP+8]  = A (8 bytes above return address)
     * [RSP+16] = B (16 bytes above return address)
     * XMM0 = alpha, XMM1 = beta
     * R12 = nj (loop invariant)
     * R13 = nk (loop invariant)
     * R14 = C base pointer
     * R15 = A base pointer
     * RBX = B base pointer
     */

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp            /* frame pointer for debugging (optional) */

    /* Load scalar arguments */
    movsd   (%rcx), %xmm0         /* alpha */
    movsd   (%r8), %xmm1          /* beta  */

    /* Broadcast to YMM registers (AVX2) */
    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = [alpha, alpha, alpha, alpha] */
    vbroadcastsd  %xmm1, %ymm1    /* ymm1 = [beta,  beta,  beta,  beta]  */

    /* Save loop invariants in callee-saved registers */
    movq    %rsi, %r12            /* r12 = nj */
    movq    %rdx, %r13            /* r13 = nk */
    movq    %r9,  %r14            /* r14 = C base */
    movq    8(%rbp), %r15         /* r15 = A base (first stack arg) */
    movq    16(%rbp), %rbx        /* rbx = B base (second stack arg) */

    /* ------------------------------------------------------------
     * Outer loop over i (rows of A and C)
     * ---------------------------------------------------------- */
    xorq    %rax, %rax            /* i = 0 */
.L_outer_i:
    cmpq    %rdi, %rax
    jge     .L_done_i

    /* --------------------------------------------------------
     * Scale C[i,*] by beta  (vectorized, 4 doubles per iter)
     * ------------------------------------------------------ */
    leaq    (%r14,%rax,8), %rsi   /* rsi = &C[i*nj]  (since r14=C, rax=i) */
    /* rsi is byte address; need to multiply i by nj first */
    imulq   %r12, %rax            /* rax = i * nj (element index) */
    leaq    (%r14,%rax,8), %rsi   /* rsi = &C[i*nj] */
    movq    %rax, %r8             /* save i*nj in r8 for later */
    xorq    %rax, %rax            /* j = 0 */
.L_beta_vec:
    cmpq    %r12, %rax
    jge     .L_beta_scalar
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .L_beta_vec
.L_beta_scalar:
    cmpq    %r12, %rax
    jge     .L_beta_done
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    jmp     .L_beta_scalar
.L_beta_done:

    /* --------------------------------------------------------
     * Inner loops: k then j
     * ------------------------------------------------------ */
    xorq    %rcx, %rcx            /* k = 0 */
.L_loop_k:
    cmpq    %r13, %rcx
    jge     .L_done_k

    /* Load A[i,k] and broadcast */
    movq    %r8, %rax             /* rax = i*nj (reuse) */
    imulq   %r13, %rax            /* rax = i*nk */
    addq    %rcx, %rax            /* rax = i*nk + k */
    vmovsd  (%r15,%rax,8), %xmm3  /* A[i,k] */
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = [Aik, Aik, Aik, Aik] */
    vmulpd  %ymm0, %ymm3, %ymm3   /* ymm3 = alpha * Aik */

    /* Vectorized j-loop (4 doubles per iteration) */
    xorq    %rax, %rax            /* j = 0 */
    leaq    (%r14,%r8,8), %rsi    /* rsi = &C[i*nj] */
    leaq    (%rbx,%rcx,8), %rdx   /* rdx = &B[k*nj] (but need *nj) */
    imulq   %r12, %rcx            /* rcx = k*nj */
    leaq    (%rbx,%rcx,8), %rdx   /* rdx = &B[k*nj] */
    movq    %rcx, %r9             /* save k*nj */
.L_loop_j_vec:
    cmpq    %r12, %rax
    jge     .L_loop_j_scalar
    vmovupd (%rdx,%rax,8), %ymm4  /* B[k, j:j+3] */
    vfmadd231pd %ymm3, %ymm4, (%rsi,%rax,8)  /* C += alpha*Aik*B */
    addq    $4, %rax
    jmp     .L_loop_j_vec
.L_loop_j_scalar:
    cmpq    %r12, %rax
    jge     .L_done_j
    vmovsd  (%rdx,%rax,8), %xmm4
    vfmadd231sd %xmm3, %xmm4, (%rsi,%rax,8)
    incq    %rax
    jmp     .L_loop_j_scalar
.L_done_j:

    /* Restore k and increment */
    movq    %r9, %rcx             /* rcx = k */
    incq    %rcx
    jmp     .L_loop_k
.L_done_k:

    /* Next i */
    movq    %r8, %rax             /* rax = i*nj */
    xorq    %rdx, %rdx
    divq    %r12                  /* rax = i, rdx = 0 */
    incq    %rax
    jmp     .L_outer_i
.L_done_i:

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
