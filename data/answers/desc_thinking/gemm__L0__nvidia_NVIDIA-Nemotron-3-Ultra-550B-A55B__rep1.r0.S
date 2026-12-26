.globl gemm
.type gemm, @function
gemm:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbx        /* ni */
    movq    %rsi, %rbp        /* nj */
    movq    %rdx, %r12        /* nk */
    movq    %rcx, %r13        /* C */
    movq    %r8,  %r14        /* A */
    movq    %r9,  %r15        /* B */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm0        /* ymm0 = alpha */
    vbroadcastsd  %xmm1, %ymm1        /* ymm1 = beta */

    /* Outer loop over i (rows of A and C) */
    xorq    %rdi, %rdi                /* i = 0 */
.L_i_loop:
    cmpq    %rbx, %rdi
    jge     .L_i_end

    /* Compute base address of C row i: C + i * nj * 8 */
    movq    %rdi, %rax
    imulq   %rbp, %rax                /* rax = i * nj */
    leaq    (%r13,%rax,8), %r8        /* r8 = &C[i*nj] */

    /* Compute base address of A row i: A + i * nk * 8 */
    movq    %rdi, %rax
    imulq   %r12, %rax                /* rax = i * nk */
    leaq    (%r14,%rax,8), %r9        /* r9 = &A[i*nk] */

    /* Scale C[i, :] by beta */
    xorq    %r10, %r10                /* j = 0 */
.L_scale_vec:
    leaq    4(%r10), %rax
    cmpq    %rbp, %rax
    jg      .L_scale_scalar

    vmovupd (%r8,%r10,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .L_scale_vec

.L_scale_scalar:
    cmpq    %rbp, %r10
    jge     .L_scale_done
    vmovsd  (%r8,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    jmp     .L_scale_scalar

.L_scale_done:

    /* Loop over k (columns of A / rows of B) */
    xorq    %r11, %r11                /* k = 0 */
.L_k_loop:
    cmpq    %r12, %r11
    jge     .L_k_end

    /* Load A[i, k] and compute alpha * A[i, k] */
    vmovsd  (%r9,%r11,8), %xmm2       /* xmm2 = A[i,k] */
    vmulsd  %xmm0, %xmm2, %xmm2       /* xmm2 = alpha * A[i,k] */
    vbroadcastsd %xmm2, %ymm2         /* ymm2 = [alpha*Aik, ...] */

    /* Compute base address of B row k: B + k * nj * 8 */
    movq    %r11, %rax
    imulq   %rbp, %rax                /* rax = k * nj */
    leaq    (%r15,%rax,8), %rcx       /* rcx = &B[k*nj] */

    /* Inner loop over j (columns of B and C) */
    xorq    %r10, %r10                /* j = 0 */
.L_j_vec:
    leaq    4(%r10), %rax
    cmpq    %rbp, %rax
    jg      .L_j_scalar

    vmovupd (%rcx,%r10,8), %ymm3      /* load B[k, j:j+4] */
    vmovupd (%r8,%r10,8), %ymm4       /* load C[i, j:j+4] */
    vfmadd231pd %ymm2, %ymm3, %ymm4   /* C = alpha*Aik*B + C */
    vmovupd %ymm4, (%r8,%r10,8)       /* store C */
    addq    $4, %r10
    jmp     .L_j_vec

.L_j_scalar:
    cmpq    %rbp, %r10
    jge     .L_j_done
    vmovsd  (%rcx,%r10,8), %xmm3      /* load B[k, j] */
    vmovsd  (%r8,%r10,8), %xmm4       /* load C[i, j] */
    vfmadd231sd %xmm2, %xmm3, %xmm4   /* C = alpha*Aik*B + C */
    vmovsd  %xmm4, (%r8,%r10,8)       /* store C */
    incq    %r10
    jmp     .L_j_scalar

.L_j_done:
    incq    %r11
    jmp     .L_k_loop

.L_k_end:
    incq    %rdi
    jmp     .L_i_loop

.L_i_end:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
