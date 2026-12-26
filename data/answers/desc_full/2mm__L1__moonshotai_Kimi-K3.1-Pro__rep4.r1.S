.text
.globl mm2
.type mm2, @function

mm2:
    /* Save the callee-saved registers used below. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * After the six pushes, the stack arguments are at:
     *   56(%rsp) = B
     *   64(%rsp) = C
     *   72(%rsp) = D
     */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    movq    %rcx, %r15          /* nl */
    movq    %r8,  %rbx          /* tmp */
    movq    %r9,  %rbp          /* A */

    vmovapd %xmm0, %xmm8        /* alpha */
    vmovapd %xmm1, %xmm9        /* beta */

    /*
     * First multiplication:
     *
     *   tmp[i][j] = sum_k (alpha * A[i][k]) * B[k][j]
     *
     * %rsi walks through A, and %rdi contains the current tmp row.
     */
    movq    %r12, %r10          /* rows remaining */
    movq    %rbp, %rsi
    movq    %rbx, %rdi

.Ltmp_row:
    movq    56(%rsp), %r8       /* B[0][0] */

    /* Initialize tmp using k = 0. */
    vmulsd  (%rsi), %xmm8, %xmm0
    addq    $8, %rsi
    vbroadcastsd %xmm0, %ymm0

    movq    %rdi, %rdx
    movq    %r13, %rax
    cmpq    $4, %rax
    jb      .Ltmp_init_tail_test

    .p2align 4
.Ltmp_init_vector:
    vmovupd (%r8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %r8
    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Ltmp_init_vector

.Ltmp_init_tail_test:
    testq   %rax, %rax
    jz      .Ltmp_init_done

    .p2align 4
.Ltmp_init_tail:
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %r8
    addq    $8, %rdx
    decq    %rax
    jnz     .Ltmp_init_tail

.Ltmp_init_done:
    movq    %r14, %rcx
    decq    %rcx                /* nk - 1 additional k values */
    jz      .Ltmp_row_done

    .p2align 4
.Ltmp_k:
    vmulsd  (%rsi), %xmm8, %xmm0
    addq    $8, %rsi
    vbroadcastsd %xmm0, %ymm0

    /* %r8 already points at the next row of B. */
    movq    %rdi, %rdx
    movq    %r13, %rax
    cmpq    $4, %rax
    jb      .Ltmp_acc_tail_test

    .p2align 4
.Ltmp_acc_vector:
    vmovupd (%rdx), %ymm2
    vmulpd  (%r8), %ymm0, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %r8
    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Ltmp_acc_vector

.Ltmp_acc_tail_test:
    testq   %rax, %rax
    jz      .Ltmp_k_done

    .p2align 4
.Ltmp_acc_tail:
    vmovsd  (%rdx), %xmm2
    vmulsd  (%r8), %xmm0, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %r8
    addq    $8, %rdx
    decq    %rax
    jnz     .Ltmp_acc_tail

.Ltmp_k_done:
    decq    %rcx
    jnz     .Ltmp_k

.Ltmp_row_done:
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rdi          /* next tmp row */

    decq    %r10
    jnz     .Ltmp_row

    /*
     * Second multiplication:
     *
     *   D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
     *
     * The reduction dimension is nj.  %r9 walks continuously through
     * tmp, while %rsi contains the current D row.
     */
    vbroadcastsd %xmm9, %ymm9

    movq    %r12, %r10          /* rows remaining */
    movq    %rbx, %r9
    movq    72(%rsp), %rsi

.Ld_row:
    movq    64(%rsp), %r8       /* C[0][0] */

    /* k = 0: form beta * D plus the first product. */
    vbroadcastsd (%r9), %ymm0
    addq    $8, %r9

    movq    %rsi, %rdx
    movq    %r15, %rax
    cmpq    $4, %rax
    jb      .Ld_init_tail_test

    .p2align 4
.Ld_init_vector:
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm9, %ymm2
    vmulpd  (%r8), %ymm0, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %r8
    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Ld_init_vector

.Ld_init_tail_test:
    testq   %rax, %rax
    jz      .Ld_init_done

    .p2align 4
.Ld_init_tail:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm9, %xmm2
    vmulsd  (%r8), %xmm0, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %r8
    addq    $8, %rdx
    decq    %rax
    jnz     .Ld_init_tail

.Ld_init_done:
    movq    %r13, %rcx
    decq    %rcx                /* nj - 1 additional k values */
    jz      .Ld_row_done

    .p2align 4
.Ld_k:
    vbroadcastsd (%r9), %ymm0
    addq    $8, %r9

    /* %r8 already points at the next row of C. */
    movq    %rsi, %rdx
    movq    %r15, %rax
    cmpq    $4, %rax
    jb      .Ld_acc_tail_test

    .p2align 4
.Ld_acc_vector:
    vmovupd (%rdx), %ymm2
    vmulpd  (%r8), %ymm0, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %r8
    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Ld_acc_vector

.Ld_acc_tail_test:
    testq   %rax, %rax
    jz      .Ld_k_done

    .p2align 4
.Ld_acc_tail:
    vmovsd  (%rdx), %xmm2
    vmulsd  (%r8), %xmm0, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %r8
    addq    $8, %rdx
    decq    %rax
    jnz     .Ld_acc_tail

.Ld_k_done:
    decq    %rcx
    jnz     .Ld_k

.Ld_row_done:
    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %rsi          /* next D row */

    decq    %r10
    jnz     .Ld_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2

.section .note.GNU-stack,"",@progbits
