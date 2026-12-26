    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx

    # rbx = m rounded down to a multiple of four.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    movq    %rdx, %r9           # r9 = current row of C
    movq    %rcx, %r8           # r8 = row i of A
    xorl    %edx, %edx          # rdx = i = 0

.Lrow_loop:
    movq    %rcx, %r10          # r10 = row j of A, initially row 0
    xorl    %r11d, %r11d        # r11 = j = 0

.Lcolumn_loop:
    vxorpd  %ymm2, %ymm2, %ymm2 # four-lane dot-product accumulator
    xorl    %eax, %eax          # rax = k = 0

    testq   %rbx, %rbx
    je      .Lscalar_test

.Lvector_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lvector_loop

    # Reduce the four vector lanes to the scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lscalar_test:
    cmpq    %rsi, %rax
    jae     .Ldot_done

.Lscalar_loop:
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lscalar_loop

.Ldot_done:
    # C[i][j] = beta * C[i][j] + alpha * dot_product.
    vmovsd  (%r9,%r11,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    # Advance to the next row of A and the next lower-triangle column.
    leaq    0(,%rsi,8), %rax
    addq    %rax, %r10
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lcolumn_loop

    # Advance C and the i-th row of A, then increment i.
    leaq    0(,%rdi,8), %rax
    addq    %rax, %r9
    leaq    0(,%rsi,8), %rax
    addq    %rax, %r8
    incq    %rdx
    cmpq    %rdi, %rdx
    jb      .Lrow_loop

    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
