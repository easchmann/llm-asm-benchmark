    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx

    # rbx = m rounded down to a multiple of four.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r9 = current row of C, r8 = current row i of A, rdx = i.
    movq    %rdx, %r9
    movq    %rcx, %r8
    xorl    %edx, %edx

.Lrow_loop:
    # Start each row at j = 0 and A row 0.
    xorl    %r11d, %r11d
    movq    %rcx, %r10

.Lcolumn_loop:
    # Compute the dot product of A rows i and j.
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

.Lvector_loop:
    cmpq    %rbx, %rax
    jge     .Lreduce

    vmovupd (%r8, %rax, 8), %ymm3
    vmulpd  (%r10, %rax, 8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four vector lanes to a scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lscalar_tail:
    cmpq    %rsi, %rax
    jge     .Lstore

    vmovsd  (%r8, %rax, 8), %xmm3
    vmulsd  (%r10, %rax, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Lscalar_tail

.Lstore:
    # C[i][j] = beta * C[i][j] + alpha * dot_product.
    vmovsd  (%r9, %r11, 8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9, %r11, 8)

    # Advance to the next A row and the next lower-triangle column.
    leaq    (%r10, %rsi, 8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lcolumn_loop

    # Advance both row-i pointers and the C row pointer.
    leaq    (%r8, %rsi, 8), %r8
    leaq    (%r9, %rdi, 8), %r9
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Lrow_loop

    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
