    .text
    .globl mm2
    .type mm2, @function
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
     * Phase 1: tmp = alpha * A * B.
     *
     * rdi = ni, rsi = nj, rdx = nk, r8 = tmp,
     * r10 = B, r9 = nj rounded down to a multiple of four.
     */
    xorl    %ebx, %ebx              /* i = 0 */
    movq    %r8, %r13               /* row i of tmp */
    movq    %r9, %r14               /* row i of A */
    movq    %rsi, %r9
    andq    $-4, %r9

.Lp1_i_loop:
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %eax, %eax              /* j = 0 */

.Lp1_zero_vector:
    cmpq    %r9, %rax
    jae     .Lp1_zero_scalar
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zero_vector

.Lp1_zero_scalar:
    cmpq    %rsi, %rax
    jae     .Lp1_k_init
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_zero_scalar

.Lp1_k_init:
    xorl    %ebp, %ebp              /* k = 0 */
    movq    %r10, %r15              /* row k of B */

.Lp1_k_loop:
    /* ymm2/xmm2 = broadcast(alpha * A[i][k]). */
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax              /* j = 0 */

.Lp1_j_vector:
    cmpq    %r9, %rax
    jae     .Lp1_j_scalar
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vmovupd (%r13,%rax,8), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_j_vector

.Lp1_j_scalar:
    cmpq    %rsi, %rax
    jae     .Lp1_next_k
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  (%r13,%rax,8), %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_j_scalar

.Lp1_next_k:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     /* next row of B */
    cmpq    %rdx, %rbp
    jb      .Lp1_k_loop

    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     /* next row of tmp */
    leaq    (%r14,%rdx,8), %r14     /* next row of A */
    cmpq    %rdi, %rbx
    jb      .Lp1_i_loop

    /*
     * Phase 2: D = beta * D + tmp * C.
     *
     * rcx = nl, r11 = C, r12 = D base.
     */
    xorl    %ebx, %ebx              /* i = 0 */
    movq    %r8, %r13               /* row i of tmp */
    movq    %r12, %r14              /* row i of D */
    movq    %rcx, %r9
    andq    $-4, %r9
    vbroadcastsd %xmm1, %ymm3       /* beta */

.Lp2_i_loop:
    xorl    %eax, %eax              /* l = 0 */

.Lp2_scale_vector:
    cmpq    %r9, %rax
    jae     .Lp2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_scale_vector

.Lp2_scale_scalar:
    cmpq    %rcx, %rax
    jae     .Lp2_j_init
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_scale_scalar

.Lp2_j_init:
    xorl    %ebp, %ebp              /* j = 0 */
    movq    %r11, %r15              /* row j of C */

.Lp2_j_loop:
    vbroadcastsd (%r13,%rbp,8), %ymm2
    xorl    %eax, %eax              /* l = 0 */

.Lp2_l_vector:
    cmpq    %r9, %rax
    jae     .Lp2_l_scalar
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vmovupd (%r14,%rax,8), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_l_vector

.Lp2_l_scalar:
    cmpq    %rcx, %rax
    jae     .Lp2_next_j
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  (%r14,%rax,8), %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_l_scalar

.Lp2_next_j:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     /* next row of C */
    cmpq    %rsi, %rbp
    jb      .Lp2_j_loop

    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     /* next row of tmp */
    leaq    (%r14,%rcx,8), %r14     /* next row of D */
    cmpq    %rdi, %rbx
    jb      .Lp2_i_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
