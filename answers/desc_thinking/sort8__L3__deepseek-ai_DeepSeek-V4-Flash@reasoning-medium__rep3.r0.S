    .text
    .globl sort8

# Macro for compare-exchange of two 64-bit registers (signed)
.macro CMPXCHG a, b
    mov \a, %rax
    mov \b, %rdx
    cmp %rdx, \a
    cmovg %rdx, \a
    cmovg %rax, \b
.endm

sort8:
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = n, rsi = a
    # number of groups = n / 8
    mov %rdi, %rcx
    shr $3, %rcx

.Lloop:
    # Load 8 elements into r8..r15
    movq  (%rsi), %r8
    movq  8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # ---- 19‑comparator sorting network ----
    CMPXCHG %r8, %r9
    CMPXCHG %r10, %r11
    CMPXCHG %r12, %r13
    CMPXCHG %r14, %r15
    CMPXCHG %r9, %r11
    CMPXCHG %r13, %r15
    CMPXCHG %r8, %r10
    CMPXCHG %r12, %r14
    CMPXCHG %r9, %r13
    CMPXCHG %r11, %r15
    CMPXCHG %r8, %r12
    CMPXCHG %r10, %r14
    CMPXCHG %r9, %r10
    CMPXCHG %r11, %r12
    CMPXCHG %r13, %r14
    CMPXCHG %r9, %r11
    CMPXCHG %r10, %r13
    CMPXCHG %r10, %r11
    CMPXCHG %r12, %r13
    # ------------------------------------------

    # Store sorted elements back
    movq %r8,   (%rsi)
    movq %r9,  8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    add $64, %rsi          # advance to next group
    dec %rcx
    jnz .Lloop

    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
