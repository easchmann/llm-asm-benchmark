    .text
    .globl  sort8
    .type   sort8, @function

# void sort8(long n, long *a)
#   rdi = n  (positive multiple of 8)
#   rsi = a  (in/out, sorted block-by-block in place)
#
# Each consecutive group of 8 longs is sorted ascending with a
# Batcher odd-even mergesort network (19 comparators), branch-free
# via cmov.  Value-to-register map inside a block:
#   v0=rax  v1=rcx  v2=rdx  v3=rbx  v4=r8  v5=r9  v6=r10  v7=r11
#   rbp = scratch, rsi = cursor, rdi = remaining element count.

.macro CE x, y            # compare-exchange: ensure \x <= \y
    movq  \x, %rbp
    cmpq  \x, \y          # flags = y - x
    cmovl \y, \x          # if y < x: x = y   (x becomes min)
    cmovl %rbp, \y        # if y < x: y = old x (y becomes max)
.endm

sort8:
    pushq %rbx
    pushq %rbp

    testq %rdi, %rdi
    jle   .Ldone

.Lblock:
    movq  0(%rsi),  %rax
    movq  8(%rsi),  %rcx
    movq  16(%rsi), %rdx
    movq  24(%rsi), %rbx
    movq  32(%rsi), %r8
    movq  40(%rsi), %r9
    movq  48(%rsi), %r10
    movq  56(%rsi), %r11

    # stage 1: sort 4 pairs
    CE %rax, %rcx         # (0,1)
    CE %rdx, %rbx         # (2,3)
    CE %r8,  %r9          # (4,5)
    CE %r10, %r11         # (6,7)

    # stage 2: merge into two sorted runs of 4
    CE %rax, %rdx         # (0,2)
    CE %rcx, %rbx         # (1,3)
    CE %r8,  %r10         # (4,6)
    CE %r9,  %r11         # (5,7)

    # stage 3
    CE %rcx, %rdx         # (1,2)
    CE %r9,  %r10         # (5,6)

    # stage 4: merge the two runs of 4
    CE %rax, %r8          # (0,4)
    CE %rcx, %r9          # (1,5)
    CE %rdx, %r10         # (2,6)
    CE %rbx, %r11         # (3,7)

    # stage 5
    CE %rdx, %r8          # (2,4)
    CE %rbx, %r9          # (3,5)

    # stage 6: final cleanup
    CE %rcx, %rdx         # (1,2)
    CE %rbx, %r8          # (3,4)
    CE %r9,  %r10         # (5,6)

    movq %rax, 0(%rsi)
    movq %rcx, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %rbx, 24(%rsi)
    movq %r8,  32(%rsi)
    movq %r9,  40(%rsi)
    movq %r10, 48(%rsi)
    movq %r11, 56(%rsi)

    addq $64, %rsi
    subq $8,  %rdi
    jne   .Lblock

.Ldone:
    popq %rbp
    popq %rbx
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
