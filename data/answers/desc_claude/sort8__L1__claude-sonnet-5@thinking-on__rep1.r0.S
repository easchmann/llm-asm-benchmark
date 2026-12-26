# sort8: sort each consecutive group of 8 longs in ascending order
# void sort8(long n, long *a)
# System V AMD64 ABI: rdi = n, rsi = a

.macro CMPXCHG a, b
    mov \a, %rax
    cmp \b, \a
    cmovg \b, \a
    cmovg %rax, \b
.endm

.globl sort8
.type sort8,@function
sort8:
    push %r12
    push %r13
    push %r14
    push %r15

.Lloop:
    test %rdi, %rdi
    jle .Ldone

    movq 0(%rsi),  %r8
    movq 8(%rsi),  %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Stage 1
    CMPXCHG %r8,  %r9
    CMPXCHG %r10, %r11
    CMPXCHG %r12, %r13
    CMPXCHG %r14, %r15

    # Stage 2
    CMPXCHG %r8,  %r10
    CMPXCHG %r9,  %r11
    CMPXCHG %r12, %r14
    CMPXCHG %r13, %r15

    # Stage 3
    CMPXCHG %r9,  %r10
    CMPXCHG %r13, %r14
    CMPXCHG %r8,  %r12
    CMPXCHG %r11, %r15

    # Stage 4
    CMPXCHG %r9,  %r13
    CMPXCHG %r10, %r14

    # Stage 5
    CMPXCHG %r9,  %r12
    CMPXCHG %r11, %r14

    # Stage 6
    CMPXCHG %r10, %r12
    CMPXCHG %r11, %r13

    # Stage 7
    CMPXCHG %r11, %r12

    movq %r8,  0(%rsi)
    movq %r9,  8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    add $64, %rsi
    sub $8, %rdi
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
