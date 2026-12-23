    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments and current row pointers.
    movq    %rcx, %rbx              # current C row
    movq    %r8, %rbp               # current A row
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk

    # Row strides and vector/scalar partition of each row.
    leaq    (,%rsi,8), %r15         # S = 8 * nj
    leaq    (,%rdx,8), %rsi         # SA = 8 * nk

    movq    %r13, %rax
    andq    $-4, %rax               # nj rounded down to a multiple of 4
    leaq    (,%rax,8), %rdi         # V = 32 * floor(nj / 4)
    andq    $3, %r13
    movq    %r13, %rdx              # R = nj % 4

    # Replicate alpha and beta in all four lanes.
    vmovddup %xmm0, %xmm14
    vinsertf128 $1, %xmm14, %ymm14, %ymm14
    vmovddup %xmm1, %xmm15
    vinsertf128 $1, %xmm15, %ymm15, %ymm15

.Lrow_loop:
    # Scale the complete current C row by beta.
    xorl    %eax, %eax

.Lscale_vector_test:
    cmpq    %rdi, %rax
    jae     .Lscale_tail_start

    vmovupd (%rbx,%rax), %ymm1
    vmulpd  %ymm1, %ymm15, %ymm1     # beta * C
    vmovupd %ymm1, (%rbx,%rax)

    addq    $32, %rax
    jmp     .Lscale_vector_test

.Lscale_tail_start:
    movq    %rdx, %rcx
    testq   %rcx, %rcx
    je      .Laccumulation_setup

.Lscale_tail_loop:
    vmulsd  (%rbx,%rax), %xmm15, %xmm1
    vmovsd  %xmm1, (%rbx,%rax)

    addq    $8, %rax
    decq    %rcx
    jne     .Lscale_tail_loop

.Laccumulation_setup:
    movq    %r9, %r8                # B row 0
    movq    %rbp, %r10              # A[i][0]
    movq    %r14, %r11              # remaining k count

.Lk_loop:
    # t = alpha * A[i][k], replicated in every lane.
    vbroadcastsd (%r10), %ymm0
    vmulpd  %ymm0, %ymm14, %ymm0

    xorl    %eax, %eax

.Laccumulate_vector_test:
    cmpq    %rdi, %rax
    jae     .Laccumulate_tail_start

    vmovupd (%rbx,%rax), %ymm1      # C values
    vmovupd (%r8,%rax), %ymm2       # B values
    vmulpd  %ymm2, %ymm0, %ymm2     # t * B
    vaddpd  %ymm2, %ymm1, %ymm1     # C + product
    vmovupd %ymm1, (%rbx,%rax)

    addq    $32, %rax
    jmp     .Laccumulate_vector_test

.Laccumulate_tail_start:
    movq    %rdx, %rcx
    testq   %rcx, %rcx
    je      .Lk_advance

.Laccumulate_tail_loop:
    vmulsd  (%r8,%rax), %xmm0, %xmm2
    vmovsd  (%rbx,%rax), %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax)

    addq    $8, %rax
    decq    %rcx
    jne     .Laccumulate_tail_loop

.Lk_advance:
    addq    $8, %r10                # next A element
    addq    %r15, %r8               # next B row
    decq    %r11
    jne     .Lk_loop

    addq    %r15, %rbx              # next C row
    addq    %rsi, %rbp              # next A row
    decq    %r12
    jne     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
