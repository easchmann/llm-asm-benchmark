    .text
    .globl gemm
    .type gemm, @function

gemm:
    /* Arguments:
       rdi = ni
       rsi = nj
       rdx = nk
       xmm0 = alpha
       xmm1 = beta
       rcx = C
       r8  = A
       r9  = B
    */

    /* Save callee-saved registers we will clobber */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save alpha and beta to stack since we'll use xmm0/xmm1 for other purposes
       Actually, let's keep them in registers and be careful.
       We'll broadcast them into ymm0 and ymm1. */

    /* r15 = nk */
    movq    %rdx, %r15
    /* r14 = C base */
    movq    %rcx, %r14
    /* r13 = B base */
    movq    %r9, %r13
    /* r12 = A base */
    movq    %r8, %r12

    /* Broadcast alpha and beta */
    vbroadcastsd  %xmm0, %ymm0   /* ymm0 = alpha */
    vbroadcastsd  %xmm1, %ymm1   /* ymm1 = beta */

    /* Check if ni is 0 */
    testq   %rdi, %rdi
    je      .Ldone

    movq    %rdi, %r12           /* r12 = ni (we'll use r12 as i counter, but r12 is A base... let's use a different register) */
    /* Let's use r10 for i, r11 for j, rbx for k */
    /* But r12 is A base. Let's save A base somewhere else. */
    /* Let's restructure:
       r12 = A base
       r13 = B base
       r14 = C base
       r15 = nk
       rbx = k
       r11 = j
       r10 = i
    */
    
    movq    %rdi, %r10           /* i = 0 */

.Louter_loop:
    /* Calculate A row pointer: A + i * nk * 8 */
    movq    %r15, %rax
    imulq   %r10, %rax
    leaq    (%r12, %rax, 8), %rax  /* rax = &A[i][0] */

    /* Calculate C row pointer: C + i * nj * 8 */
    movq    %rsi, %rcx
    imulq   %r10, %rcx
    leaq    (%r14, %rcx, 8), %rcx  /* rcx = &C[i][0] */

    /* Scale C[i] by beta */
    movq    %rcx, %rbx           /* rbx = C row pointer */
    movq    %rsi, %r11           /* r11 = nj */
    movq    %r11, %r11
    shrq    $2, %r11             /* r11 = nj / 4 */

    jz      .Lbeta_tail

.Lbeta_vec_loop:
    vmovupd (%rbx), %ymm3
    vmulpd  %ymm3, %ymm1, %ymm3  /* ymm3 = C[j..j+3] * beta */
    vmovupd %ymm3, (%rbx)
    addq    $32, %rbx
    decq    %r11
    jnz     .Lbeta_vec_loop

.Lbeta_tail:
    movq    %rsi, %r11
    andq    $3, %r11             /* r11 = nj % 4 */
    testq   %r11, %r11
    jz      .Lbeta_done

.Lbeta_scalar_loop:
    movsd   (%rbx), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rbx)
    addq    $8, %rbx
    decq    %r11
    jnz     .Lbeta_scalar_loop

.Lbeta_done:
    /* K loop */
    testq   %r15, %r15
    jz      .Lnext_i

    movq    $0, %rbx             /* k = 0 */

.Lk_loop:
    /* Calculate B row pointer: B + k * nj * 8 */
    movq    %rsi, %rax
    imulq   %rbx, %rax
    leaq    (%r13, %rax, 8), %rax  /* rax = &B[k][0] */

    /* Load A[i][k] and scale by alpha */
    movsd   (%r12, %rbx, 8), %xmm2  /* A[i][k] */
    mulsd   %xmm0, %xmm2            /* A[i][k] * alpha */
    vbroadcastsd %xmm2, %ymm2       /* ymm2 = alpha * A[i][k] */

    /* C row pointer */
    movq    %rsi, %rcx
    imulq   %r10, %rcx
    leaq    (%r14, %rcx, 8), %rcx  /* rcx = &C[i][0] */

    /* J loop */
    movq    %rsi, %r11           /* r11 = nj */
    shrq    $2, %r11             /* r11 = nj / 4 */

    jz      .Lj_tail

.Lj_vec_loop:
    vmovupd (%rax), %ymm3        /* B[k][j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm3  /* B[k][j..j+3] * (alpha * A[i][k]) */
    vmovupd (%rcx), %ymm4        /* C[i][j..j+3] */
    vaddpd  %ymm4, %ymm3, %ymm4  /* C[i][j..j+3] += B[k][j..j+3] * (alpha * A[i][k]) */
    vmovupd %ymm4, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %r11
    jnz     .Lj_vec_loop

.Lj_tail:
    movq    %rsi, %r11
    andq    $3, %r11             /* r11 = nj % 4 */
    testq   %r11, %r11
    jz      .Lnext_k

.Lj_scalar_loop:
    movsd   (%rax), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rcx), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r11
    jnz     .Lj_scalar_loop

.Lnext_k:
    incq    %rbx
    cmpq    %r15, %rbx
    jb      .Lk_loop

.Lnext_i:
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
