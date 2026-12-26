# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in place (ascending).
# System V AMD64 ABI: n in %rdi, a in %rsi.
# Uses rax, rbx, rcx, rdx, r8-r12. rbx and r12 are callee-saved and are preserved.

    .text
    .globl sort8
    .type  sort8, @function

# Compare-exchange: afterwards x = min(x, y) and y = max(x, y).
# Requires x and y to be different registers. Clobbers %r12.
    .macro CE x, y
    mov  \x, %r12          # save original x
    cmp  \y, \x            # flags from x - y
    cmovg \y, \x           # if x > y: x = y (min)
    cmovg %r12, \y         # if x > y: y = old x (max)
    .endm

sort8:
    push %rbx
    push %r12

    lea  (%rsi,%rdi,8), %rdi   # rdi = end pointer = a + n
    cmp  %rdi, %rsi            # if a >= end (n == 0), nothing to do
    jae  2f

1:
    # Load one group of 8 into rax,rbx,rcx,rdx,r8,r9,r10,r11
    mov   (%rsi), %rax
    mov  8(%rsi), %rbx
    mov 16(%rsi), %rcx
    mov 24(%rsi), %rdx
    mov 32(%rsi), %r8
    mov 40(%rsi), %r9
    mov 48(%rsi), %r10
    mov 56(%rsi), %r11

    # Sorting network, 19 comparators, depth 6
    # Layer 1
    CE %rax, %rcx          # (0,2)
    CE %rbx, %rdx          # (1,3)
    CE %r8,  %r10          # (4,6)
    CE %r9,  %r11          # (5,7)
    # Layer 2
    CE %rax, %r8           # (0,4)
    CE %rbx, %r9           # (1,5)
    CE %rcx, %r10          # (2,6)
    CE %rdx, %r11          # (3,7)
    # Layer 3
    CE %rax, %rbx          # (0,1)
    CE %rcx, %rdx          # (2,3)
    CE %r8,  %r9           # (4,5)
    CE %r10, %r11          # (6,7)
    # Layer 4
    CE %rcx, %r8           # (2,4)
    CE %rdx, %r9           # (3,5)
    # Layer 5
    CE %rbx, %r8           # (1,4)
    CE %rdx, %r10          # (3,6)
    # Layer 6
    CE %rbx, %rcx          # (1,2)
    CE %rdx, %r8           # (3,4)
    CE %r9,  %r10          # (5,6)

    # Store the sorted group back
    mov %rax,   (%rsi)
    mov %rbx,  8(%rsi)
    mov %rcx, 16(%rsi)
    mov %rdx, 24(%rsi)
    mov %r8,  32(%rsi)
    mov %r9,  40(%rsi)
    mov %r10, 48(%rsi)
    mov %r11, 56(%rsi)

    add  $64, %rsi
    cmp  %rdi, %rsi
    jb   1b

2:
    pop %r12
    pop %rbx
    ret

    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
