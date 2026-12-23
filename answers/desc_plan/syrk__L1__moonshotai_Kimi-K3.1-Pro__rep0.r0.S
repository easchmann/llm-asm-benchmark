    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments and set up row strides.
    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = m
    movq    %rdx, %r14              # r14 = C
    movq    %rcx, %r15              # r15 = A

    movq    %r12, %r8
    shlq    $3, %r8                 # r8 = 8*n, C row stride
    movq    %r13, %r9
    shlq    $3, %r9                 # r9 = 8*m, A row stride

    movq    %r13, %rdx
    andq    $-4, %rdx               # rdx = m rounded down to multiple of 4

    movq    %r15, %r10              # r10 = &A[i][0], initially A row 0
    movq    %r14, %r11              # r11 = &C[i][0], initially C row 0
    xorl    %ebx, %ebx              # i = 0

.Lrow_loop:
    movq    %r15, %rdi              # rdi = &A[j][0], initially A row 0
    movq    %r11, %rsi              # rsi = &C[i][j], initially &C[i][0]
    xorl    %ebp, %ebp              # j = 0

.Lcolumn_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # vector dot-product accumulator
    xorl    %eax, %eax              # k = 0

.Lvector_loop:
    cmpq    %rdx, %rax
    jae     .Lreduce_dot

    vmovupd (%r10,%rax,8), %ymm3
    vmovupd (%rdi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lvector_loop

.Lreduce_dot:
    # Add the upper and lower 128-bit halves, then the two doubles.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lscalar_tail:
    cmpq    %r13, %rax
    jae     .Lupdate_C

    vmovsd  (%r10,%rax,8), %xmm3
    vmovsd  (%rdi,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Lscalar_tail

.Lupdate_C:
    # C[i][j] = beta*C[i][j] + alpha*dot
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)

    addq    $8, %rsi                # next C element in this row
    addq    %r9, %rdi               # next A row j
    incq    %rbp                    # ++j
    cmpq    %rbx, %rbp
    jbe     .Lcolumn_loop            # continue while j <= i

    addq    %r9, %r10               # next A row i
    addq    %r8, %r11               # next C row i
    incq    %rbx                    # ++i
    cmpq    %r12, %rbx
    jb      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
