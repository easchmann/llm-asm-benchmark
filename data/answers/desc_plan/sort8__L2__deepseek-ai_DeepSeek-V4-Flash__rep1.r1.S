.globl sort8
.type sort8, @function

sort8:
    pushq %r12
    pushq %r13
    pushq %rbx

    # rdi = n, rsi = a
    # blocks = n / 8
    movq %rdi, %r12
    shrq $3, %r12

    testq %r12, %r12
    jz .Lreturn

    xorl %r13d, %r13d          # loop counter

.Lloop:
    # Load 8 values into registers
    movq 0(%rsi), %rax
    movq 8(%rsi), %rcx
    movq 16(%rsi), %rdx
    movq 24(%rsi), %r8
    movq 32(%rsi), %r9
    movq 40(%rsi), %r10
    movq 48(%rsi), %r11
    movq 56(%rsi), %rbx

    # Sorting network for 8 elements (19 comparators)
    # (0,1)
    cmpq %rcx, %rax
    jle 1f
    xchgq %rax, %rcx
1:
    # (2,3)
    cmpq %r8, %rdx
    jle 2f
    xchgq %rdx, %r8
2:
    # (4,5)
    cmpq %r10, %r9
    jle 3f
    xchgq %r9, %r10
3:
    # (6,7)
    cmpq %rbx, %r11
    jle 4f
    xchgq %r11, %rbx
4:
    # (0,2)
    cmpq %rdx, %rax
    jle 5f
    xchgq %rax, %rdx
5:
    # (1,3)
    cmpq %r8, %rcx
    jle 6f
    xchgq %rcx, %r8
6:
    # (4,6)
    cmpq %r11, %r9
    jle 7f
    xchgq %r9, %r11
7:
    # (5,7)
    cmpq %rbx, %r10
    jle 8f
    xchgq %r10, %rbx
8:
    # (1,2)
    cmpq %rdx, %rcx
    jle 9f
    xchgq %rcx, %rdx
9:
    # (5,6)
    cmpq %r11, %r10
    jle 10f
    xchgq %r10, %r11
10:
    # (0,4)
    cmpq %r9, %rax
    jle 11f
    xchgq %rax, %r9
11:
    # (1,5)
    cmpq %r10, %rcx
    jle 12f
    xchgq %rcx, %r10
12:
    # (2,6)
    cmpq %r11, %rdx
    jle 13f
    xchgq %rdx, %r11
13:
    # (3,7)
    cmpq %rbx, %r8
    jle 14f
    xchgq %r8, %rbx
14:
    # (3,4)
    cmpq %r9, %r8
    jle 15f
    xchgq %r8, %r9
15:
    # (1,2)
    cmpq %rdx, %rcx
    jle 16f
    xchgq %rcx, %rdx
16:
    # (3,4)
    cmpq %r9, %r8
    jle 17f
    xchgq %r8, %r9
17:
    # (5,6)
    cmpq %r11, %r10
    jle 18f
    xchgq %r10, %r11
18:
    # (0,1)
    cmpq %rcx, %rax
    jle 19f
    xchgq %rax, %rcx
19:
    # (2,3)
    cmpq %r8, %rdx
    jle 20f
    xchgq %rdx, %r8
20:
    # (4,5)
    cmpq %r10, %r9
    jle 21f
    xchgq %r9, %r10
21:
    # (6,7)
    cmpq %rbx, %r11
    jle 22f
    xchgq %r11, %rbx
22:

    # Store sorted values back
    movq %rax, 0(%rsi)
    movq %rcx, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8, 24(%rsi)
    movq %r9, 32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %rbx, 56(%rsi)

    addq $64, %rsi
    incq %r13
    cmpq %r12, %r13
    jl .Lloop

.Lreturn:
    popq %rbx
    popq %r13
    popq %r12
    ret
.size sort8, .-sort8
