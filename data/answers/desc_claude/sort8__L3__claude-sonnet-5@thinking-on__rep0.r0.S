# sort8: void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in a into ascending order, in place.
# SysV AMD64: n in %rdi, a in %rsi.

.macro CMPSWAP ra, rb
    movq \ra, %rdx
    cmpq \rb, \ra
    cmovg \rb, \ra
    cmovg %rdx, \rb
.endm

.globl sort8
.type sort8,@function
sort8:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx        # counter = n
    movq %rsi, %rax        # pointer = a

.Lloop:
    testq %rcx, %rcx
    jle .Ldone

    movq 0(%rax), %r8
    movq 8(%rax), %r9
    movq 16(%rax), %r10
    movq 24(%rax), %r11
    movq 32(%rax), %r12
    movq 40(%rax), %r13
    movq 48(%rax), %r14
    movq 56(%rax), %r15

    # Stage 1: (0,1) (2,3) (4,5) (6,7)
    CMPSWAP %r8, %r9
    CMPSWAP %r10, %r11
    CMPSWAP %r12, %r13
    CMPSWAP %r14, %r15

    # Stage 2: (0,2) (1,3) (4,6) (5,7)
    CMPSWAP %r8, %r10
    CMPSWAP %r9, %r11
    CMPSWAP %r12, %r14
    CMPSWAP %r13, %r15

    # Stage 3: (1,2) (5,6) (0,4) (3,7)
    CMPSWAP %r9, %r10
    CMPSWAP %r13, %r14
    CMPSWAP %r8, %r12
    CMPSWAP %r11, %r15

    # Stage 4: (1,5) (2,6)
    CMPSWAP %r9, %r13
    CMPSWAP %r10, %r14

    # Stage 5: (1,4) (3,6)
    CMPSWAP %r9, %r12
    CMPSWAP %r11, %r14

    # Stage 6: (2,4) (3,5)
    CMPSWAP %r10, %r12
    CMPSWAP %r11, %r13

    # Stage 7: (3,4)
    CMPSWAP %r11, %r12

    movq %r8, 0(%rax)
    movq %r9, 8(%rax)
    movq %r10, 16(%rax)
    movq %r11, 24(%rax)
    movq %r12, 32(%rax)
    movq %r13, 40(%rax)
    movq %r14, 48(%rax)
    movq %r15, 56(%rax)

    addq $64, %rax
    subq $8, %rcx
    jmp .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.size sort8, .-sort8
