.text
.globl trmm
.type trmm, @function
trmm:
    /* Callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Arguments:
       rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */

    /* Precompute strides */
    movq    %rdi, %r13            /* r13 = m */
    shlq    $3, %r13              /* r13 = stride_A = 8*m */
    movq    %rsi, %r14            /* r14 = n */
    shlq    $3, %r14              /* r14 = stride_B = 8*n */

    /* Vector loop limit: n & -4 */
    movq    %rsi, %r12
    andq    $-4, %r12             /* r12 = n_vec */

    /* Broadcast alpha to ymm0 (AVX2) */
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = [alpha, alpha, alpha, alpha] */

    xorq    %r9, %r9              /* r9 = i = 0 */

.L_loop_i:
    cmpq    %rdi, %r9
    jge     .L_end_i

    /* r8 = B + i * stride_B */
    movq    %r9, %r8
    imulq   %r14, %r8
    addq    %rcx, %r8

    /* r11 = k = i + 1 */
    movq    %r9, %r11
    incq    %r11

    /* rax = &A[(i+1)*m + i] = A + (i+1)*stride_A + i*8 */
    movq    %r9, %rax
    incq    %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    leaq    (%rax,%r9,8), %rax

    /* r10 = B + (i+1) * stride_B */
    movq    %r9, %r10
    incq    %r10
    imulq   %r14, %r10
    addq    %rcx, %r10

.L_loop_k:
    cmpq    %rdi, %r11
    jge     .L_end_k

    /* Broadcast A[k][i] to ymm2 (AVX2) */
    vbroadcastsd (%rax), %ymm2

    /* Vectorized j-loop */
    xorq    %rbx, %rbx
.L_loop_j_vec:
    cmpq    %r12, %rbx
    jge     .L_end_j_vec

    vmovupd (%r10,%rbx,8), %ymm3          /* Load B[k][j:j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3           /* Multiply by A[k][i] */
    vaddpd  (%r8,%rbx,8), %ymm3, %ymm3    /* Add B[i][j:j+3] */
    vmovupd %ymm3, (%r8,%rbx,8)           /* Store B[i][j:j+3] */

    addq    $4, %rbx
    jmp     .L_loop_j_vec
.L_end_j_vec:

    /* Scalar j-loop tail */
.L_loop_j_sca:
    cmpq    %rsi, %rbx
    jge     .L_end_j_sca

    vmovsd  (%r10,%rbx,8), %xmm3          /* Load B[k][j] */
    vmulsd  %xmm2, %xmm3, %xmm3           /* Multiply by A[k][i] (low lane) */
    vaddsd  (%r8,%rbx,8), %xmm3, %xmm3    /* Add B[i][j] */
    vmovsd  %xmm3, (%r8,%rbx,8)           /* Store B[i][j] */

    incq    %rbx
    jmp     .L_loop_j_sca
.L_end_j_sca:

    /* Advance to next k */
    addq    %r13, %rax        /* A pointer += stride_A */
    addq    %r14, %r10        /* B_k pointer += stride_B */
    incq    %r11
    jmp     .L_loop_k
.L_end_k:

    /* Scale row i by alpha */
    xorq    %rbx, %rbx
.L_loop_scale_vec:
    cmpq    %r12, %rbx
    jge     .L_end_scale_vec

    vmovupd (%r8,%rbx,8), %ymm3           /* Load B[i][j:j+3] */
    vmulpd  %ymm0, %ymm3, %ymm3           /* Multiply by alpha */
    vmovupd %ymm3, (%r8,%rbx,8)           /* Store */

    addq    $4, %rbx
    jmp     .L_loop_scale_vec
.L_end_scale_vec:

.L_loop_scale_sca:
    cmpq    %rsi, %rbx
    jge     .L_end_scale_sca

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3           /* * alpha (low lane) */
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .L_loop_scale_sca
.L_end_scale_sca:

    incq    %r9
    jmp     .L_loop_i
.L_end_i:

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
