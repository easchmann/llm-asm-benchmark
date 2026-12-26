    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    vzeroupper

    /* Preserve alpha and beta in xmm0/xmm1 (they are caller-saved but unchanged) */
    /* Compute nj & -4 for vector upper bound */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* rdi = row counter (ni), rcx = C row, r8 = A row */
    movq    %rdi, %rdi          /* rdi holds ni */
    movq    %rcx, %rcx          /* rcx holds C */
    movq    %r8,  %r8           /* r8 holds A */

    /* Broadcast beta to ymm5 */
    vbroadcastsd %xmm1, %ymm5

.row_loop:
    /* Check if ni == 0 */
    testq   %rdi, %rdi
    jz      .done

    /* Step a: scale C row by beta */
    xorq    %rax, %rax          /* j = 0 */

    /* Vector part j < rbx step 4 */
    cmpq    %rbx, %rax
    jge     .scalar_beta_start
.vector_beta:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .vector_beta

.scalar_beta_start:
    cmpq    %rsi, %rax
    jge     .scalar_beta_done
.scalar_beta:
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .scalar_beta

.scalar_beta_done:

    /* Step b: for k = 0 .. nk-1 */
    xorq    %r11, %r11          /* k = 0 */
    movq    %r9, %r10           /* r10 = B */

.k_loop:
    cmpq    %rdx, %r11
    jge     .k_done

    /* s = alpha * A[i][k] */
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Vector part j < rbx step 4 */
    xorq    %rax, %rax
    cmpq    %rbx, %rax
    jge     .scalar_mul_start
.vector_mul:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .vector_mul

.scalar_mul_start:
    cmpq    %rsi, %rax
    jge     .scalar_mul_done
.scalar_mul:
    movsd   (%r10,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .scalar_mul

.scalar_mul_done:

    /* Advance B row by nj */
    imulq   $8, %rsi, %rax
    addq    %rax, %r10

    incq    %r11
    jmp     .k_loop

.k_done:

    /* Advance C row by 8*nj, A row by 8*nk */
    imulq   $8, %rsi, %rax
    addq    %rax, %rcx
    imulq   $8, %rdx, %rax
    addq    %rax, %r8

    decq    %rdi
    jmp     .row_loop

.done:
    vzeroupper
    popq    %rbx
    ret

    .size gemm, .-gemm
