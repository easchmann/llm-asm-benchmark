    .text
    .globl  sort8
    .type   sort8, @function

# void sort8(long n, long *a)
# rdi = n (count of longs, positive multiple of 8)
# rsi = a
#
# Each group of 8 consecutive longs is sorted in ascending order in place.
# Uses a 19-comparator, 6-layer sorting network with branchless cmov swaps.
#
# Compare-exchange on (x, y): afterwards x holds the minimum and y the maximum.
# Sequence: save x in rbp, compare x with y, then conditionally swap via cmovg.
#
# Register map for the 8 lanes:
#   lane0=rax lane1=rcx lane2=rdx lane3=r8
#   lane4=r9  lane5=r10 lane6=r11 lane7=rbx
# Callee-saved registers rbx, rbp, r12, r13 are preserved via push/pop.

sort8:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rsi, %r12                  # r12 = current group pointer
    leaq    (%rsi,%rdi,8), %r13         # r13 = end pointer (a + 8*n)
    cmpq    %r13, %r12
    jae     .Ldone

.Lloop:
    movq    (%r12),   %rax
    movq    8(%r12),  %rcx
    movq    16(%r12), %rdx
    movq    24(%r12), %r8
    movq    32(%r12), %r9
    movq    40(%r12), %r10
    movq    48(%r12), %r11
    movq    56(%r12), %rbx

    # Layer 1
    movq    %rax, %rbp
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax
    cmovg   %rbp, %rdx
    movq    %rcx, %rbp
    cmpq    %r8, %rcx
    cmovg   %r8, %rcx
    cmovg   %rbp, %r8
    movq    %r9, %rbp
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rbp, %r11
    movq    %r10, %rbp
    cmpq    %rbx, %r10
    cmovg   %rbx, %r10
    cmovg   %rbp, %rbx

    # Layer 2
    movq    %rax, %rbp
    cmpq    %r9, %rax
    cmovg   %r9, %rax
    cmovg   %rbp, %r9
    movq    %rcx, %rbp
    cmpq    %r10, %rcx
    cmovg   %r10, %rcx
    cmovg   %rbp, %r10
    movq    %rdx, %rbp
    cmpq    %r11, %rdx
    cmovg   %r11, %rdx
    cmovg   %rbp, %r11
    movq    %r8, %rbp
    cmpq    %rbx, %r8
    cmovg   %rbx, %r8
    cmovg   %rbp, %rbx

    # Layer 3
    movq    %rax, %rbp
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %rbp, %rcx
    movq    %rdx, %rbp
    cmpq    %r8, %rdx
    cmovg   %r8, %rdx
    cmovg   %rbp, %r8
    movq    %r9, %rbp
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %rbp, %r10
    movq    %r11, %rbp
    cmpq    %rbx, %r11
    cmovg   %rbx, %r11
    cmovg   %rbp, %rbx

    # Layer 4
    movq    %rdx, %rbp
    cmpq    %r9, %rdx
    cmovg   %r9, %rdx
    cmovg   %rbp, %r9
    movq    %r8, %rbp
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %rbp, %r10

    # Layer 5
    movq    %rcx, %rbp
    cmpq    %r9, %rcx
    cmovg   %r9, %rcx
    cmovg   %rbp, %r9
    movq    %r8, %rbp
    cmpq    %r11, %r8
    cmovg   %r11, %r8
    cmovg   %rbp, %r11

    # Layer 6
    movq    %rcx, %rbp
    cmpq    %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %rbp, %rdx
    movq    %r8, %rbp
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rbp, %r9
    movq    %r10, %rbp
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rbp, %r11

    movq    %rax, (%r12)
    movq    %rcx, 8(%r12)
    movq    %rdx, 16(%r12)
    movq    %r8,  24(%r12)
    movq    %r9,  32(%r12)
    movq    %r10, 40(%r12)
    movq    %r11, 48(%r12)
    movq    %rbx, 56(%r12)

    addq    $64, %r12
    cmpq    %r13, %r12
    jb      .Lloop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
