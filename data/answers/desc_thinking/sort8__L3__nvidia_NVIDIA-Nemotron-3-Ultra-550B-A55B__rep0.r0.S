.section .text
.globl sort8
.type sort8, @function
sort8:
    # Save callee-saved registers that we use for data
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments: n in %rdi, a in %rsi
    movq %rdi, %rcx          # %rcx = n
    movq %rsi, %rdx          # %rdx = a
    shrq $3, %rcx            # %rcx = n / 8 (number of groups)
    testq %rcx, %rcx
    jz .Ldone

.Lloop:
    # Load 8 elements (64 bytes) from memory into registers
    movq (%rdx), %r8
    movq 8(%rdx), %r9
    movq 16(%rdx), %r10
    movq 24(%rdx), %r11
    movq 32(%rdx), %r12
    movq 40(%rdx), %r13
    movq 48(%rdx), %r14
    movq 56(%rdx), %r15

    # --- Sorting network for 8 elements (19 comparators) ---
    # Registers: r8=a0, r9=a1, r10=a2, r11=a3, r12=a4, r13=a5, r14=a6, r15=a7
    # Temporary register for swaps: %rax

    # Stage 1: (0,1) (2,3) (4,5) (6,7)
    cmpq %r9, %r8
    movq %r8, %rax
    cmovg %r9, %r8
    cmovg %rax, %r9

    cmpq %r11, %r10
    movq %r10, %rax
    cmovg %r11, %r10
    cmovg %rax, %r11

    cmpq %r13, %r12
    movq %r12, %rax
    cmovg %r13, %r12
    cmovg %rax, %r13

    cmpq %r15, %r14
    movq %r14, %rax
    cmovg %r15, %r14
    cmovg %rax, %r15

    # Stage 2: (0,2) (1,3) (4,6) (5,7)
    cmpq %r10, %r8
    movq %r8, %rax
    cmovg %r10, %r8
    cmovg %rax, %r10

    cmpq %r11, %r9
    movq %r9, %rax
    cmovg %r11, %r9
    cmovg %rax, %r11

    cmpq %r14, %r12
    movq %r12, %rax
    cmovg %r14, %r12
    cmovg %rax, %r14

    cmpq %r15, %r13
    movq %r13, %rax
    cmovg %r15, %r13
    cmovg %rax, %r15

    # Stage 3: (1,2) (5,6)
    cmpq %r10, %r9
    movq %r9, %rax
    cmovg %r10, %r9
    cmovg %rax, %r10

    cmpq %r14, %r13
    movq %r13, %rax
    cmovg %r14, %r13
    cmovg %rax, %r14

    # Stage 4: (0,4) (1,5) (2,6) (3,7)
    cmpq %r12, %r8
    movq %r8, %rax
    cmovg %r12, %r8
    cmovg %rax, %r12

    cmpq %r13, %r9
    movq %r9, %rax
    cmovg %r13, %r9
    cmovg %rax, %r13

    cmpq %r14, %r10
    movq %r10, %rax
    cmovg %r14, %r10
    cmovg %rax, %r14

    cmpq %r15, %r11
    movq %r11, %rax
    cmovg %r15, %r11
    cmovg %rax, %r15

    # Stage 5: (1,2) (3,4) (5,6)
    cmpq %r10, %r9
    movq %r9, %rax
    cmovg %r10, %r9
    cmovg %rax, %r10

    cmpq %r12, %r11
    movq %r11, %rax
    cmovg %r12, %r11
    cmovg %rax, %r12

    cmpq %r14, %r13
    movq %r13, %rax
    cmovg %r14, %r13
    cmovg %rax, %r14

    # Stage 6: (2,3) (4,5)
    cmpq %r11, %r10
    movq %r10, %rax
    cmovg %r11, %r10
    cmovg %rax, %r11

    cmpq %r13, %r12
    movq %r12, %rax
    cmovg %r13, %r12
    cmovg %rax, %r13

    # Stage 7: (3,4)
    cmpq %r12, %r11
    movq %r11, %rax
    cmovg %r12, %r11
    cmovg %rax, %r12

    # Store sorted elements back to memory
    movq %r8, (%rdx)
    movq %r9, 8(%rdx)
    movq %r10, 16(%rdx)
    movq %r11, 24(%rdx)
    movq %r12, 32(%rdx)
    movq %r13, 40(%rdx)
    movq %r14, 48(%rdx)
    movq %r15, 56(%rdx)

    # Advance to next group
    addq $64, %rdx
    decq %rcx
    jnz .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.size sort8, .-sort8
