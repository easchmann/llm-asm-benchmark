.text
.globl sort8

# Compare-exchange between two 64-bit registers.
# After the macro: \lo <= \hi (ascending).
.macro CMPX lo, hi
    movq \lo, %rax
    cmpq \hi, \lo
    cmovg \hi, \lo
    cmovg %rax, \hi
.endm

sort8:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx
    shrq $3, %rcx            # number of 8-element groups
    testq %rcx, %rcx
    jz .Ldone

.Lgroup:
    # Load 8 elements
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Insertion sort network, 28 compare-exchanges
    CMPX %r8, %r9

    CMPX %r9, %r10
    CMPX %r8, %r9

    CMPX %r10, %r11
    CMPX %r9, %r10
    CMPX %r8, %r9

    CMPX %r11, %r12
    CMPX %r10, %r11
    CMPX %r9, %r10
    CMPX %r8, %r9

    CMPX %r12, %r13
    CMPX %r11, %r12
    CMPX %r10, %r11
    CMPX %r9, %r10
    CMPX %r8, %r9

    CMPX %r13, %r14
    CMPX %r12, %r13
    CMPX %r11, %r12
    CMPX %r10, %r11
    CMPX %r9, %r10
    CMPX %r8, %r9

    CMPX %r14, %r15
    CMPX %r13, %r14
    CMPX %r12, %r13
    CMPX %r11, %r12
    CMPX %r10, %r11
    CMPX %r9, %r10
    CMPX %r8, %r9

    # Store sorted group
    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi
    decq %rcx
    jnz .Lgroup

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
