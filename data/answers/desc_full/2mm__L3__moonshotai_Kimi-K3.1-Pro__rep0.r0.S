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
    subq    $48, %rsp

    /* Stack arguments: B, C, D. */
    movq    16(%rbp), %r10          /* B */
    movq    24(%rbp), %r11          /* C */
    movq    32(%rbp), %r12          /* D */

    /* Preserve values needed after the first multiplication. */
    vmovsd  %xmm0, 0(%rsp)          /* alpha */
    vmovsd  %xmm1, 8(%rsp)          /* beta */
    movq    %rdi, 16(%rsp)          /* ni */
    movq    %r8, 24(%rsp)           /* tmp base */
    movq    %rcx, 32(%rsp)          /* nl */

    vbroadcastsd 0(%rsp), %ymm14    /* alpha in every lane */
    vbroadcastsd 8(%rsp), %ymm15    /* beta in every lane */

    /*
     * First multiplication:
     *   tmp[i,j] = alpha * sum_k A[i,k] * B[k,j]
     *
     * r9  = current A row
     * r8  = current tmp row
     * r13 = B row stride in bytes
     * r15 = remaining rows
     */
    movq    %rsi, %r13
    salq    $3, %r13
    movq    %rdi, %r15

.Lfirst_row:
    xorl    %eax, %eax              /* j */
    movq    %r8, %r14               /* &tmp[i,j] */

.Lfirst_vector_test:
    movq    %rsi, %rbx
    subq    %rax, %rbx
    cmpq    $4, %rbx
    jb      .Lfirst_scalar_test

    vxorpd  %ymm2, %ymm2, %ymm2
    leaq    (%r10,%rax,8), %rbx     /* &B[0,j] */
    movq    %r9, %rdi               /* &A[i,0] */
    movq    %rdx, %rcx              /* k count */

.Lfirst_vector_k:
    vbroadcastsd (%rdi), %ymm3
    vmovupd (%rbx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    $8, %rdi
    addq    %r13, %rbx
    decq    %rcx
    jnz     .Lfirst_vector_k

    vmulpd  %ymm14, %ymm2, %ymm2
    vmovupd %ymm2, (%r14)

    addq    $4, %rax
    addq    $32, %r14
    jmp     .Lfirst_vector_test

.Lfirst_scalar_test:
    cmpq    %rsi, %rax
    jae     .Lfirst_row_done

.Lfirst_scalar:
    vxorpd  %xmm2, %xmm2, %xmm2
    leaq    (%r10,%rax,8), %rbx     /* &B[0,j] */
    movq    %r9, %rdi               /* &A[i,0] */
    movq    %rdx, %rcx              /* k count */

.Lfirst_scalar_k:
    vmovsd  (%rdi), %xmm3
    vmulsd  (%rbx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    $8, %rdi
    addq    %r13, %rbx
    decq    %rcx
    jnz     .Lfirst_scalar_k

    vmulsd  %xmm14, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14)

    incq    %rax
    addq    $8, %r14
    cmpq    %rsi, %rax
    jb      .Lfirst_scalar

.Lfirst_row_done:
    leaq    (%r9,%rdx,8), %r9       /* next A row */
    leaq    (%r8,%rsi,8), %r8       /* next tmp row */
    decq    %r15
    jnz     .Lfirst_row

    /*
     * Second multiplication:
     *   D[i,l] = beta * D[i,l] + sum_j tmp[i,j] * C[j,l]
     *
     * r8  = current tmp row
     * r12 = current D row
     * r13 = C row stride in bytes
     * r15 = remaining rows
     */
    movq    16(%rsp), %r15
    movq    24(%rsp), %r8
    movq    32(%rsp), %rcx
    movq    %rcx, %r13
    salq    $3, %r13

.Lsecond_row:
    xorl    %eax, %eax              /* l */
    movq    %r12, %r14              /* &D[i,l] */

.Lsecond_vector_test:
    movq    %rcx, %rbx
    subq    %rax, %rbx
    cmpq    $4, %rbx
    jb      .Lsecond_scalar_test

    vxorpd  %ymm2, %ymm2, %ymm2
    leaq    (%r11,%rax,8), %rbx     /* &C[0,l] */
    movq    %r8, %rdi               /* &tmp[i,0] */
    movq    %rsi, %rdx              /* j count */

.Lsecond_vector_j:
    vbroadcastsd (%rdi), %ymm3
    vmovupd (%rbx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    $8, %rdi
    addq    %r13, %rbx
    decq    %rdx
    jnz     .Lsecond_vector_j

    vmovupd (%r14), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r14)

    addq    $4, %rax
    addq    $32, %r14
    jmp     .Lsecond_vector_test

.Lsecond_scalar_test:
    cmpq    %rcx, %rax
    jae     .Lsecond_row_done

.Lsecond_scalar:
    vxorpd  %xmm2, %xmm2, %xmm2
    leaq    (%r11,%rax,8), %rbx     /* &C[0,l] */
    movq    %r8, %rdi               /* &tmp[i,0] */
    movq    %rsi, %rdx              /* j count */

.Lsecond_scalar_j:
    vmovsd  (%rdi), %xmm3
    vmulsd  (%rbx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    $8, %rdi
    addq    %r13, %rbx
    decq    %rdx
    jnz     .Lsecond_scalar_j

    vmovsd  (%r14), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14)

    incq    %rax
    addq    $8, %r14
    cmpq    %rcx, %rax
    jb      .Lsecond_scalar

.Lsecond_row_done:
    leaq    (%r8,%rsi,8), %r8       /* next tmp row */
    leaq    (%r12,%rcx,8), %r12     /* next D row */
    decq    %r15
    jnz     .Lsecond_row

    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
