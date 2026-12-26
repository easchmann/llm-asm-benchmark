    .text
    .globl  sort8
    .type   sort8, @function

# Compare-exchange: after the macro, x = min(x,y) and y = max(x,y) (signed).
.macro CX x, y
    movq    \x, %r12
    cmpq    \y, \x
    cmovg   \y, \x
    cmovg   %r12, \y
.endm

# void sort8(long n, long *a)
#   rdi = n (a positive multiple of 8)
#   rsi = a
sort8:
    pushq   %rbx
    pushq   %r12
    shrq    $3, %rdi            # number of groups
    testq   %rdi, %rdi
    jz      .Ldone

.Lloop:
    movq    0(%rsi),  %rax      # v0
    movq    8(%rsi),  %rcx      # v1
    movq    16(%rsi), %rdx      # v2
    movq    24(%rsi), %r8       # v3
    movq    32(%rsi), %r9       # v4
    movq    40(%rsi), %r10      # v5
    movq    48(%rsi), %r11      # v6
    movq    56(%rsi), %rbx      # v7

    # Batcher odd-even merge sort, 19 comparators
    CX %rax, %rcx               # (0,1)
    CX %rdx, %r8                # (2,3)
    CX %r9,  %r10               # (4,5)
    CX %r11, %rbx               # (6,7)

    CX %rax, %rdx               # (0,2)
    CX %rcx, %r8                # (1,3)
    CX %r9,  %r11               # (4,6)
    CX %r10, %rbx               # (5,7)

    CX %rcx, %rdx               # (1,2)
    CX %r10, %r11               # (5,6)

    CX %rax, %r9                # (0,4)
    CX %rcx, %r10               # (1,5)
    CX %rdx, %r11               # (2,6)
    CX %r8,  %rbx               # (3,7)

    CX %rdx, %r9                # (2,4)
    CX %r8,  %r10               # (3,5)

    CX %rcx, %rdx               # (1,2)
    CX %r8,  %r9                # (3,4)
    CX %r10, %r11               # (5,6)

    movq    %rax, 0(%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
