.section .text
.global sort8
.type sort8, @function
sort8:
    pushq %rbx
    pushq %r12

    movq %rsi, %rbx          # base pointer (a)
    movq %rdi, %rcx          # loop counter (n)

.Lloop:
    # Load 8 elements from (%rbx) into registers
    movq (%rbx), %rax        # v0
    movq 8(%rbx), %rdx       # v1
    movq 16(%rbx), %rsi      # v2
    movq 24(%rbx), %rdi      # v3
    movq 32(%rbx), %r8       # v4
    movq 40(%rbx), %r9       # v5
    movq 48(%rbx), %r10      # v6
    movq 56(%rbx), %r11      # v7

    # Comparator 0: v0, v1
    movq %rax, %r12
    cmpq %rdx, %rax
    cmovg %rdx, %rax
    cmovg %r12, %rdx

    # Comparator 1: v2, v3
    movq %rsi, %r12
    cmpq %rdi, %rsi
    cmovg %rdi, %rsi
    cmovg %r12, %rdi

    # Comparator 2: v4, v5
    movq %r8, %r12
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovg %r12, %r9

    # Comparator 3: v6, v7
    movq %r10, %r12
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %r12, %r11

    # Comparator 4: v0, v2
    movq %rax, %r12
    cmpq %rsi, %rax
    cmovg %rsi, %rax
    cmovg %r12, %rsi

    # Comparator 5: v1, v3
    movq %rdx, %r12
    cmpq %rdi, %rdx
    cmovg %rdi, %rdx
    cmovg %r12, %rdi

    # Comparator 6: v4, v6
    movq %r8, %r12
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovg %r12, %r10

    # Comparator 7: v5, v7
    movq %r9, %r12
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovg %r12, %r11

    # Comparator 8: v1, v2
    movq %rdx, %r12
    cmpq %rsi, %rdx
    cmovg %rsi, %rdx
    cmovg %r12, %rsi

    # Comparator 9: v5, v6
    movq %r9, %r12
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovg %r12, %r10

    # Comparator 10: v0, v4
    movq %rax, %r12
    cmpq %r8, %rax
    cmovg %r8, %rax
    cmovg %r12, %r8

    # Comparator 11: v3, v7
    movq %rdi, %r12
    cmpq %r11, %rdi
    cmovg %r11, %rdi
    cmovg %r12, %r11

    # Comparator 12: v1, v5
    movq %rdx, %r12
    cmpq %r9, %rdx
    cmovg %r9, %rdx
    cmovg %r12, %r9

    # Comparator 13: v2, v6
    movq %rsi, %r12
    cmpq %r10, %rsi
    cmovg %r10, %rsi
    cmovg %r12, %r10

    # Comparator 14: v1, v4
    movq %rdx, %r12
    cmpq %r8, %rdx
    cmovg %r8, %rdx
    cmovg %r12, %r8

    # Comparator 15: v3, v6
    movq %rdi, %r12
    cmpq %r10, %rdi
    cmovg %r10, %rdi
    cmovg %r12, %r10

    # Comparator 16: v2, v4
    movq %rsi, %r12
    cmpq %r8, %rsi
    cmovg %r8, %rsi
    cmovg %r12, %r8

    # Comparator 17: v3, v5
    movq %rdi, %r12
    cmpq %r9, %rdi
    cmovg %r9, %rdi
    cmovg %r12, %r9

    # Comparator 18: v3, v4
    movq %rdi, %r12
    cmpq %r8, %rdi
    cmovg %r8, %rdi
    cmovg %r12, %r8

    # Store sorted elements back
    movq %rax, (%rbx)
    movq %rdx, 8(%rbx)
    movq %rsi, 16(%rbx)
    movq %rdi, 24(%rbx)
    movq %r8, 32(%rbx)
    movq %r9, 40(%rbx)
    movq %r10, 48(%rbx)
    movq %r11, 56(%rbx)

    addq $64, %rbx           # advance to next group of 8
    subq $8, %rcx            # decrement element count
    jnz .Lloop               # loop until all groups processed

    popq %r12
    popq %rbx
    ret
.size sort8, .-sort8
