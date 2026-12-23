.text
.globl mm2
.type mm2, @function
.p2align 4

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Keep the dimensions and matrix pointers in persistent registers. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8,  %rbx              /* tmp */
    movq    %r9,  %rbp              /* A */
    movq    56(%rsp), %r10          /* B */
    movq    64(%rsp), %r11          /* C */

    vbroadcastsd %xmm0, %ymm15       /* alpha */
    vbroadcastsd %xmm1, %ymm14       /* beta */

    /*
     * First product:
     *   tmp[i,j] = alpha * sum_k A[i,k] * B[k,j]
     *
     * r9  = current A row
     * rdx = current tmp row
     * rdi = remaining i rows
     */
    movq    %rbp, %r9
    movq    %rbx, %rdx
    movq    %r12, %rdi

.Ltmp_i:
    /* Clear the current tmp row. */
    movq    %rdx, %rcx
    movq    %r13, %r8
    vxorpd  %ymm0, %ymm0, %ymm0

    cmpq    $4, %r8
    jb      .Ltmp_zero_tail_test
.Ltmp_zero_vec:
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Ltmp_zero_vec

.Ltmp_zero_tail_test:
    testq   %r8, %r8
    jz      .Ltmp_zero_done
.Ltmp_zero_scalar:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %r8
    jnz     .Ltmp_zero_scalar

.Ltmp_zero_done:
    /* Accumulate over k, vectorizing across the contiguous j dimension. */
    xorl    %eax, %eax              /* k = 0 */
    movq    %r10, %rsi              /* current B row */

.Ltmp_k:
    vbroadcastsd (%r9,%rax,8), %ymm0
    movq    %rdx, %rcx              /* tmp row element */
    movq    %r13, %r8               /* remaining j elements */

    cmpq    $4, %r8
    jb      .Ltmp_k_tail_test
.Ltmp_k_vec:
    vmovupd (%rcx), %ymm1
    vmulpd  (%rsi), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)

    addq    $32, %rsi
    addq    $32, %rcx
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Ltmp_k_vec

.Ltmp_k_tail_test:
    testq   %r8, %r8
    jz      .Ltmp_k_done_j
.Ltmp_k_scalar:
    vmovsd  (%rcx), %xmm1
    vmulsd  (%rsi), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)

    addq    $8, %rsi
    addq    $8, %rcx
    decq    %r8
    jnz     .Ltmp_k_scalar

.Ltmp_k_done_j:
    incq    %rax
    cmpq    %r14, %rax
    jl      .Ltmp_k

    /* Multiply the completed tmp row by alpha. */
    movq    %rdx, %rcx
    movq    %r13, %r8

    cmpq    $4, %r8
    jb      .Ltmp_alpha_tail_test
.Ltmp_alpha_vec:
    vmulpd  (%rcx), %ymm15, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Ltmp_alpha_vec

.Ltmp_alpha_tail_test:
    testq   %r8, %r8
    jz      .Ltmp_alpha_done
.Ltmp_alpha_scalar:
    vmulsd  (%rcx), %xmm15, %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %r8
    jnz     .Ltmp_alpha_scalar

.Ltmp_alpha_done:
    leaq    (%r9,%r14,8), %r9       /* next A row */
    leaq    (%rdx,%r13,8), %rdx     /* next tmp row */
    decq    %rdi
    jnz     .Ltmp_i

    /*
     * Second product and update:
     *   D[i,l] = beta * D[i,l] + sum_j tmp[i,j] * C[j,l]
     *
     * r8  = current D row
     * rdx = current tmp row
     * rdi = remaining i rows
     */
    movq    72(%rsp), %r8           /* D */
    movq    %rbx, %rdx
    movq    %r12, %rdi

.Ld_i:
    /* Scale the initial D row by beta. */
    movq    %r8, %r9
    movq    %r15, %rbp

    cmpq    $4, %rbp
    jb      .Ld_beta_tail_test
.Ld_beta_vec:
    vmulpd  (%r9), %ymm14, %ymm0
    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    subq    $4, %rbp
    cmpq    $4, %rbp
    jae     .Ld_beta_vec

.Ld_beta_tail_test:
    testq   %rbp, %rbp
    jz      .Ld_beta_done
.Ld_beta_scalar:
    vmulsd  (%r9), %xmm14, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    decq    %rbp
    jnz     .Ld_beta_scalar

.Ld_beta_done:
    movq    %r11, %rsi              /* current C row */
    movq    %rdx, %rcx              /* current tmp element */
    movq    %r13, %rax              /* remaining j elements */

.Ld_j:
    vbroadcastsd (%rcx), %ymm0
    movq    %r8, %r9                /* current D element */
    movq    %r15, %rbp              /* remaining l elements */

    cmpq    $4, %rbp
    jb      .Ld_l_tail_test
.Ld_l_vec:
    vmovupd (%r9), %ymm1
    vmulpd  (%rsi), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)

    addq    $32, %rsi
    addq    $32, %r9
    subq    $4, %rbp
    cmpq    $4, %rbp
    jae     .Ld_l_vec

.Ld_l_tail_test:
    testq   %rbp, %rbp
    jz      .Ld_l_done
.Ld_l_scalar:
    vmovsd  (%r9), %xmm1
    vmulsd  (%rsi), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)

    addq    $8, %rsi
    addq    $8, %r9
    decq    %rbp
    jnz     .Ld_l_scalar

.Ld_l_done:
    addq    $8, %rcx                /* next tmp[i,j] */
    decq    %rax
    jnz     .Ld_j

    leaq    (%r8,%r15,8), %r8       /* next D row */
    leaq    (%rdx,%r13,8), %rdx     /* next tmp row */
    decq    %rdi
    jnz     .Ld_i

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
