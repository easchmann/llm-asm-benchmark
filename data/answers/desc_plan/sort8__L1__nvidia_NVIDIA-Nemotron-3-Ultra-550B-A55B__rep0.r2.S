/*
 * sort8: in-place sort of each consecutive group of 8 signed 64-bit integers.
 * void sort8(long n, long *a);
 * n must be a positive multiple of 8.
 * Scalar implementation using a 19-comparator Batcher's odd-even merge sorting network.
 * Fixed CSWAP macro to sort in ascending order.
 */
.section .text
.global sort8
.type sort8, @function

/* Macro to conditionally swap two registers so that regA <= regB (signed).
 * Uses %rax as a temporary. 
 * cmp regB, regA sets flags for (regB - regA).
 * If regA > regB, then regB - regA < 0 -> Less flag set.
 * cmovl moves when Less (SF != OF). */
.macro CSWAP regA, regB
    mov \regA, %rax
    cmp \regB, \regA
    cmovl \regB, \regA      /* if regA > regB, regA = regB (min) */
    cmovl %rax, \regB       /* if regA > regB, regB = old regA (max) */
.endm

sort8:
    /* Save callee-saved registers we use for data (r12-r15) */
    push %r12
    push %r13
    push %r14
    push %r15

    /* Loop counter: number of groups = n / 8 */
    mov %rdi, %rcx
    shr $3, %rcx
    test %rcx, %rcx
    jz .Lexit

.Lloop:
    /* Load 8 elements from memory into registers */
    mov (%rsi), %r8
    mov 8(%rsi), %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    /* ---------- Sorting network (19 comparators) ---------- */
    /* Stage 1: adjacent pairs */
    CSWAP %r8, %r9
    CSWAP %r10, %r11
    CSWAP %r12, %r13
    CSWAP %r14, %r15

    /* Stage 2: stride 2 */
    CSWAP %r8, %r10
    CSWAP %r9, %r11
    CSWAP %r12, %r14
    CSWAP %r13, %r15

    /* Stage 3: adjacent in the middle */
    CSWAP %r9, %r10
    CSWAP %r13, %r14

    /* Stage 4: merge the two halves (stride 4) */
    CSWAP %r8, %r12
    CSWAP %r9, %r13
    CSWAP %r10, %r14
    CSWAP %r11, %r15

    /* Stage 5: stride 2 across halves */
    CSWAP %r10, %r12
    CSWAP %r11, %r13

    /* Stage 6: adjacent pairs again */
    CSWAP %r9, %r10
    CSWAP %r11, %r12
    CSWAP %r13, %r14

    /* Stage 7: adjacent pairs in the middle */
    CSWAP %r10, %r11
    CSWAP %r12, %r13

    /* Stage 8: final middle pair */
    CSWAP %r11, %r12

    /* Store sorted group back to memory */
    mov %r8, (%rsi)
    mov %r9, 8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    /* Advance to next group */
    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Lexit:
    /* Restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
