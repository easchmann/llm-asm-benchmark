    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Save callee-saved registers.
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve the arguments in longer-lived registers.
    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = m
    movq    %rdx, %r14              # r14 = C
    movq    %rcx, %r15              # r15 = A

    # Row strides in bytes.
    movq    %r12, %rbp
    shlq    $3, %rbp                # rbp = n * 8
    movq    %r13, %rbx
    shlq    $3, %rbx                # rbx = m * 8

    # Largest multiple of four not exceeding m.
    movq    %r13, %rdi
    andq    $-4, %rdi               # rdi = m4

    # Initialize row state: i = 0, A row i = A, C row i = C.
    xorl    %r8d, %r8d
    movq    %r15, %r9
    movq    %r14, %r10

.Lrow_loop:
    # Each row updates columns j = 0 through i.
    xorl    %r11d, %r11d            # j = 0
    movq    %r15, %rax              # rax = A row j, initially A row 0

.Lcolumn_loop:
    # Accumulate dot(A row i, A row j).
    xorl    %ecx, %ecx              # k = 0
    vxorpd  %ymm2, %ymm2, %ymm2

    cmpq    %rdi, %rcx
    jge     .Lreduce_dot

.Lvector_dot_loop:
    vmovupd (%r9, %rcx, 8), %ymm3
    vmovupd (%rax, %rcx, 8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rcx
    cmpq    %rdi, %rcx
    jl      .Lvector_dot_loop

.Lreduce_dot:
    # Sum the four lanes of ymm2 into the low double of xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lscalar_tail_test:
    cmpq    %r13, %rcx
    jge     .Lupdate_c

    vmovsd  (%r9, %rcx, 8), %xmm3
    vmovsd  (%rax, %rcx, 8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rcx
    jmp     .Lscalar_tail_test

.Lupdate_c:
    # C[i,j] = beta * C[i,j] + alpha * dot.
    vmulsd  %xmm0, %xmm2, %xmm5
    vmovsd  (%r10, %r11, 8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10, %r11, 8)

    incq    %r11                    # ++j
    addq    %rbx, %rax              # advance A row j
    cmpq    %r8, %r11
    jle     .Lcolumn_loop           # continue while j <= i

    incq    %r8                     # ++i
    addq    %rbx, %r9               # advance A row i
    addq    %rbp, %r10              # advance C row i
    cmpq    %r12, %r8
    jl      .Lrow_loop

    vzeroupper

    # Restore callee-saved registers.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
