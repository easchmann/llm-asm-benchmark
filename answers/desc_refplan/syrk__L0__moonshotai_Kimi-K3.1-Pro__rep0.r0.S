    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx

    # rbx = m rounded down to a multiple of four.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    movq    %rdx, %r9           # r9  = current row of C
    movq    %rcx, %r8           # r8  = row i of A
    xorl    %edx, %edx          # rdx = i

.Lrow_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone

    movq    %rcx, %r10          # r10 = row j of A, initially row 0
    xorl    %r11d, %r11d        # r11 = j

.Lcolumn_loop:
    # Accumulate the dot product of rows i and j of A in four lanes.
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax          # rax = k

    cmpq    %rbx, %rax
    jae     .Lreduce_dot

.Lvector_k_loop:
    vmovups (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lvector_k_loop

.Lreduce_dot:
    # xmm2[0] = sum of all four accumulator lanes.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lscalar_k_loop:
    cmpq    %rsi, %rax
    jae     .Ldot_complete

    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lscalar_k_loop

.Ldot_complete:
    # C[i][j] = beta * C[i][j] + alpha * dot_product.
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10 # Advance to row j+1 of A
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lcolumn_loop        # Continue while j <= i

    leaq    (%r9,%rdi,8), %r9   # Advance one row in C
    leaq    (%r8,%rsi,8), %r8   # Advance one row in A
    incq    %rdx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
