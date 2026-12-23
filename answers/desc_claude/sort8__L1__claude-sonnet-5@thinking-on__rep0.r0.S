    .text
    .globl sort8
    .type sort8,@function

    # CSWAP a, b : ensures (a,b) <= in ascending order
    # i.e. after macro: a = min(a,b), b = max(a,b)
    .macro CSWAP a, b
    mov   \a, %rax
    cmp   \b, \a
    cmovg \b, \a
    cmovg %rax, \b
    .endm

sort8:
    # rdi = n, rsi = a
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rcx
    shr $3, %rcx
    test %rcx, %rcx
    jz  .Ldone

.Lloop:
    mov   (%rsi), %r8
    mov  8(%rsi), %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    # Layer 1
    CSWAP %r8,  %r10
    CSWAP %r9,  %r11
    CSWAP %r12, %r14
    CSWAP %r13, %r15

    # Layer 2
    CSWAP %r8,  %r12
    CSWAP %r9,  %r13
    CSWAP %r10, %r14
    CSWAP %r11, %r15

    # Layer 3
    CSWAP %r8,  %r9
    CSWAP %r10, %r11
    CSWAP %r12, %r13
    CSWAP %r14, %r15

    # Layer 4
    CSWAP %r10, %r12
    CSWAP %r11, %r13

    # Layer 5
    CSWAP %r9,  %r12
    CSWAP %r11, %r14

    # Layer 6
    CSWAP %r9,  %r10
    CSWAP %r11, %r12
    CSWAP %r13, %r14

    mov %r8,   (%rsi)
    mov %r9,  8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

    .size sort8, .-sort8
