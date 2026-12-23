.code64
.globl sort8
.type sort8, @function

sort8:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx
    shrq $3, %rcx
    jz .Ldone

.Lloop:
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Stage 1: (0,1)asc (2,3)desc (4,5)asc (6,7)desc
    cmpq %r9, %r8
    movq %r8, %rbx
    cmovg %r9, %r8
    cmovg %rbx, %r9

    cmpq %r11, %r10
    movq %r10, %rbx
    cmovl %r11, %r10
    cmovl %rbx, %r11

    cmpq %r13, %r12
    movq %r12, %rbx
    cmovg %r13, %r12
    cmovg %rbx, %r13

    cmpq %r15, %r14
    movq %r14, %rbx
    cmovl %r15, %r14
    cmovl %rbx, %r15

    # Stage 2: (0,2)asc (1,3)asc (4,6)desc (5,7)desc
    cmpq %r10, %r8
    movq %r8, %rbx
    cmovg %r10, %r8
    cmovg %rbx, %r10

    cmpq %r11, %r9
    movq %r9, %rbx
    cmovg %r11, %r9
    cmovg %rbx, %r11

    cmpq %r14, %r12
    movq %r12, %rbx
    cmovl %r14, %r12
    cmovl %rbx, %r14

    cmpq %r15, %r13
    movq %r13, %rbx
    cmovl %r15, %r13
    cmovl %rbx, %r15

    # Stage 3: (0,1)asc (2,3)asc (4,5)desc (6,7)desc
    cmpq %r9, %r8
    movq %r8, %rbx
    cmovg %r9, %r8
    cmovg %rbx, %r9

    cmpq %r11, %r10
    movq %r10, %rbx
    cmovg %r11, %r10
    cmovg %rbx, %r11

    cmpq %r13, %r12
    movq %r12, %rbx
    cmovl %r13, %r12
    cmovl %rbx, %r13

    cmpq %r15, %r14
    movq %r14, %rbx
    cmovl %r15, %r14
    cmovl %rbx, %r15

    # Stage 4: (0,4)asc (1,5)asc (2,6)asc (3,7)asc
    cmpq %r12, %r8
    movq %r8, %rbx
    cmovg %r12, %r8
    cmovg %rbx, %r12

    cmpq %r13, %r9
    movq %r9, %rbx
    cmovg %r13, %r9
    cmovg %rbx, %r13

    cmpq %r14, %r10
    movq %r10, %rbx
    cmovg %r14, %r10
    cmovg %rbx, %r14

    cmpq %r15, %r11
    movq %r11, %rbx
    cmovg %r15, %r11
    cmovg %rbx, %r15

    # Stage 5: (0,2)asc (1,3)asc (4,6)asc (5,7)asc
    cmpq %r10, %r8
    movq %r8, %rbx
    cmovg %r10, %r8
    cmovg %rbx, %r10

    cmpq %r11, %r9
    movq %r9, %rbx
    cmovg %r11, %r9
    cmovg %rbx, %r11

    cmpq %r14, %r12
    movq %r12, %rbx
    cmovg %r14, %r12
    cmovg %rbx, %r14

    cmpq %r15, %r13
    movq %r13, %rbx
    cmovg %r15, %r13
    cmovg %rbx, %r15

    # Stage 6: (0,1)asc (2,3)asc (4,5)asc (6,7)asc
    cmpq %r9, %r8
    movq %r8, %rbx
    cmovg %r9, %r8
    cmovg %rbx, %r9

    cmpq %r11, %r10
    movq %r10, %rbx
    cmovg %r11, %r10
    cmovg %rbx, %r11

    cmpq %r13, %r12
    movq %r12, %rbx
    cmovg %r13, %r12
    cmovg %rbx, %r13

    cmpq %r15, %r14
    movq %r14, %rbx
    cmovg %r15, %r14
    cmovg %rbx, %r15

    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi
    decq %rcx
    jnz .Lloop
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size sort8, .-sort8
