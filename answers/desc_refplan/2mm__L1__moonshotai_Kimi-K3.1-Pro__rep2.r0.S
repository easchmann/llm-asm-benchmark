    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load the stack arguments after the six pushes. */
    movq    56(%rsp), %r10          /* B */
    movq    64(%rsp), %r11          /* C */
    movq    72(%rsp), %r12          /* D */

    /*
     * Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j].
     *
     * rdi = ni, rsi = nj, rdx = nk, rcx = nl
     * r8 = tmp, r10 = B, r11 = C, r12 = D
     */
    movq    %r8, %r13               /* current tmp row */
    movq    %r9, %r14               /* current A row */
    movq    %rsi, %r9
    andq    $-4, %r9                /* vectorized portion of nj */
    xorl    %ebx, %ebx              /* i = 0 */

.Lp1_i_loop:
    /* Clear the current tmp row. */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax              /* j = 0 */
    cmpq    %r9, %rax
    jae     .Lp1_zero_scalar_test

.Lp1_zero_vector_loop:
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lp1_zero_vector_loop

.Lp1_zero_scalar_test:
    cmpq    %rsi, %rax
    jae     .Lp1_zero_done

.Lp1_zero_scalar_loop:
    movq    $0, (%r13,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lp1_zero_scalar_loop

.Lp1_zero_done:
    xorl    %ebp, %ebp              /* k = 0 */
    movq    %r10, %r15              /* current B row */

.Lp1_k_loop:
    /* Broadcast alpha * A[i][k]. */
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax              /* j = 0 */
    cmpq    %r9, %rax
    jae     .Lp1_scalar_test

.Lp1_vector_loop:
    vmovupd (%r15,%rax,8), %ymm4    /* B[k][j..j+3] */
    vmovupd (%r13,%rax,8), %ymm5    /* tmp[i][j..j+3] */
    vmulpd  %ymm4, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lp1_vector_loop

.Lp1_scalar_test:
    cmpq    %rsi, %rax
    jae     .Lp1_k_next

.Lp1_scalar_loop:
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lp1_scalar_loop

.Lp1_k_next:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     /* next B row: 8*nj bytes */
    cmpq    %rdx, %rbp
    jl      .Lp1_k_loop

    leaq    (%r13,%rsi,8), %r13     /* next tmp row */
    leaq    (%r14,%rdx,8), %r14     /* next A row: 8*nk bytes */
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lp1_i_loop

    /*
     * Phase 2: D[i][l] = beta * D[i][l]
     *                    + sum_j tmp[i][j] * C[j][l].
     */
    movq    %r8, %r13               /* current tmp row */
    movq    %r12, %r14              /* current D row */
    movq    %rcx, %r9
    andq    $-4, %r9                /* vectorized portion of nl */
    vbroadcastsd %xmm1, %ymm3       /* beta */
    xorl    %ebx, %ebx              /* i = 0 */

.Lp2_i_loop:
    /* Scale the current D row by beta. */
    xorl    %eax, %eax              /* l = 0 */
    cmpq    %r9, %rax
    jae     .Lp2_scale_scalar_test

.Lp2_scale_vector_loop:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lp2_scale_vector_loop

.Lp2_scale_scalar_test:
    cmpq    %rcx, %rax
    jae     .Lp2_scale_done

.Lp2_scale_scalar_loop:
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Lp2_scale_scalar_loop

.Lp2_scale_done:
    xorl    %ebp, %ebp              /* j = 0 */
    movq    %r11, %r15              /* current C row */

.Lp2_j_loop:
    vbroadcastsd (%r13,%rbp,8), %ymm2

    xorl    %eax, %eax              /* l = 0 */
    cmpq    %r9, %rax
    jae     .Lp2_scalar_test

.Lp2_vector_loop:
    vmovupd (%r15,%rax,8), %ymm4    /* C[j][l..l+3] */
    vmovupd (%r14,%rax,8), %ymm5    /* D[i][l..l+3] */
    vmulpd  %ymm4, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lp2_vector_loop

.Lp2_scalar_test:
    cmpq    %rcx, %rax
    jae     .Lp2_j_next

.Lp2_scalar_loop:
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Lp2_scalar_loop

.Lp2_j_next:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     /* next C row: 8*nl bytes */
    cmpq    %rsi, %rbp
    jl      .Lp2_j_loop

    leaq    (%r13,%rsi,8), %r13     /* next tmp row */
    leaq    (%r14,%rcx,8), %r14     /* next D row */
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lp2_i_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
