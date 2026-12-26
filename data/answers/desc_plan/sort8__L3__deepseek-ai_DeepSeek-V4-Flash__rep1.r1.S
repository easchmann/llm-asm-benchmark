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

    # ---------- Correct 8-element sorting network ----------
    # Step 1: (0,1), (2,3), (4,5), (6,7)
    cmpq %r9, %r8
    jle .s1a
    xchgq %r8, %r9
.s1a:
    cmpq %r11, %r10
    jle .s1b
    xchgq %r10, %r11
.s1b:
    cmpq %r13, %r12
    jle .s1c
    xchgq %r12, %r13
.s1c:
    cmpq %r15, %r14
    jle .s1d
    xchgq %r14, %r15
.s1d:

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    cmpq %r10, %r8
    jle .s2a
    xchgq %r8, %r10
.s2a:
    cmpq %r11, %r9
    jle .s2b
    xchgq %r9, %r11
.s2b:
    cmpq %r14, %r12
    jle .s2c
    xchgq %r12, %r14
.s2c:
    cmpq %r15, %r13
    jle .s2d
    xchgq %r13, %r15
.s2d:

    # Step 3: (1,2), (5,6)
    cmpq %r10, %r9
    jle .s3a
    xchgq %r9, %r10
.s3a:
    cmpq %r14, %r13
    jle .s3b
    xchgq %r13, %r14
.s3b:

    # Step 4: (0,4), (1,5), (2,6), (3,7)
    cmpq %r12, %r8
    jle .s4a
    xchgq %r8, %r12
.s4a:
    cmpq %r13, %r9
    jle .s4b
    xchgq %r9, %r13
.s4b:
    cmpq %r14, %r10
    jle .s4c
    xchgq %r10, %r14
.s4c:
    cmpq %r15, %r11
    jle .s4d
    xchgq %r11, %r15
.s4d:

    # Step 5: (1,2), (3,6), (5,6)
    cmpq %r10, %r9
    jle .s5a
    xchgq %r9, %r10
.s5a:
    cmpq %r14, %r11
    jle .s5b
    xchgq %r11, %r14
.s5b:
    cmpq %r14, %r13
    jle .s5c
    xchgq %r13, %r14
.s5c:

    # Step 6: (2,5), (3,4)
    cmpq %r13, %r10
    jle .s6a
    xchgq %r10, %r13
.s6a:
    cmpq %r12, %r11
    jle .s6b
    xchgq %r11, %r12
.s6b:

    # Step 7: (1,2), (3,4), (5,6)
    cmpq %r10, %r9
    jle .s7a
    xchgq %r9, %r10
.s7a:
    cmpq %r12, %r11
    jle .s7b
    xchgq %r11, %r12
.s7b:
    cmpq %r14, %r13
    jle .s7c
    xchgq %r13, %r14
.s7c:

    # ---------- End sorting network ----------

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
