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
# Compare-exchange CE x, y: afterwards x = min(x,y), y = max(x,y).
#   rbp  = old x
#   flags from (x - y)
#   if x > y: x = y, y = old x
#
# Register map for the 8 lanes:
#   lane0=rax lane1=rcx lane2=rdx lane3=r8
#   lane4=r9  lane5=r10 lane6=r11 lane7=rbx
# Callee-saved registers rbx, rbp, r12, r13 are preserved via push/pop.

    .macro CE x, y
    movq    %\x, %rbp
    cmpq    %\y, %\x
    cmovg   %\y, %\x
    cmovg   %rbp, %\y
    .endm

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
    CE      rax, rdx
    CE      rcx, r8
    CE      r9,  r11
    CE      r10, rbx
    # Layer 2
    CE      rax, r9
    CE      rcx, r10
    CE      rdx, r11
    CE      r8,  rbx
    # Layer 3
    CE      rax, rcx
    CE      rdx, r8
    CE      r9,  r10
    CE      r11, rbx
    # Layer 4
    CE      rdx, r9
    CE      r8,  r10
    # Layer 5
    CE      rcx, r9
    CE      r8,  r11
    # Layer 6
    CE      rcx, rdx
    CE      r8,  r9
    CE      r10, r11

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
