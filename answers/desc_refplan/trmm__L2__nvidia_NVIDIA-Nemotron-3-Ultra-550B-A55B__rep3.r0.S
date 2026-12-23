.section .text
.globl trmm
.type trmm, @function
trmm:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Arguments:
     *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
     */

    /* Compute strides: 8*m and 8*n */
    movq    %rdi, %r13          /* r13 = m */
    shlq    $3, %r13            /* r13 = 8*m (stride_A) */
    movq    %rsi, %r14          /* r14 = n */
    shlq    $3, %r14            /* r14 = 8*n (stride_B) */

    /* n_vec = n & -4 (largest multiple of 4 <= n) */
    movq    %rsi, %r12
    andq    $-4, %r12

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd  %xmm0, %ymm0

    /* Outer loop over i (rows of B) */
    xorq    %r9, %r9            /* i = 0 */
    movq    %rcx, %r8           /* r8 = pointer to row i of B */

.loop_i:
    cmpq    %rdi, %r9           /* i < m ? */
    jge     .end_i

    /* Initialize k = i+1 */
    movq    %r9, %r11
    incq    %r11                /* k = i+1 */

    /* row_k_ptr = row_i_ptr + stride_B */
    movq    %r8, %r10
    addq    %r14, %r10          /* r10 = B + (i+1)*stride_B */

    /* rax = A + 8*((i+1)*m + i) = A[k][i] for k=i+1 */
    movq    %r11, %rax
    imulq   %rdi, %rax          /* rax = (i+1)*m */
    shlq    $3, %rax            /* rax = 8*(i+1)*m */
    addq    %rdx, %rax          /* rax = A + 8*(i+1)*m */
    leaq    (%rax,%r9,8), %rax  /* rax = A + 8*((i+1)*m + i) */

    /* Loop over k from i+1 to m-1 */
.loop_k:
    cmpq    %rdi, %r11          /* k < m ? */
    jge     .end_k

    /* Broadcast A[k][i] to ymm2 */
    vbroadcastsd  (%rax), %ymm2

    /* Vectorized loop over j (4 doubles per iteration) */
    xorq    %rbx, %rbx          /* j = 0 */
.loop_j_vec:
    cmpq    %r12, %rbx          /* j < n_vec ? */
    jge     .end_j_vec

    vmovupd (%r8,%rbx,8), %ymm3         /* load B[i][j:j+3] */
    vmovupd (%r10,%rbx,8), %ymm4        /* load B[k][j:j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4         /* ymm4 *= A[k][i] */
    vaddpd  %ymm4, %ymm3, %ymm3         /* ymm3 += ymm4 */
    vmovupd %ymm3, (%r8,%rbx,8)         /* store B[i][j:j+3] */

    addq    $4, %rbx
    jmp     .loop_j_vec

.end_j_vec:
    /* Scalar tail for remaining columns */
    cmpq    %rsi, %rbx          /* j < n ? */
    jge     .end_j_scalar

.loop_j_scalar:
    movsd   (%r8,%rbx,8), %xmm3         /* load B[i][j] */
    movsd   (%r10,%rbx,8), %xmm4        /* load B[k][j] */
    mulsd   %xmm2, %xmm4                /* xmm4 *= A[k][i] (low lane of ymm2) */
    addsd   %xmm4, %xmm3                /* xmm3 += xmm4 */
    movsd   %xmm3, (%r8,%rbx,8)         /* store B[i][j] */
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .loop_j_scalar

.end_j_scalar:
    /* Next k */
    incq    %r11                /* k++ */
    addq    %r14, %r10          /* row_k_ptr += stride_B */
    addq    %r13, %rax          /* A_ptr += stride_A */
    jmp     .loop_k

.end_k:
    /* Scale row i by alpha */
    xorq    %rbx, %rbx          /* j = 0 */
.loop_scale_vec:
    cmpq    %r12, %rbx          /* j < n_vec ? */
    jge     .end_scale_vec

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3         /* ymm3 *= alpha */
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .loop_scale_vec

.end_scale_vec:
    cmpq    %rsi, %rbx          /* j < n ? */
    jge     .end_scale_scalar

.loop_scale_scalar:
    movsd   (%r8,%rbx,8), %xmm3
    mulsd   %xmm0, %xmm3                  /* xmm3 *= alpha (low lane of ymm0) */
    movsd   %xmm3, (%r8,%rbx,8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .loop_scale_scalar

.end_scale_scalar:
    /* Next i */
    incq    %r9                 /* i++ */
    addq    %r14, %r8           /* row_i_ptr += stride_B */
    jmp     .loop_i

.end_i:
    vzeroupper

    /* Restore callee-saved registers */
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
