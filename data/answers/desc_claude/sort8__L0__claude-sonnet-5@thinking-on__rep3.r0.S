# sort8: sort array of longs in groups of 8 using a fixed sorting network
# void sort8(long n, long *a)
# n in %rdi, a in %rsi

.globl sort8
.type sort8,@function

sort8:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # end = a + n*8  (end pointer, exclusive)
    leaq (%rsi, %rdi, 8), %rax
    movq %rsi, %rdx          # rdx = current group pointer

.Lloop:
    cmpq %rax, %rdx
    jge .Ldone

    movq 0(%rdx), %r8
    movq 8(%rdx), %r9
    movq 16(%rdx), %r10
    movq 24(%rdx), %r11
    movq 32(%rdx), %r12
    movq 40(%rdx), %r13
    movq 48(%rdx), %r14
    movq 56(%rdx), %r15

    # (0,1)
    movq %r8, %rbx
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovg %rbx, %r9

    # (2,3)
    movq %r10, %rbx
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rbx, %r11

    # (4,5)
    movq %r12, %rbx
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovg %rbx, %r13

    # (6,7)
    movq %r14, %rbx
    cmpq %r15, %r14
    cmovg %r15, %r14
    cmovg %rbx, %r15

    # (0,2)
    movq %r8, %rbx
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovg %rbx, %r10

    # (1,3)
    movq %r9, %rbx
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovg %rbx, %r11

    # (4,6)
    movq %r12, %rbx
    cmpq %r14, %r12
    cmovg %r14, %r12
    cmovg %rbx, %r14

    # (5,7)
    movq %r13, %rbx
    cmpq %r15, %r13
    cmovg %r15, %r13
    cmovg %rbx, %r15

    # (1,2)
    movq %r9, %rbx
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovg %rbx, %r10

    # (5,6)
    movq %r13, %rbx
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovg %rbx, %r14

    # (0,4)
    movq %r8, %rbx
    cmpq %r12, %r8
    cmovg %r12, %r8
    cmovg %rbx, %r12

    # (3,7)
    movq %r11, %rbx
    cmpq %r15, %r11
    cmovg %r15, %r11
    cmovg %rbx, %r15

    # (1,5)
    movq %r9, %rbx
    cmpq %r13, %r9
    cmovg %r13, %r9
    cmovg %rbx, %r13

    # (2,6)
    movq %r10, %rbx
    cmpq %r14, %r10
    cmovg %r14, %r10
    cmovg %rbx, %r14

    # (1,4)
    movq %r9, %rbx
    cmpq %r12, %r9
    cmovg %r12, %r9
    cmovg %rbx, %r12

    # (3,6)
    movq %r11, %rbx
    cmpq %r14, %r11
    cmovg %r14, %r11
    cmovg %rbx, %r14

    # (2,4)
    movq %r10, %rbx
    cmpq %r12, %r10
    cmovg %r12, %r10
    cmovg %rbx, %r12

    # (3,5)
    movq %r11, %rbx
    cmpq %r13, %r11
    cmovg %r13, %r11
    cmovg %rbx, %r13

    # (3,4)
    movq %r11, %rbx
    cmpq %r12, %r11
    cmovg %r12, %r11
    cmovg %rbx, %r12

    movq %r8, 0(%rdx)
    movq %r9, 8(%rdx)
    movq %r10, 16(%rdx)
    movq %r11, 24(%rdx)
    movq %r12, 32(%rdx)
    movq %r13, 40(%rdx)
    movq %r14, 48(%rdx)
    movq %r15, 56(%rdx)

    addq $64, %rdx
    jmp .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size sort8,.-sort8
