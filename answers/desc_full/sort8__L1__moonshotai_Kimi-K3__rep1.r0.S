# void sort8(long n, long *a)
# Sort each group of 8 consecutive longs in ascending order, in place.
# System V: n in %rdi, a in %rsi.

    .text
    .p2align 4

# COMP x, y: compare-exchange so that x = min(x,y), y = max(x,y) (signed).
# Uses %r12 as a scratch register.
.macro COMP a, b
    movq    \a, %r12
    cmpq    \b, \a          # flags from (\a - \b)
    cmovg   \b, \a          # if \a > \b: \a = \b
    cmovg   %r12, \b        # if \a > \b: \b = old \a
.endm

    .globl  sort8
    .type   sort8, @function
sort8:
    pushq   %rbx
    pushq   %r12

    leaq    (%rsi,%rdi,8), %rdi     # end pointer = a + n

    # Register assignment for the 8 elements of the current group:
    #   v0=%rax v1=%rcx v2=%rdx v3=%rbx v4=%r8 v5=%r9 v6=%r10 v7=%r11
.Lloop:
    movq      (%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %rbx
    movq    32(%rsi), %r8
    movq    40(%rsi), %r9
    movq    48(%rsi), %r10
    movq    56(%rsi), %r11

    # Optimal 19-comparator sorting network for 8 elements (depth 6).
    COMP    %rax, %rdx              # (0,2)
    COMP    %rcx, %rbx              # (1,3)
    COMP    %r8,  %r10              # (4,6)
    COMP    %r9,  %r11              # (5,7)

    COMP    %rax, %r8               # (0,4)
    COMP    %rcx, %r9               # (1,5)
    COMP    %rdx, %r10              # (2,6)
    COMP    %rbx, %r11              # (3,7)

    COMP    %rax, %rcx              # (0,1)
    COMP    %rdx, %rbx              # (2,3)
    COMP    %r8,  %r9               # (4,5)
    COMP    %r10, %r11              # (6,7)

    COMP    %rdx, %r8               # (2,4)
    COMP    %rbx, %r9               # (3,5)

    COMP    %rcx, %r8               # (1,4)
    COMP    %rbx, %r10              # (3,6)

    COMP    %rcx, %rdx              # (1,2)
    COMP    %rbx, %r8               # (3,4)
    COMP    %r9,  %r10              # (5,6)

    movq    %rax,   (%rsi)
    movq    %rcx,  8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %rbx, 24(%rsi)
    movq    %r8,  32(%rsi)
    movq    %r9,  40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    addq    $64, %rsi               # advance to next group of 8
    cmpq    %rdi, %rsi
    jb      .Lloop

    popq    %r12
    popq    %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
