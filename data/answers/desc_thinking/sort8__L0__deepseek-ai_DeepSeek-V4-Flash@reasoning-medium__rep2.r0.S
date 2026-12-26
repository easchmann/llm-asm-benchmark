.text
.globl sort8
sort8:
    pushq %rbp
    pushq %rbx
    pushq %r14

    movq %rsi, %rbp          # current pointer = a
    movq %rdi, %rax          # temp = n
    shlq $3, %rax            # n * 8
    addq %rsi, %rax          # end = a + n*8
    movq %rax, %rbx          # end pointer

.Lblock:
    cmpq %rbx, %rbp
    jae .Ldone

    # Load 8 longs from memory
    movq 0(%rbp), %rdi
    movq 8(%rbp), %rsi
    movq 16(%rbp), %rdx
    movq 24(%rbp), %rcx
    movq 32(%rbp), %r8
    movq 40(%rbp), %r9
    movq 48(%rbp), %r10
    movq 56(%rbp), %r11

    # Sorting network: 19 compare-exchanges
    # (0,1)
    movq %rdi, %r14
    cmpq %rsi, %r14
    cmovg %rsi, %rdi
    cmovg %r14, %rsi

    # (2,3)
    movq %rdx, %r14
    cmpq %rcx, %r14
    cmovg %rcx, %rdx
    cmovg %r14, %rcx

    # (4,5)
    movq %r8, %r14
    cmpq %r9, %r14
    cmovg %r9, %r8
    cmovg %r14, %r9

    # (6,7)
    movq %r10, %r14
    cmpq %r11, %r14
    cmovg %r11, %r10
    cmovg %r14, %r11

    # (0,2)
    movq %rdi, %r14
    cmpq %rdx, %r14
    cmovg %rdx, %rdi
    cmovg %r14, %rdx

    # (1,3)
    movq %rsi, %r14
    cmpq %rcx, %r14
    cmovg %rcx, %rsi
    cmovg %r14, %rcx

    # (4,6)
    movq %r8, %r14
    cmpq %r10, %r14
    cmovg %r10, %r8
    cmovg %r14, %r10

    # (5,7)
    movq %r9, %r14
    cmpq %r11, %r14
    cmovg %r11, %r9
    cmovg %r14, %r11

    # (1,2)
    movq %rsi, %r14
    cmpq %rdx, %r14
    cmovg %rdx, %rsi
    cmovg %r14, %rdx

    # (5,6)
    movq %r9, %r14
    cmpq %r10, %r14
    cmovg %r10, %r9
    cmovg %r14, %r10

    # (0,4)
    movq %rdi, %r14
    cmpq %r8, %r14
    cmovg %r8, %rdi
    cmovg %r14, %r8

    # (3,7)
    movq %rcx, %r14
    cmpq %r11, %r14
    cmovg %r11, %rcx
    cmovg %r14, %r11

    # (1,5)
    movq %rsi, %r14
    cmpq %r9, %r14
    cmovg %r9, %rsi
    cmovg %r14, %r9

    # (2,6)
    movq %rdx, %r14
    cmpq %r10, %r14
    cmovg %r10, %rdx
    cmovg %r14, %r10

    # (1,4)
    movq %rsi, %r14
    cmpq %r8, %r14
    cmovg %r8, %rsi
    cmovg %r14, %r8

    # (3,6)
    movq %rcx, %r14
    cmpq %r10, %r14
    cmovg %r10, %rcx
    cmovg %r14, %r10

    # (2,4)
    movq %rdx, %r14
    cmpq %r8, %r14
    cmovg %r8, %rdx
    cmovg %r14, %r8

    # (3,5)
    movq %rcx, %r14
    cmpq %r9, %r14
    cmovg %r9, %rcx
    cmovg %r14, %r9

    # (3,4)
    movq %rcx, %r14
    cmpq %r8, %r14
    cmovg %r8, %rcx
    cmovg %r14, %r8

    # Store back 8 longs
    movq %rdi, 0(%rbp)
    movq %rsi, 8(%rbp)
    movq %rdx, 16(%rbp)
    movq %rcx, 24(%rbp)
    movq %r8, 32(%rbp)
    movq %r9, 40(%rbp)
    movq %r10, 48(%rbp)
    movq %r11, 56(%rbp)

    addq $64, %rbp
    jmp .Lblock

.Ldone:
    popq %r14
    popq %rbx
    popq %rbp
    ret
