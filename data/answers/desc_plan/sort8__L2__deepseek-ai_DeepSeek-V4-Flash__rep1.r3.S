.globl sort8
.type sort8, @function

sort8:
    pushq %r12
    pushq %r13

    movq %rdi, %r12          # r12 = n
    shrq $3, %r12            # r12 = blocks = n/8
    testq %r12, %r12
    jz .Lreturn

    xorl %r13d, %r13d        # r13 = block index = 0
    movq %rsi, %rsi          # rsi = a (already)

.Lloop:
    # Load 8 longs into GPRs
    movq 0(%rsi), %rax
    movq 8(%rsi), %rcx
    movq 16(%rsi), %rdx
    movq 24(%rsi), %r8
    movq 32(%rsi), %r9
    movq 40(%rsi), %r10
    movq 48(%rsi), %r11
    movq 56(%rsi), %rdi      # temporary; will restore later

    # Correct 8-element sorting network (19 comparators)
    # sorted order: rax<=rcx<=rdx<=r8<=r9<=r10<=r11<=rdi

    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq %rcx, %rax
    jle 1f
    xchgq %rax, %rcx
1:
    cmpq %r8, %rdx
    jle 2f
    xchgq %rdx, %r8
2:
    cmpq %r10, %r9
    jle 3f
    xchgq %r9, %r10
3:
    cmpq %rdi, %r11
    jle 4f
    xchgq %r11, %rdi
4:
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq %rdx, %rax
    jle 5f
    xchgq %rax, %rdx
5:
    cmpq %r8, %rcx
    jle 6f
    xchgq %rcx, %r8
6:
    cmpq %r11, %r9
    jle 7f
    xchgq %r9, %r11
7:
    cmpq %rdi, %r10
    jle 8f
    xchgq %r10, %rdi
8:
    # Stage 3: (1,2), (5,6)
    cmpq %rdx, %rcx
    jle 9f
    xchgq %rcx, %rdx
9:
    cmpq %r11, %r10
    jle 10f
    xchgq %r10, %r11
10:
    # Stage 4: (0,4), (1,5), (2,6), (3,7)
    cmpq %r9, %rax
    jle 11f
    xchgq %rax, %r9
11:
    cmpq %r10, %rcx
    jle 12f
    xchgq %rcx, %r10
12:
    cmpq %r11, %rdx
    jle 13f
    xchgq %rdx, %r11
13:
    cmpq %rdi, %r8
    jle 14f
    xchgq %r8, %rdi
14:
    # Stage 5: (3,4)
    cmpq %r9, %r8
    jle 15f
    xchgq %r8, %r9
15:
    # Stage 6: (1,2), (3,4), (5,6)
    cmpq %rdx, %rcx
    jle 16f
    xchgq %rcx, %rdx
16:
    cmpq %r9, %r8
    jle 17f
    xchgq %r8, %r9
17:
    cmpq %r11, %r10
    jle 18f
    xchgq %r10, %r11
18:
    # Stage 7: (0,1), (2,3), (4,5), (6,7) final
    cmpq %rcx, %rax
    jle 19f
    xchgq %rax, %rcx
19:
    cmpq %r8, %rdx
    jle 20f
    xchgq %rdx, %r8
20:
    cmpq %r10, %r9
    jle 21f
    xchgq %r9, %r10
21:
    cmpq %rdi, %r11
    jle 22f
    xchgq %r11, %rdi
22:

    # Store back
    movq %rax, 0(%rsi)
    movq %rcx, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8, 24(%rsi)
    movq %r9, 32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %rdi, 56(%rsi)

    addq $64, %rsi
    incq %r13
    cmpq %r12, %r13
    jl .Lloop

.Lreturn:
    popq %r13
    popq %r12
    ret
.size sort8, .-sort8
