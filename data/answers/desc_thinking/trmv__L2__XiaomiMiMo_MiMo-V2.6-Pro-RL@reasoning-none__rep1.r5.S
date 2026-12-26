    .text
    .globl trmv
    .type trmv, @function
trmv:
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r8           # r8 = n
    movq    %rsi, %r9           # r9 = L
    movq    %rdx, %r10          # r10 = x
    movq    %rcx, %r11          # r11 = y

    xorl    %eax, %eax          # i = 0 (counter for row loop)

.Lrow_loop:
    cmpq    %r8, %rax
    jge     .Ldone

    # Compute row pointer: &L[i][0] = L + (i*n)*8
    movq    %rax, %rbx
    imulq   %r8, %rbx           # rbx = i*n
    leaq    (%r9, %rbx, 8), %rsi   # rsi = &L[i][0]

    movq    %rax, %rcx
    incq    %rcx                # rcx = i + 1

    movq    %r10, %rdx          # rdx = x (walked)

    vxorpd  %xmm0, %xmm0, %xmm0   # acc = 0.0

.Ldot_loop:
    vmovsd  (%rsi), %xmm8
    vmulsd  (%rdx), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ldot_loop

    vmovsd  %xmm0, (%r11, %rax, 8)

    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
