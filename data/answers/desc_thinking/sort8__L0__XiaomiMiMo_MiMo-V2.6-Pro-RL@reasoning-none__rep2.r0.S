    .globl sort8
    .type sort8, @function

sort8:
    movq %rsi, %rax
    movq %rdi, %rcx
1:
    cmpq $8, %rcx
    jb 2f

    movq (%rax), %r8
    movq 8(%rax), %r9
    movq 16(%rax), %r10
    movq 24(%rax), %r11
    movq 32(%rax), %r12
    movq 40(%rax), %r13
    movq 48(%rax), %r14
    movq 56(%rax), %r15

    # {0, 1}
    cmpq %r8, %r9
    jge 1f
    xchgq %r8, %r9
1:
    # {2, 3}
    cmpq %r10, %r11
    jge 1f
    xchgq %r10, %r11
1:
    # {4, 5}
    cmpq %r12, %r13
    jge 1f
    xchgq %r12, %r13
1:
    # {6, 7}
    cmpq %r14, %r15
    jge 1f
    xchgq %r14, %r15
1:
    # {0, 2}
    cmpq %r8, %r10
    jge 1f
    xchgq %r8, %r10
1:
    # {1, 3}
    cmpq %r9, %r11
    jge 1f
    xchgq %r9, %r11
1:
    # {4, 6}
    cmpq %r12, %r14
    jge 1f
    xchgq %r12, %r14
1:
    # {5, 7}
    cmpq %r13, %r15
    jge 1f
    xchgq %r13, %r15
1:
    # {1, 2}
    cmpq %r9, %r10
    jge 1f
    xchgq %r9, %r10
1:
    # {5, 6}
    cmpq %r13, %r14
    jge 1f
    xchgq %r13, %r14
1:
    # {0, 4}
    cmpq %r8, %r12
    jge 1f
    xchgq %r8, %r12
1:
    # {3, 7}
    cmpq %r11, %r15
    jge 1f
    xchgq %r11, %r15
1:
    # {1, 5}
    cmpq %r9, %r13
    jge 1f
    xchgq %r9, %r13
1:
    # {2, 6}
    cmpq %r10, %r14
    jge 1f
    xchgq %r10, %r14
1:
    # {1, 4}
    cmpq %r9, %r12
    jge 1f
    xchgq %r9, %r12
1:
    # {3, 6}
    cmpq %r11, %r14
    jge 1f
    xchgq %r11, %r14
1:
    # {2, 4}
    cmpq %r10, %r12
    jge 1f
    xchgq %r10, %r12
1:
    # {3, 5}
    cmpq %r11, %r13
    jge 1f
    xchgq %r11, %r13
1:
    # {3, 4}
    cmpq %r11, %r12
    jge 1f
    xchgq %r11, %r12
1:
    movq %r8, (%rax)
    movq %r9, 8(%rax)
    movq %r10, 16(%rax)
    movq %r11, 24(%rax)
    movq %r12, 32(%rax)
    movq %r13, 40(%rax)
    movq %r14, 48(%rax)
    movq %r15, 56(%rax)

    addq $64, %rax
    subq $8, %rcx
    jmp 1b

2:
    ret
    .size sort8, .-sort8
