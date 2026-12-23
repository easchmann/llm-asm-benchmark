    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Args: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B */
    movq    %r8,  %r12        /* A base */
    movq    %r9,  %r13        /* B base */
    movq    %rcx, %r14        /* C base */
    movq    %rsi, %rcx        /* nj */
    movq    %rdx, %r15        /* nk */

    vbroadcastsd  %xmm0, %ymm0   /* ymm0 = alpha broadcast */
    vbroadcastsd  %xmm1, %ymm1   /* ymm1 = beta broadcast */

    testq   %rdi, %rdi
    je      .Ldone

    movq    $0, %rax           /* i = 0 */

.Louter:
    /* A_row = A + i*nk*8 */
    movq    %r15, %r11
    imulq   %rax, %r11
    leaq    (%r12, %r11, 8), %r11   /* r11 = &A[i][0] */

    /* C_row = C + i*nj*8 */
    movq    %rcx, %r10
    imulq   %rax, %r10
    leaq    (%r14, %r10, 8), %r10   /* r10 = &C[i][0] */

    /* Scale C[i] by beta */
    movq    %r10, %rbx           /* rbx = C[i] ptr */

    movq    %rcx, %r11
    shrq    $2, %r11             /* r11 = nj/4 */

    jz      .Lbeta_tail
.Lbeta_vec:
    vmovupd (%rbx), %ymm3
    vmulpd  %ymm3, %ymm1, %ymm3
    vmovupd %ymm3, (%rbx)
    addq    $32, %rbx
    decq    %r11
    jnz     .Lbeta_vec

.Lbeta_tail:
    movq    %rcx, %r11
    andq    $3, %r11             /* r11 = nj mod 4 */
    testq   %r11, %r11
    jz      .Lbeta_done

.Lbeta_scalar:
    movsd   (%rbx), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rbx)
    addq    $8, %rbx
    decq    %r11
    jnz     .Lbeta_scalar

.Lbeta_done:
    /* K loop */
    testq   %r15, %r15
    jz      .Lnext_i

    movq    $0, %rbx             /* k = 0 */

.Lk_loop:
    /* B_row = B + k*nj*8 */
    movq    %rcx, %r10
    imulq   %rbx, %r10
    leaq    (%r13, %r10, 8), %r10   /* r10 = &B[k][0] */

    /* a_scaled = alpha * A[i][k] */
    movsd   (%r11, %rbx, 8), %xmm2
    mulsd   %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* C_row ptr */
    movq    %rcx, %r10
    imulq   %rax, %r10
    leaq    (%r14, %r10, 8), %r10   /* r10 = &C[i][0] */

    /* J loop */
    movq    %rcx, %r11
    shrq    $2, %r11

    jz      .Lk_j_tail
.Lk_j_vec:
    vmovupd (%r10), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm3
    vmovupd (%rax), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %r10
    addq    $32, %rax
    decq    %r11
    jnz     .Lk_j_vec

.Lk_j_tail:
    movq    %rcx, %r11
    andq    $3, %r11             /* r11 = nj mod 4 */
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
    cmpq    %r15, %rbx
    jb      .Lk_loop

.Lnext_i:
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Louter

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
