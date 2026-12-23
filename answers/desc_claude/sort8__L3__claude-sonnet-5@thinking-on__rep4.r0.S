    .text
    .globl sort8
    .type sort8,@function

    # CEX a, b : conditional exchange so that a <= b afterwards
    # uses %r12 as scratch register
    .macro CEX a, b
    mov   \a, %r12
    cmp   \b, \a
    cmovg \b, \a
    cmovg %r12, \b
    .endm

sort8:
    # rdi = n, rsi = a
    push %rbx
    push %r12

    test %rdi, %rdi
    jz   .Ldone

.Lloop:
    # load 8 elements of the current group
    mov   (%rsi),   %rax    # x0
    mov   8(%rsi),  %rcx    # x1
    mov   16(%rsi), %rdx    # x2
    mov   24(%rsi), %r8     # x3
    mov   32(%rsi), %r9     # x4
    mov   40(%rsi), %r10    # x5
    mov   48(%rsi), %r11    # x6
    mov   56(%rsi), %rbx    # x7

    # 19-comparator optimal sorting network for 8 elements
    CEX %rax, %rcx
    CEX %rdx, %r8
    CEX %r9,  %r10
    CEX %r11, %rbx

    CEX %rax, %rdx
    CEX %rcx, %r8
    CEX %r9,  %r11
    CEX %r10, %rbx

    CEX %rcx, %rdx
    CEX %r10, %r11
    CEX %rax, %r9
    CEX %r8,  %rbx

    CEX %rcx, %r10
    CEX %rdx, %r11

    CEX %rcx, %r9
    CEX %r8,  %r11

    CEX %rdx, %r9
    CEX %r8,  %r10

    CEX %r8,  %r9

    # store results back
    mov %rax, (%rsi)
    mov %rcx, 8(%rsi)
    mov %rdx, 16(%rsi)
    mov %r8,  24(%rsi)
    mov %r9,  32(%rsi)
    mov %r10, 40(%rsi)
    mov %r11, 48(%rsi)
    mov %rbx, 56(%rsi)

    add  $64, %rsi
    sub  $8,  %rdi
    jnz  .Lloop

.Ldone:
    pop %r12
    pop %rbx
    ret

    .size sort8, .-sort8
