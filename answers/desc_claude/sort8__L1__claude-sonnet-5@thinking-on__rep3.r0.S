# sort8.S
# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in a[] in ascending order.
# n is a positive multiple of 8.

.text
.globl sort8
.type sort8, @function

# Compare-and-swap macro: ensures reg a <= reg b (both 64-bit GPRs),
# using %r12 as scratch.
.macro CSWAP a, b
    movq \a, %r12
    cmp  \b, \a
    cmovg \b, \a
    cmovg %r12, \b
.endm

sort8:
    push %rbx
    push %r12

.Lloop:
    testq %rdi, %rdi
    jz .Ldone

    # Load 8 elements of the current group
    movq   0(%rsi), %rax   # v0
    movq   8(%rsi), %rcx   # v1
    movq  16(%rsi), %rdx   # v2
    movq  24(%rsi), %r8    # v3
    movq  32(%rsi), %r9    # v4
    movq  40(%rsi), %r10   # v5
    movq  48(%rsi), %r11   # v6
    movq  56(%rsi), %rbx   # v7

    # 19-comparator sorting network for 8 elements
    CSWAP %rax, %rcx   # (0,1)
    CSWAP %rdx, %r8    # (2,3)
    CSWAP %r9,  %r10   # (4,5)
    CSWAP %r11, %rbx   # (6,7)

    CSWAP %rax, %rdx   # (0,2)
    CSWAP %rcx, %r8    # (1,3)
    CSWAP %r9,  %r11   # (4,6)
    CSWAP %r10, %rbx   # (5,7)

    CSWAP %rcx, %rdx   # (1,2)
    CSWAP %r10, %r11   # (5,6)
    CSWAP %rax, %r9    # (0,4)
    CSWAP %r8,  %rbx   # (3,7)

    CSWAP %rcx, %r10   # (1,5)
    CSWAP %rdx, %r11   # (2,6)

    CSWAP %rcx, %r9    # (1,4)
    CSWAP %r8,  %r11   # (3,6)

    CSWAP %rdx, %r9    # (2,4)
    CSWAP %r8,  %r10   # (3,5)

    CSWAP %r8,  %r9    # (3,4)

    # Store the sorted 8 elements back
    movq %rax, 0(%rsi)
    movq %rcx, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8,  24(%rsi)
    movq %r9,  32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %rbx, 56(%rsi)

    addq $64, %rsi
    subq $8,  %rdi
    jmp .Lloop

.Ldone:
    pop %r12
    pop %rbx
    ret

.size sort8, .-sort8
