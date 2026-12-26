# sort8.S
# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in a[] into ascending order.
#
# GNU assembler, AT&T syntax, x86-64 SysV ABI.

.text
.globl sort8
.type sort8,@function

# CEX x, y, t
# Compare-exchange: afterwards x = min(x,y), y = max(x,y).
# t is a scratch register, clobbered.
.macro CEX x, y, t
    mov  \x, \t
    cmp  \y, \x
    cmovg \y, \x
    cmovg \t, \y
.endm

sort8:
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %rcx
    shrq $3, %rcx          # number of groups of 8
    testq %rcx, %rcx
    jz .Lsort8_done

.Lsort8_loop:
    movq 0(%rsi),  %r8
    movq 8(%rsi),  %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Knuth's 19-comparator sorting network for 8 elements
    # Stage 1
    CEX %r8,  %r9,  %rax
    CEX %r10, %r11, %rax
    CEX %r12, %r13, %rax
    CEX %r14, %r15, %rax

    # Stage 2
    CEX %r8,  %r10, %rax
    CEX %r9,  %r11, %rax
    CEX %r12, %r14, %rax
    CEX %r13, %r15, %rax

    # Stage 3
    CEX %r9,  %r10, %rax
    CEX %r13, %r14, %rax
    CEX %r8,  %r12, %rax
    CEX %r11, %r15, %rax

    # Stage 4
    CEX %r9,  %r13, %rax
    CEX %r10, %r14, %rax

    # Stage 5
    CEX %r9,  %r12, %rax
    CEX %r11, %r14, %rax

    # Stage 6
    CEX %r10, %r12, %rax
    CEX %r11, %r13, %rax

    # Stage 7
    CEX %r11, %r12, %rax

    movq %r8,  0(%rsi)
    movq %r9,  8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi
    decq %rcx
    jnz .Lsort8_loop

.Lsort8_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
