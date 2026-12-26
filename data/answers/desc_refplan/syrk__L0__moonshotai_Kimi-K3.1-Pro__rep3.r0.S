    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx

    movq    %rdx, %r9              # r9 = current row of C
    movq    %rcx, %r8              # r8 = row i of A
    movq    %rsi, %rbx
    andq    $-4, %rbx              # rbx = m rounded down to a multiple of 4
    xorl    %edx, %edx             # i = 0

    testq   %rdi, %rdi
    jle     .Lsyrk_done

.Lsyrk_row:
    movq    %rcx, %r10             # r10 = row j of A, initially row 0
    xorl    %r11d, %r11d           # j = 0

.Lsyrk_column:
    vxorpd  %ymm2, %ymm2, %ymm2    # four-lane dot-product accumulator
    xorl    %eax, %eax             # k = 0

.Lsyrk_k_vector:
    cmpq    %rbx, %rax
    jge     .Lsyrk_reduce

    vmovupd (%r8, %rax, 8), %ymm3
    vmulpd  (%r10, %rax, 8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lsyrk_k_vector

.Lsyrk_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2    # xmm2[0] = vector dot product

.Lsyrk_k_scalar:
    cmpq    %rsi, %rax
    jge     .Lsyrk_dot_done

    vmovsd  (%r8, %rax, 8), %xmm3
    vmulsd  (%r10, %rax, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Lsyrk_k_scalar

.Lsyrk_dot_done:
    vmovsd  (%r9, %r11, 8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3    # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2    # alpha * dot product
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9, %r11, 8)

    leaq    0(, %rsi, 8), %rax
    addq    %rax, %r10             # advance to the next row j of A

    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lsyrk_column          # continue while j <= i

    leaq    0(, %rdi, 8), %rax
    addq    %rax, %r9              # advance C by one row
    leaq    0(, %rsi, 8), %rax
    addq    %rax, %r8              # advance row i of A

    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Lsyrk_row

.Lsyrk_done:
    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
