.text
.globl mm2
.type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    /* Stack arguments: B, C, D. */
    movq    16(%rbp), %r10          /* B */
    movq    24(%rbp), %r11          /* C */
    movq    32(%rbp), %rbx          /* current D row */

    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8, -48(%rbp)          /* original tmp pointer */

    /* r8 = current tmp row, r9 = current element of A. */
    vbroadcastsd %xmm0, %ymm5       /* alpha, also in xmm5 */
    vbroadcastsd %xmm1, %ymm6       /* beta, also in xmm6 */

    /*
     * tmp = alpha * A * B.
     *
     * For each row, clear tmp, accumulate one rank-one product for
     * each k, then scale the completed row by alpha.
     */
    movq    %r12, %rdi              /* row counter */

.Ltmp_row:
    /* Clear the current tmp row. */
    movq    %r8, %rsi
    movq    %r13, %rcx
    vxorpd  %ymm2, %ymm2, %ymm2

.Ltmp_clear_vector:
    cmpq    $4, %rcx
    jb      .Ltmp_clear_tail_test
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Ltmp_clear_vector

.Ltmp_clear_tail_test:
    testq   %rcx, %rcx
    jz      .Ltmp_clear_done

.Ltmp_clear_scalar:
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltmp_clear_scalar

.Ltmp_clear_done:
    movq    %r14, %rax              /* k counter; nk >= 1 */
    movq    %r10, %rdx              /* current B row */

.Ltmp_k_loop:
    vbroadcastsd (%r9), %ymm2       /* A[i,k] */
    addq    $8, %r9

    movq    %r8, %rsi               /* tmp row */
    movq    %r13, %rcx              /* elements remaining */

.Ltmp_k_vector:
    cmpq    $4, %rcx
    jb      .Ltmp_k_tail_test

    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rsi), %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)

    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Ltmp_k_vector

.Ltmp_k_tail_test:
    testq   %rcx, %rcx
    jz      .Ltmp_k_done

.Ltmp_k_scalar:
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rsi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)

    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltmp_k_scalar

.Ltmp_k_done:
    /* rdx already points at the next row of B. */
    decq    %rax
    jnz     .Ltmp_k_loop

    /* Scale the completed tmp row by alpha. */
    movq    %r8, %rsi
    movq    %r13, %rcx

.Ltmp_scale_vector:
    cmpq    $4, %rcx
    jb      .Ltmp_scale_tail_test

    vmulpd  (%rsi), %ymm5, %ymm3
    vmovupd %ymm3, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Ltmp_scale_vector

.Ltmp_scale_tail_test:
    testq   %rcx, %rcx
    jz      .Ltmp_row_done

.Ltmp_scale_scalar:
    vmulsd  (%rsi), %xmm5, %xmm3
    vmovsd  %xmm3, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltmp_scale_scalar

.Ltmp_row_done:
    movq    %rsi, %r8               /* advance to next tmp row */
    decq    %rdi
    jnz     .Ltmp_row

    /*
     * D = beta * D + tmp * C.
     *
     * Scale each D row once, then accumulate one tmp[i,j] times
     * the corresponding row of C for every j.
     */
    movq    -48(%rbp), %r8          /* current tmp row */
    movq    %r12, %rdi              /* ni row counter */

.Ld_row:
    /* Scale the current D row by beta. */
    movq    %rbx, %rsi
    movq    %r15, %rcx

.Ld_scale_vector:
    cmpq    $4, %rcx
    jb      .Ld_scale_tail_test

    vmulpd  (%rsi), %ymm6, %ymm3
    vmovupd %ymm3, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Ld_scale_vector

.Ld_scale_tail_test:
    testq   %rcx, %rcx
    jz      .Ld_scale_done

.Ld_scale_scalar:
    vmulsd  (%rsi), %xmm6, %xmm3
    vmovsd  %xmm3, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ld_scale_scalar

.Ld_scale_done:
    movq    %r8, %r9                /* current tmp element */
    movq    %r11, %r10              /* current C row */
    movq    %r13, %rax              /* j counter; nj >= 1 */

.Ld_j_loop:
    vbroadcastsd (%r9), %ymm2       /* tmp[i,j] */
    addq    $8, %r9

    movq    %rbx, %rsi              /* current D row */
    movq    %r15, %rcx              /* elements remaining */

.Ld_l_vector:
    cmpq    $4, %rcx
    jb      .Ld_l_tail_test

    vmovupd (%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rsi), %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)

    addq    $32, %r10
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Ld_l_vector

.Ld_l_tail_test:
    testq   %rcx, %rcx
    jz      .Ld_l_done

.Ld_l_scalar:
    vmovsd  (%r10), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rsi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)

    addq    $8, %r10
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ld_l_scalar

.Ld_l_done:
    /* r10 already points at the next row of C. */
    decq    %rax
    jnz     .Ld_j_loop

    movq    %r9, %r8                /* next tmp row */
    movq    %rsi, %rbx              /* next D row */
    decq    %rdi
    jnz     .Ld_row

    vzeroupper

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
.section .note.GNU-stack,"",@progbits
