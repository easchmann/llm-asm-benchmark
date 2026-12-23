    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Retain the loop dimensions and precompute strides and column counts.
    movq    %rdi, %r12              # Rows remaining: ni
    movq    %rdx, %r14              # nk

    movq    %rsi, %r15
    salq    $3, %r15                # C/B row stride: nj * 8

    movq    %rdx, %rbx
    salq    $3, %rbx                # A row stride: nk * 8

    movq    %rsi, %rbp
    shrq    $2, %rbp                # q = nj / 4

    movq    %rsi, %r13
    andq    $3, %r13                # r = nj % 4

    vbroadcastsd %xmm1, %ymm2       # Four copies of beta

.Lrow_loop:
    # Scale the current row of C by beta.
    movq    %rcx, %rax
    movq    %rbp, %rdi
    testq   %rdi, %rdi
    jz      .Lscale_tail_setup

.Lscale_vector_loop:
    vmovupd (%rax), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vmovupd %ymm5, (%rax)
    addq    $32, %rax
    decq    %rdi
    jnz     .Lscale_vector_loop

.Lscale_tail_setup:
    movq    %r13, %rdi
    testq   %rdi, %rdi
    jz      .Lscale_done

.Lscale_scalar_loop:
    vmovsd  (%rax), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%rax)
    addq    $8, %rax
    decq    %rdi
    jnz     .Lscale_scalar_loop

.Lscale_done:
    # Initialize the accumulation over k for this row.
    movq    %r14, %r10              # k iterations remaining
    movq    %r8, %r11               # Cursor for A[i][k]
    movq    %r9, %rdx               # Start again at B row zero

.Lk_loop:
    # t = alpha * A[i][k]
    vmovsd  (%r11), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm3

    movq    %rcx, %rax              # Current C row cursor
    movq    %rdx, %rsi              # Current B row cursor

    movq    %rbp, %rdi
    testq   %rdi, %rdi
    jz      .Laccum_tail_setup

.Laccum_vector_loop:
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd (%rax), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rax)

    addq    $32, %rax
    addq    $32, %rsi
    decq    %rdi
    jnz     .Laccum_vector_loop

.Laccum_tail_setup:
    movq    %r13, %rdi
    testq   %rdi, %rdi
    jz      .Laccum_columns_done

.Laccum_scalar_loop:
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%rax), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax)

    addq    $8, %rax
    addq    $8, %rsi
    decq    %rdi
    jnz     .Laccum_scalar_loop

.Laccum_columns_done:
    addq    $8, %r11                # Next A[i][k]
    addq    %r15, %rdx              # Next row of B
    decq    %r10
    jnz     .Lk_loop

    # Advance to the next rows of C and A.
    addq    %r15, %rcx
    addq    %rbx, %r8
    decq    %r12
    jnz     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
