.section .text
.globl sort8
.type sort8, @function
.align 16
sort8:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # RDI = n, RSI = a
    movq %rdi, %rcx        # rcx = n
    shrq $3, %rcx          # rcx = n / 8
    testq %rcx, %rcx
    je .Lend

.Lloop:
    # Load 8 elements
    movq (%rsi), %rax      # element 0
    movq 8(%rsi), %rdi     # element 1
    movq 16(%rsi), %rdx    # element 2
    movq 24(%rsi), %r8     # element 3
    movq 32(%rsi), %r9     # element 4
    movq 40(%rsi), %r10    # element 5
    movq 48(%rsi), %r11    # element 6
    movq 56(%rsi), %rbx    # element 7

    # Bitonic sorting network for 8 elements (ascending)
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq %rax, %rdi
    movq %rax, %r12
    cmovg %rdi, %rax
    cmovg %r12, %rdi

    cmpq %rdx, %r8
    movq %rdx, %r12
    cmovg %r8, %rdx
    cmovg %r12, %r8

    cmpq %r9, %r10
    movq %r9, %r12
    cmovg %r10, %r9
    cmovg %r12, %r10

    cmpq %r11, %rbx
    movq %r11, %r12
    cmovg %rbx, %r11
    cmovg %r12, %rbx

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq %rax, %rdx
    movq %rax, %r12
    cmovg %rdx, %rax
    cmovg %r12, %rdx

    cmpq %rdi, %r8
    movq %rdi, %r12
    cmovg %r8, %rdi
    cmovg %r12, %r8

    cmpq %r9, %r11
    movq %r9, %r12
    cmovg %r11, %r9
    cmovg %r12, %r11

    cmpq %r10, %rbx
    movq %r10, %r12
    cmovg %rbx, %r10
    cmovg %r12, %rbx

    # Stage 3: (1,2), (5,6)
    cmpq %rdi, %rdx
    movq %rdi, %r12
    cmovg %rdx, %rdi
    cmovg %r12, %rdx

    cmpq %r10, %r11
    movq %r10, %r12
    cmovg %r11, %r10
    cmovg %r12, %r11

    # Stage 4: (0,4), (1,5), (2,6), (3,7)
    cmpq %rax, %r9
    movq %rax, %r12
    cmovg %r9, %rax
    cmovg %r12, %r9

    cmpq %rdi, %r10
    movq %rdi, %r12
    cmovg %r10, %rdi
    cmovg %r12, %r10

    cmpq %rdx, %r11
    movq %rdx, %r12
    cmovg %r11, %rdx
    cmovg %r12, %r11

    cmpq %r8, %rbx
    movq %r8, %r12
    cmovg %rbx, %r8
    cmovg %r12, %rbx

    # Stage 5: (1,2), (3,4), (5,6)
    cmpq %rdi, %rdx
    movq %rdi, %r12
    cmovg %rdx, %rdi
    cmovg %r12, %rdx

    cmpq %r8, %r9
    movq %r8, %r12
    cmovg %r9, %r8
    cmovg %r12, %r9

    cmpq %r10, %r11
    movq %r10, %r12
    cmovg %r11, %r10
    cmovg %r12, %r11

    # Stage 6: (2,4), (3,5)
    cmpq %rdx, %r9
    movq %rdx, %r12
    cmovg %r9, %rdx
    cmovg %r12, %r9

    cmpq %r8, %r10
    movq %r8, %r12
    cmovg %r10, %r8
    cmovg %r12, %r10

    # Stage 7: (3,4)
    cmpq %r8, %r9
    movq %r8, %r12
    cmovg %r9, %r8
    cmovg %r12, %r9

    # Store sorted elements back
    movq %rax, (%rsi)
    movq %rdi, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8, 24(%rsi)
    movq %r9, 32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %rbx, 56(%rsi)

    addq $64, %rsi
    decq %rcx
    jne .Lloop

.Lend:
    popq %r12
    popq %rbx
    ret

.size sort8, .-sort8
