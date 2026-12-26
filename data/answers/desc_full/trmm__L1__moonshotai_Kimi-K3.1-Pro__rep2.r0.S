    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Replicate alpha in all four lanes of ymm0.
    vunpcklpd       %xmm0, %xmm0, %xmm0
    vinsertf128     $1, %xmm0, %ymm0, %ymm0

    movq    %rdi, %rbp              # rbp = rows remaining, initially m
    movq    %rsi, %rbx              # rbx = n
    leaq    0(,%rdi,8), %r12        # r12 = m * 8, A row stride
    leaq    0(,%rsi,8), %r13        # r13 = n * 8, B row stride
    movq    %rcx, %r14              # r14 = pointer to current row B[i]

    # For i = 0, the first required element is A[1][0] = A[m].
    leaq    (%rdx,%r12,1), %r15     # r15 = &A[i+1][i]
    leaq    8(%r12), %rdx           # (m+1)*8: advance to next i's A entry

.Lrow_loop:
    # There are m-i-1 rows contributing to the sum for this row.
    movq    %rbp, %r10
    decq    %r10
    jz      .Lscale_begin

    movq    %r15, %r8               # current &A[k][i]
    leaq    (%r14,%r13,1), %r9      # current &B[k][0], k = i+1

.Lk_loop:
    vbroadcastsd    (%r8), %ymm1    # A[k][i] in every lane

    xorl    %eax, %eax              # byte offset within the B rows
    movq    %rbx, %rcx              # columns remaining
    cmpq    $4, %rcx
    jb      .Laccumulate_tail_test

    # B[i][j:j+4] += A[k][i] * B[k][j:j+4]
    .p2align 4
.Laccumulate_vector:
    vmovupd (%r14,%rax,1), %ymm2
    vmulpd  (%r9,%rax,1), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,1)

    addq    $32, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Laccumulate_vector

.Laccumulate_tail_test:
    testq   %rcx, %rcx
    jz      .Lk_finished

.Laccumulate_scalar:
    vmovsd  (%r14,%rax,1), %xmm2
    vmulsd  (%r9,%rax,1), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,1)

    addq    $8, %rax
    decq    %rcx
    jnz     .Laccumulate_scalar

.Lk_finished:
    addq    %r12, %r8               # &A[k+1][i]
    addq    %r13, %r9               # &B[k+1][0]
    decq    %r10
    jnz     .Lk_loop

.Lscale_begin:
    # Multiply the completed row B[i] by alpha.
    xorl    %eax, %eax
    movq    %rbx, %rcx
    cmpq    $4, %rcx
    jb      .Lscale_tail_test

    .p2align 4
.Lscale_vector:
    vmovupd (%r14,%rax,1), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax,1)

    addq    $32, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lscale_vector

.Lscale_tail_test:
    testq   %rcx, %rcx
    jz      .Lrow_finished

.Lscale_scalar:
    vmovsd  (%r14,%rax,1), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax,1)

    addq    $8, %rax
    decq    %rcx
    jnz     .Lscale_scalar

.Lrow_finished:
    addq    %r13, %r14              # next row of B
    addq    %rdx, %r15              # next &A[i+1][i]
    decq    %rbp
    jnz     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
