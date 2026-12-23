    .text
    .globl sort8

.macro CMPXCHG64 a, b
    mov \a, %rax
    mov \b, %rdx
    cmp %rdx, \a
    cmovg %rdx, \a
    cmovg %rax, \b
.endm

sort8:
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rcx
    shr $3, %rcx

.Lloop:
    movq  (%rsi), %r8
    movq  8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # 19-comparator sorting network for 8 elements
    CMPXCHG64 %r8, %r9
    CMPXCHG64 %r10, %r11
    CMPXCHG64 %r12, %r13
    CMPXCHG64 %r14, %r15
    CMPXCHG64 %r8, %r10
    CMPXCHG64 %r9, %r11
    CMPXCHG64 %r12, %r14
    CMPXCHG64 %r13, %r15
    CMPXCHG64 %r9, %r10
    CMPXCHG64 %r13, %r14
    CMPXCHG64 %r8, %r12
    CMPXCHG64 %r11, %r15
    CMPXCHG64 %r9, %r13
    CMPXCHG64 %r10, %r14
    CMPXCHG64 %r9, %r12
    CMPXCHG64 %r11, %r14
    CMPXCHG64 %r10, %r12
    CMPXCHG64 %r11, %r13
    CMPXCHG64 %r11, %r12

    movq %r8,   (%rsi)
    movq %r9,  8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    add $64, %rsi
    dec %rcx
    jnz .Lloop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
