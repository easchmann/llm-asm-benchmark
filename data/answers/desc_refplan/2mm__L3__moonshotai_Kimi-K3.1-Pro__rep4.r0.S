    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack arguments after the six pushes. */
    movq    56(%rsp), %r10          /* B */
    movq    64(%rsp), %r11          /* C */
    movq    72(%rsp), %r12          /* D */

    /*
     * Phase 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j].
     *
     * r13 = current tmp row
     * r14 = current A row
     * r15 = current B row
     * r9  = nj rounded down to a multiple of four
     */
    movq    %r8, %r13
    movq    %r9, %r14
    movq    %rsi, %r9
    andq    $-4, %r9
    xorl    %ebx, %ebx               /* i = 0 */

.Lp1_i_loop:
    /* Clear the current tmp row. */
    xorl    %eax, %eax               /* j = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4

.Lp1_zero_vector:
    cmpq    %r9, %rax
    jge     .Lp1_zero_scalar
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zero_vector

.Lp1_zero_scalar:
    cmpq    %rsi, %rax
    jge     .Lp1_zero_done
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_zero_scalar

.Lp1_zero_done:
    xorl    %ebp, %ebp               /* k = 0 */
    movq    %r10, %r15               /* B row 0 */

.Lp1_k_loop:
    cmpq    %rdx, %rbp
    jge     .Lp1_row_done

    /* Broadcast alpha * A[i][k]. */
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax               /* j = 0 */

.Lp1_j_vector:
    cmpq    %r9, %rax
    jge     .Lp1_j_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_j_vector

.Lp1_j_scalar:
    cmpq    %rsi, %rax
    jge     .Lp1_k_done
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_j_scalar

.Lp1_k_done:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15      /* Next B row */
    jmp     .Lp1_k_loop

.Lp1_row_done:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13      /* Next tmp row */
    leaq    (%r14,%rdx,8), %r14      /* Next A row */
    cmpq    %rdi, %rbx
    jl      .Lp1_i_loop

    /*
     * Phase 2: D[i][l] = beta * D[i][l]
     *                    + sum_j tmp[i][j] * C[j][l].
     *
     * r13 = current tmp row
     * r14 = current D row
     * r15 = current C row
     * r9  = nl rounded down to a multiple of four
     */
    vbroadcastsd %xmm1, %ymm3         /* beta */
    movq    %rcx, %r9
    andq    $-4, %r9
    xorl    %ebx, %ebx               /* i = 0 */
    movq    %r8, %r13
    movq    %r12, %r14

.Lp2_i_loop:
    /* Scale the current D row by beta. */
    xorl    %eax, %eax               /* l = 0 */

.Lp2_scale_vector:
    cmpq    %r9, %rax
    jge     .Lp2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_scale_vector

.Lp2_scale_scalar:
    cmpq    %rcx, %rax
    jge     .Lp2_scale_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_scale_scalar

.Lp2_scale_done:
    xorl    %ebp, %ebp               /* j = 0 */
    movq    %r11, %r15               /* C row 0 */

.Lp2_j_loop:
    cmpq    %rsi, %rbp
    jge     .Lp2_row_done

    vbroadcastsd (%r13,%rbp,8), %ymm2 /* tmp[i][j] */
    xorl    %eax, %eax               /* l = 0 */

.Lp2_l_vector:
    cmpq    %r9, %rax
    jge     .Lp2_l_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_l_vector

.Lp2_l_scalar:
    cmpq    %rcx, %rax
    jge     .Lp2_j_done
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r14,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_l_scalar

.Lp2_j_done:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15      /* Next C row */
    jmp     .Lp2_j_loop

.Lp2_row_done:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13      /* Next tmp row */
    leaq    (%r14,%rcx,8), %r14      /* Next D row */
    cmpq    %rdi, %rbx
    jl      .Lp2_i_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
