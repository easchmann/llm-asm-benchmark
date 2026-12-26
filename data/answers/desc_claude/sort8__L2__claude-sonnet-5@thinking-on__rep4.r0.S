# sort8.S
# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in a (n is a positive multiple of 8).
#
# Uses a fixed 19-comparator optimal sorting network for 8 elements,
# applied directly on memory, operating entirely on caller-saved
# registers (rax, rcx, rdx, rdi, rsi) so no registers need to be saved.

.globl sort8
.text

.macro CMPSWAP i, j
    movq \i(%rsi), %rax
    movq \j(%rsi), %rdx
    cmpq %rdx, %rax
    movq %rax, %rcx
    cmovg %rdx, %rax
    cmovg %rcx, %rdx
    movq %rax, \i(%rsi)
    movq %rdx, \j(%rsi)
.endm

sort8:
    testq %rdi, %rdi
    jle .Ldone

.Lloop:
    # Stage 1
    CMPSWAP 0, 8
    CMPSWAP 16, 24
    CMPSWAP 32, 40
    CMPSWAP 48, 56

    # Stage 2
    CMPSWAP 0, 16
    CMPSWAP 8, 24
    CMPSWAP 32, 48
    CMPSWAP 40, 56

    # Stage 3
    CMPSWAP 8, 16
    CMPSWAP 40, 48
    CMPSWAP 0, 32
    CMPSWAP 24, 56

    # Stage 4
    CMPSWAP 8, 40
    CMPSWAP 16, 48

    # Stage 5
    CMPSWAP 8, 32
    CMPSWAP 24, 48

    # Stage 6
    CMPSWAP 16, 32
    CMPSWAP 24, 40

    # Stage 7
    CMPSWAP 24, 32

    addq $64, %rsi
    subq $8, %rdi
    jg .Lloop

.Ldone:
    ret
