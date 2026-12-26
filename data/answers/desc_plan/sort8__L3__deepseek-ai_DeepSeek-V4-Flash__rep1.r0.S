.globl sort8

sort8:
    # Check for zero n
    testq %rdi, %rdi
    jz .Ldone

    # Save callee-saved registers we will use
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rcx = n / 8
    movq %rdi, %rcx
    shrq $3, %rcx

.Lloop:
    # Load 8 longs from [rsi] into r8..r15
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # ---- Sorting network for 8 elements ----
    # Compare-and-exchange sequence (28 compares)

    # Step 1
    cmpq %r9, %r8
    jle .L1
    xchgq %r8, %r9
.L1:
    cmpq %r11, %r10
    jle .L2
    xchgq %r10, %r11
.L2:
    cmpq %r13, %r12
    jle .L3
    xchgq %r12, %r13
.L3:
    cmpq %r15, %r14
    jle .L4
    xchgq %r14, %r15
.L4:

    # Step 2
    cmpq %r10, %r8
    jle .L5
    xchgq %r8, %r10
.L5:
    cmpq %r12, %r9
    jle .L6
    xchgq %r9, %r12
.L6:
    cmpq %r14, %r11
    jle .L7
    xchgq %r11, %r14
.L7:
    cmpq %r15, %r13
    jle .L8
    xchgq %r13, %r15
.L8:

    # Step 3
    cmpq %r11, %r8
    jle .L9
    xchgq %r8, %r11
.L9:
    cmpq %r13, %r9
    jle .L10
    xchgq %r9, %r13
.L10:
    cmpq %r12, %r10
    jle .L11
    xchgq %r10, %r12
.L11:
    cmpq %r14, %r11
    jle .L12
    xchgq %r11, %r14
.L12:
    cmpq %r15, %r12
    jle .L13
    xchgq %r12, %r15
.L13:

    # Step 4
    cmpq %r9, %r8
    jle .L14
    xchgq %r8, %r9
.L14:
    cmpq %r13, %r10
    jle .L15
    xchgq %r10, %r13
.L15:
    cmpq %r14, %r11
    jle .L16
    xchgq %r11, %r14
.L16:
    cmpq %r15, %r12
    jle .L17
    xchgq %r12, %r15
.L17:

    # Step 5
    cmpq %r10, %r9
    jle .L18
    xchgq %r9, %r10
.L18:
    cmpq %r13, %r11
    jle .L19
    xchgq %r11, %r13
.L19:
    cmpq %r14, %r12
    jle .L20
    xchgq %r12, %r14
.L20:

    # Step 6
    cmpq %r11, %r10
    jle .L21
    xchgq %r10, %r11
.L21:
    cmpq %r13, %r12
    jle .L22
    xchgq %r12, %r13
.L22:

    # Step 7
    cmpq %r12, %r11
    jle .L23
    xchgq %r11, %r12
.L23:

    # Now r8..r15 are sorted ascending

    # Store back
    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    # Advance pointer to next block
    addq $64, %rsi
    decq %rcx
    jnz .Lloop

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12

.Ldone:
    ret
