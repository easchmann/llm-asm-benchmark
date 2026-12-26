.text
.globl sort8
.type sort8, @function

sort8:
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = n, rsi = a
    leaq (%rsi,%rdi,8), %rcx   # rcx = end pointer = a + n*8 bytes

.Lloop:
    cmpq %rcx, %rsi
    jae .Ldone

    movq 0(%rsi),  %r8
    movq 8(%rsi),  %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # (0,1)
    movq %r8, %rax
    cmpq %r9, %r8
    cmovgq %r9, %r8
    cmovgq %rax, %r9

    # (2,3)
    movq %r10, %rax
    cmpq %r11, %r10
    cmovgq %r11, %r10
    cmovgq %rax, %r11

    # (4,5)
    movq %r12, %rax
    cmpq %r13, %r12
    cmovgq %r13, %r12
    cmovgq %rax, %r13

    # (6,7)
    movq %r14, %rax
    cmpq %r15, %r14
    cmovgq %r15, %r14
    cmovgq %rax, %r15

    # (0,2)
    movq %r8, %rax
    cmpq %r10, %r8
    cmovgq %r10, %r8
    cmovgq %rax, %r10

    # (1,3)
    movq %r9, %rax
    cmpq %r11, %r9
    cmovgq %r11, %r9
    cmovgq %rax, %r11

    # (4,6)
    movq %r12, %rax
    cmpq %r14, %r12
    cmovgq %r14, %r12
    cmovgq %rax, %r14

    # (5,7)
    movq %r13, %rax
    cmpq %r15, %r13
    cmovgq %r15, %r13
    cmovgq %rax, %r15

    # (1,2)
    movq %r9, %rax
    cmpq %r10, %r9
    cmovgq %r10, %r9
    cmovgq %rax, %r10

    # (5,6)
    movq %r13, %rax
    cmpq %r14, %r13
    cmovgq %r14, %r13
    cmovgq %rax, %r14

    # (0,4)
    movq %r8, %rax
    cmpq %r12, %r8
    cmovgq %r12, %r8
    cmovgq %rax, %r12

    # (3,7)
    movq %r11, %rax
    cmpq %r15, %r11
    cmovgq %r15, %r11
    cmovgq %rax, %r15

    # (1,5)
    movq %r9, %rax
    cmpq %r13, %r9
    cmovgq %r13, %r9
    cmovgq %rax, %r13

    # (2,6)
    movq %r10, %rax
    cmpq %r14, %r10
    cmovgq %r14, %r10
    cmovgq %rax, %r14

    # (1,4)
    movq %r9, %rax
    cmpq %r12, %r9
    cmovgq %r12, %r9
    cmovgq %rax, %r12

    # (3,6)
    movq %r11, %rax
    cmpq %r14, %r11
    cmovgq %r14, %r11
    cmovgq %rax, %r14

    # (2,4)
    movq %r10, %rax
    cmpq %r12, %r10
    cmovgq %r12, %r10
    cmovgq %rax, %r12

    # (3,5)
    movq %r11, %rax
    cmpq %r13, %r11
    cmovgq %r13, %r11
    cmovgq %rax, %r13

    # (3,4)
    movq %r11, %rax
    cmpq %r12, %r11
    cmovgq %r12, %r11
    cmovgq %rax, %r12

    movq %r8,  0(%rsi)
    movq %r9,  8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
