    .globl sort8
    .type sort8, @function

sort8:
    # %rdi = n, %rsi = a
    movq %rsi, %r8
    movq %rdi, %rcx

.p2align 4
.Lgroup:
    testq %rcx, %rcx
    jle .Ldone

    movq (%r8), %rax
    movq 8(%r8), %r9
    movq 16(%r8), %r10
    movq 24(%r8), %r11
    movq 32(%r8), %rdx
    movq 40(%r8), %rsi
    movq 48(%r8), %rdi
    movq 56(%r8), %r12

    # ref register map:
    #   v0=%rax v1=%r9 v2=%r10 v3=%r11 v4=%rdx v5=%rsi v6=%rdi v7=%r12

    # {0,1}
    cmpq %rax, %r9
    jge 1f
    xchgq %rax, %r9
1:
    # {2,3}
    cmpq %r10, %r11
    jge 1f
    xchgq %r10, %r11
1:
    # {4,5}
    cmpq %rdx, %rsi
    jge 1f
    xchgq %rdx, %rsi
1:
    # {6,7}
    cmpq %rdi, %r12
    jge 1f
    xchgq %rdi, %r12
1:
    # {0,2}
    cmpq %rax, %r10
    jge 1f
    xchgq %rax, %r10
1:
    # {1,3}
    cmpq %r9, %r11
    jge 1f
    xchgq %r9, %r11
1:
    # {4,6}
    cmpq %rdx, %rdi
    jge 1f
    xchgq %rdx, %rdi
1:
    # {5,7}
    cmpq %rsi, %r12
    jge 1f
    xchgq %rsi, %r12
1:
    # {1,2}
    cmpq %r9, %r10
    jge 1f
    xchgq %r9, %r10
1:
    # {5,6}
    cmpq %rsi, %rdi
    jge 1f
    xchgq %rsi, %rdi
1:
    # {0,4}
    cmpq %rax, %rdx
    jge 1f
    xchgq %rax, %rdx
1:
    # {3,7}
    cmpq %r11, %r12
    jge 1f
    xchgq %r11, %r12
1:
    # {1,5}
    cmpq %r9, %rsi
    jge 1f
    xchgq %r9, %rsi
1:
    # {2,6}
    cmpq %r10, %rdi
    jge 1f
    xchgq %r10, %rdi
1:
    # {1,4}
    cmpq %r9, %rdx
    jge 1f
    xchgq %r9, %rdx
1:
    # {3,6}
    cmpq %r11, %rdi
    jge 1f
    xchgq %r11, %rdi
1:
    # {2,4}
    cmpq %r10, %rdx
    jge 1f
    xchgq %r10, %rdx
1:
    # {3,5}
    cmpq %r11, %rsi
    jge 1f
    xchgq %r11, %rsi
1:
    # {3,4}
    cmpq %r11, %rdx
    jge 1f
    xchgq %r11, %rdx
1:
    movq %rax, (%r8)
    movq %r9, 8(%r8)
    movq %r10, 16(%r8)
    movq %r11, 24(%r8)
    movq %rdx, 32(%r8)
    movq %rsi, 40(%r8)
    movq %rdi, 48(%r8)
    movq %r12, 56(%r8)

    addq $64, %r8
    subq $8, %rcx
    jmp .Lgroup

.Ldone:
    ret
    .size sort8, .-sort8
