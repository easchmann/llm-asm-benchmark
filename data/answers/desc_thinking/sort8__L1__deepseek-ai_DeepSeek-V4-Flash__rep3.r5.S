    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    pushq %rbx
    testq %rdi, %rdi
    jz .Ldone

.Lloop:
    # Load all 8 elements into registers
    movq 0(%rsi), %rax
    movq 8(%rsi), %rcx
    movq 16(%rsi), %rdx
    movq 24(%rsi), %r8
    movq 32(%rsi), %r9
    movq 40(%rsi), %r10
    movq 48(%rsi), %r11
    movq 56(%rsi), %rbx

    # Sorting network: Batcher odd-even mergesort for 8 elements (19 compare-exchanges)

    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq %rcx, %rax
    jle 1f
    xchgq %rcx, %rax
1:
    cmpq %r8, %rdx
    jle 1f
    xchgq %r8, %rdx
1:
    cmpq %r10, %r9
    jle 1f
    xchgq %r10, %r9
1:
    cmpq %rbx, %r11
    jle 1f
    xchgq %rbx, %r11
1:

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq %rdx, %rax
    jle 1f
    xchgq %rdx, %rax
1:
    cmpq %r8, %rcx
    jle 1f
    xchgq %r8, %rcx
1:
    cmpq %rbx, %r9
    jle 1f
    xchgq %rbx, %r9
1:
    cmpq %r11, %r10
    jle 1f
    xchgq %r11, %r10
1:

    # Stage 3: (1,2), (5,6)
    cmpq %rdx, %rcx
    jle 1f
    xchgq %rdx, %rcx
1:
    cmpq %rbx, %r10
    jle 1f
    xchgq %rbx, %r10
1:

    # Stage 4: (0,4), (1,5), (2,6), (3,7)
    cmpq %r9, %rax
    jle 1f
    xchgq %r9, %rax
1:
    cmpq %r10, %rcx
    jle 1f
    xchgq %r10, %rcx
1:
    cmpq %rbx, %rdx
    jle 1f
    xchgq %rbx, %rdx
1:
    cmpq %r11, %r8
    jle 1f
    xchgq %r11, %r8
1:

    # Stage 5: (2,4), (3,5)
    cmpq %r9, %rdx
    jle 1f
    xchgq %r9, %rdx
1:
    cmpq %r10, %r8
    jle 1f
    xchgq %r10, %r8
1:

    # Stage 6: (1,2), (3,4), (5,6)
    cmpq %rdx, %rcx
    jle 1f
    xchgq %rdx, %rcx
1:
    cmpq %r9, %r8
    jle 1f
    xchgq %r9, %r8
1:
    cmpq %rbx, %r10
    jle 1f
    xchgq %rbx, %r10
1:

    # Stage 7: (2,3), (4,5)
    cmpq %r8, %rdx
    jle 1f
    xchgq %r8, %rdx
1:
    cmpq %r10, %r9
    jle 1f
    xchgq %r10, %r9
1:

    # Store back sorted values
    movq %rax, 0(%rsi)
    movq %rcx, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8, 24(%rsi)
    movq %r9, 32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %rbx, 56(%rsi)

    # Advance to next group
    addq $64, %rsi
    subq $8, %rdi
    jnz .Lloop

.Ldone:
    popq %rbx
    ret
    .size sort8, .-sort8
