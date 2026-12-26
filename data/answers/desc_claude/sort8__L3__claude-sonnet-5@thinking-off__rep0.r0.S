.globl sort8
.text
sort8:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    xorq %rcx, %rcx

.Lloop:
    cmpq %rdi, %rcx
    jge .Ldone

    leaq (%rsi,%rcx,8), %rax

    movq 0(%rax), %r8
    movq 8(%rax), %r9
    movq 16(%rax), %r10
    movq 24(%rax), %r11
    movq 32(%rax), %r12
    movq 40(%rax), %r13
    movq 48(%rax), %r14
    movq 56(%rax), %r15

    movq %r8, %rdx
    cmpq %r9, %r8
    cmovgq %r9, %r8
    cmovgq %rdx, %r9

    movq %r10, %rdx
    cmpq %r11, %r10
    cmovgq %r11, %r10
    cmovgq %rdx, %r11

    movq %r12, %rdx
    cmpq %r13, %r12
    cmovgq %r13, %r12
    cmovgq %rdx, %r13

    movq %r14, %rdx
    cmpq %r15, %r14
    cmovgq %r15, %r14
    cmovgq %rdx, %r15

    movq %r8, %rdx
    cmpq %r10, %r8
    cmovgq %r10, %r8
    cmovgq %rdx, %r10

    movq %r9, %rdx
    cmpq %r11, %r9
    cmovgq %r11, %r9
    cmovgq %rdx, %r11

    movq %r12, %rdx
    cmpq %r14, %r12
    cmovgq %r14, %r12
    cmovgq %rdx, %r14

    movq %r13, %rdx
    cmpq %r15, %r13
    cmovgq %r15, %r13
    cmovgq %rdx, %r15

    movq %r9, %rdx
    cmpq %r10, %r9
    cmovgq %r10, %r9
    cmovgq %rdx, %r10

    movq %r13, %rdx
    cmpq %r14, %r13
    cmovgq %r14, %r13
    cmovgq %rdx, %r14

    movq %r8, %rdx
    cmpq %r12, %r8
    cmovgq %r12, %r8
    cmovgq %rdx, %r12

    movq %r11, %rdx
    cmpq %r15, %r11
    cmovgq %r15, %r11
    cmovgq %rdx, %r15

    movq %r9, %rdx
    cmpq %r13, %r9
    cmovgq %r13, %r9
    cmovgq %rdx, %r13

    movq %r10, %rdx
    cmpq %r14, %r10
    cmovgq %r14, %r10
    cmovgq %rdx, %r14

    movq %r9, %rdx
    cmpq %r12, %r9
    cmovgq %r12, %r9
    cmovgq %rdx, %r12

    movq %r11, %rdx
    cmpq %r14, %r11
    cmovgq %r14, %r11
    cmovgq %rdx, %r14

    movq %r10, %rdx
    cmpq %r12, %r10
    cmovgq %r12, %r10
    cmovgq %rdx, %r12

    movq %r11, %rdx
    cmpq %r13, %r11
    cmovgq %r13, %r11
    cmovgq %rdx, %r13

    movq %r11, %rdx
    cmpq %r12, %r11
    cmovgq %r12, %r11
    cmovgq %rdx, %r12

    movq %r8, 0(%rax)
    movq %r9, 8(%rax)
    movq %r10, 16(%rax)
    movq %r11, 24(%rax)
    movq %r12, 32(%rax)
    movq %r13, 40(%rax)
    movq %r14, 48(%rax)
    movq %r15, 56(%rax)

    addq $8, %rcx
    jmp .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
