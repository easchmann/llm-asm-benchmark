.text
.globl sort8
sort8:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = a
    movq %rsi, %rax          # rax = current block pointer
    leaq (%rsi,%rdi,8), %r9  # r9 = a + n*8 (end pointer)

.Lloop:
    cmpq %r9, %rax
    jae .Ldone

    # Load 8 elements into registers
    movq 0(%rax), %rbx   # v0
    movq 8(%rax), %r12   # v1
    movq 16(%rax), %r13  # v2
    movq 24(%rax), %r14  # v3
    movq 32(%rax), %r15  # v4
    movq 40(%rax), %r10  # v5
    movq 48(%rax), %r11  # v6
    movq 56(%rax), %rcx  # v7

    # ---- sorting network comparators (NET) ----
    # pair (0,1)
    movq %rbx, %rdx
    cmpq %r12, %rbx
    cmovg %r12, %rbx
    cmovg %rdx, %r12

    # pair (2,3)
    movq %r13, %rdx
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovg %rdx, %r14

    # pair (4,5)
    movq %r15, %rdx
    cmpq %r10, %r15
    cmovg %r10, %r15
    cmovg %rdx, %r10

    # pair (6,7)
    movq %r11, %rdx
    cmpq %rcx, %r11
    cmovg %rcx, %r11
    cmovg %rdx, %rcx

    # pair (0,2)
    movq %rbx, %rdx
    cmpq %r13, %rbx
    cmovg %r13, %rbx
    cmovg %rdx, %r13

    # pair (1,3)
    movq %r12, %rdx
    cmpq %r14, %r12
    cmovg %r14, %r12
    cmovg %rdx, %r14

    # pair (4,6)
    movq %r15, %rdx
    cmpq %r11, %r15
    cmovg %r11, %r15
    cmovg %rdx, %r11

    # pair (5,7)
    movq %r10, %rdx
    cmpq %rcx, %r10
    cmovg %rcx, %r10
    cmovg %rdx, %rcx

    # pair (1,2)
    movq %r12, %rdx
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovg %rdx, %r13

    # pair (5,6)
    movq %r10, %rdx
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rdx, %r11

    # pair (0,4)
    movq %rbx, %rdx
    cmpq %r15, %rbx
    cmovg %r15, %rbx
    cmovg %rdx, %r15

    # pair (3,7)
    movq %r14, %rdx
    cmpq %rcx, %r14
    cmovg %rcx, %r14
    cmovg %rdx, %rcx

    # pair (1,5)
    movq %r12, %rdx
    cmpq %r10, %r12
    cmovg %r10, %r12
    cmovg %rdx, %r10

    # pair (2,6)
    movq %r13, %rdx
    cmpq %r11, %r13
    cmovg %r11, %r13
    cmovg %rdx, %r11

    # pair (1,4)
    movq %r12, %rdx
    cmpq %r15, %r12
    cmovg %r15, %r12
    cmovg %rdx, %r15

    # pair (3,6)
    movq %r14, %rdx
    cmpq %r11, %r14
    cmovg %r11, %r14
    cmovg %rdx, %r11

    # pair (2,4)
    movq %r13, %rdx
    cmpq %r15, %r13
    cmovg %r15, %r13
    cmovg %rdx, %r15

    # pair (3,5)
    movq %r14, %rdx
    cmpq %r10, %r14
    cmovg %r10, %r14
    cmovg %rdx, %r10

    # pair (3,4)
    movq %r14, %rdx
    cmpq %r15, %r14
    cmovg %r15, %r14
    cmovg %rdx, %r15

    # Store sorted block
    movq %rbx, 0(%rax)
    movq %r12, 8(%rax)
    movq %r13, 16(%rax)
    movq %r14, 24(%rax)
    movq %r15, 32(%rax)
    movq %r10, 40(%rax)
    movq %r11, 48(%rax)
    movq %rcx, 56(%rax)

    addq $64, %rax
    jmp .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
