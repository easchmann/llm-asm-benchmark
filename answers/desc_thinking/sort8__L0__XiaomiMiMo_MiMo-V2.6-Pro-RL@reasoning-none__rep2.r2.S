    .globl sort8
    .type sort8, @function

sort8:
    pushq %r12

    .p2align 4
.Lgroup:
    testq %rdi, %rdi
    jle .Ldone

    movq (%rsi), %rax
    movq 8(%rsi), %r8
    movq 16(%rsi), %r9
    movq 24(%rsi), %r10
    movq 32(%rsi), %r11
    movq 40(%rsi), %rcx
    movq 48(%rsi), %rdx
    movq 56(%rsi), %r12

    # register map:
    # v0=%rax v1=%r8 v2=%r9 v3=%r10 v4=%r11 v5=%rcx v6=%rdx v7=%r12

    # {0,1}
    cmpq %rax, %r8
    jge 1f
    xchgq %rax, %r8
1:
    # {2,3}
    cmpq %r9, %r10
    jge 1f
    xchgq %r9, %r10
1:
    # {4,5}
    cmpq %r11, %rcx
    jge 1f
    xchgq %r11, %rcx
1:
    # {6,7}
    cmpq %rdx, %r12
    jge 1f
    xchgq %rdx, %r12
1:
    # {0,2}
    cmpq %rax, %r9
    jge 1f
    xchgq %rax, %r9
1:
    # {1,3}
    cmpq %r8, %r10
    jge 1f
    xchgq %r8, %r10
1:
    # {4,6}
    cmpq %r11, %rdx
    jge 1f
    xchgq %r11, %rdx
1:
    # {5,7}
    cmpq %rcx, %r12
    jge 1f
    xchgq %rcx, %r12
1:
    # {1,2}
    cmpq %r8, %r9
    jge 1f
    xchgq %r8, %r9
1:
    # {5,6}
    cmpq %rcx, %rdx
    jge 1f
    xchgq %rcx, %rdx
1:
    # {0,4}
    cmpq %rax, %r11
    jge 1f
    xchgq %rax, %r11
1:
    # {3,7}
    cmpq %r10, %r12
    jge 1f
    xchgq %r10, %r12
1:
    # {1,5}
    cmpq %r8, %rcx
    jge 1f
    xchgq %r8, %rcx
1:
    # {2,6}
    cmpq %r9, %rdx
    jge 1f
    xchgq %r9, %rdx
1:
    # {1,4}
    cmpq %r8, %r11
    jge 1f
    xchgq %r8, %r11
1:
    # {3,6}
    cmpq %r10, %rdx
    jge 1f
    xchgq %r10, %rdx
1:
    # {2,4}
    cmpq %r9, %r11
    jge 1f
    xchgq %r9, %r11
1:
    # {3,5}
    cmpq %r10, %rcx
    jge 1f
    xchgq %r10, %rcx
1:
    # {3,4}
    cmpq %r10, %r11
    jge 1f
    xchgq %r10, %r11
1:

    movq %rax, (%rsi)
    movq %r8, 8(%rsi)
    movq %r9, 16(%rsi)
    movq %r10, 24(%rsi)
    movq %r11, 32(%rsi)
    movq %rcx, 40(%rsi)
    movq %rdx, 48(%rsi)
    movq %r12, 56(%rsi)

    addq $64, %rsi
    subq $8, %rdi
    jmp .Lgroup

.Ldone:
    popq %r12
    ret
    .size sort8, .-sort8
