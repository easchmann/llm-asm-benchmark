    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %rbp

    /* Args: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B */
    movq    %rcx, %r14
    movq    %r8,  %r12
    movq    %r9,  %r13
    movq    %rdi, %r15
    movq    %rsi, %rcx
    movq    %rdx, %rbp

    vbroadcastsd  %xmm0, %ymm0
    vbroadcastsd  %xmm1, %ymm1

    testq   %r15, %r15
    je      .Ldone

    movq    %r15, %r15        /* r15 = ni-1 (0-indexed last row) */
    decq    %r15

.Louter:
    /* i = r15 */

    /* A_row = A + i*nk*8 */
    movq    %rbp, %rax
    imulq   %r15, %rax
    imulq   $8, %rax
    leaq    (%r12, %rax), %r11   /* r11 = &A[i][0] */

    /* C_row = C + i*nj*8 */
    movq    %rcx, %rax
    imulq   %r15, %rax
    imulq   $8, %rax
    leaq    (%r14, %rax), %rax   /* rax = &C[i][0] */

    /* Scale C[i] by beta */
    movq    %rcx, %r10           /* r10 = nj (temp copy) */
    movq    %rax, %rbx           /* rbx = C[i] ptr */

    movq    %r10, %r10
    shrq    $2, %r10             /* r10 = nj/4 */

    jz      .Lbeta_tail
.Lbeta_vec:
    vmovupd (%rbx), %ymm3
    vmulpd  %ymm1, %ymm3
    vmovupd %ymm3, (%rbx)
    addq    $32, %rbx
    decq    %r10
    jnz     .Lbeta_vec

.Lbeta_tail:
    andq    $3, %rcx, %r10       /* r10 = nj mod 4 */
    testq   %r10, %r10
    jz      .Lbeta_done

.Lbeta_scalar:
    movsd   (%rbx), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rbx)
    addq    $8, %rbx
    decq    %r10
    jnz     .Lbeta_scalar

.Lbeta_done:
    /* K loop */
    movq    $0, %rbx
    testq   %rbp, %rbp
    jz      .Lnext_i

.Lk_loop:
    /* B_row = B + k*nj*8 */
    movq    %rcx, %rax
    imulq   %rbx, %rax
    imulq   $8, %rax
    leaq    (%r13, %rax), %r10   /* r10 = &B[k][0] */

    /* a_scaled = alpha * A[i][k] */
    movsd   (%r11, %rbx, 8), %xmm2
    mulsd   %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* C_row ptr (recompute) */
    movq    %rcx, %rax
    imulq   %r15, %rax
    imulq   $8, %rax
    leaq    (%r14, %rax), %rax   /* rax = &C[i][0] */

    /* J loop */
    movq    %rcx, %r11           /* r11 = nj/4 */
    shrq    $2, %r11

    jz      .Lk_j_tail
.Lk_j_vec:
    vmovupd (%r10), %ymm3
    vmulpd  %ymm2, %ymm3
    vmovupd (%rax), %ymm4
    vaddpd  %ymm3, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %r10
    addq    $32, %rax
    decq    %r11
    jnz     .Lk_j_vec

.Lk_j_tail:
    andq    $3, %rcx, %r11       /* r11 = nj mod 4 */
    testq   %r11, %r11
    jz      .Lk_next_k

.Lk_j_scalar:
    movsd   (%r10), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rax), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rax)
    addq    $8, %r10
    addq    $8, %rax
    decq    %r11
    jnz     .Lk_j_scalar

.Lk_next_k:
    incq    %rbx
    cmpq    %rbp, %rbx
    jb      .Lk_loop

.Lnext_i:
    decq    %r15
    js      .Ldone
    jnz     .Louter

.Ldone:
    popq    %rbp
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
