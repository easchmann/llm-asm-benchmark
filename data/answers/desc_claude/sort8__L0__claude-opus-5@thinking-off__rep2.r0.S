    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)   rdi = n, rsi = a
#
# Register map for a group of 8 elements:
#   v0=%r8  v1=%r9  v2=%r10 v3=%r11 v4=%rbx v5=%rbp v6=%r12 v7=%r13
# %r14 is the scratch register for each comparator:
#   mov tmp,lo ; cmp hi,lo ; cmovg lo,hi ; cmovg hi,tmp
# which leaves min(lo,hi) in lo and max(lo,hi) in hi.

sort8:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    xorl    %eax, %eax

    .p2align 4
.Lloop:
    movq      (%rsi,%rax,8), %r8
    movq     8(%rsi,%rax,8), %r9
    movq    16(%rsi,%rax,8), %r10
    movq    24(%rsi,%rax,8), %r11
    movq    32(%rsi,%rax,8), %rbx
    movq    40(%rsi,%rax,8), %rbp
    movq    48(%rsi,%rax,8), %r12
    movq    56(%rsi,%rax,8), %r13

    # (0,1) (2,3) (4,5) (6,7)
    movq    %r8, %r14
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %r14, %r9
    movq    %r10, %r14
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %r14, %r11
    movq    %rbx, %r14
    cmpq    %rbp, %rbx
    cmovg   %rbp, %rbx
    cmovg   %r14, %rbp
    movq    %r12, %r14
    cmpq    %r13, %r12
    cmovg   %r13, %r12
    cmovg   %r14, %r13

    # (0,2) (1,3) (4,6) (5,7)
    movq    %r8, %r14
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %r14, %r10
    movq    %r9, %r14
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %r14, %r11
    movq    %rbx, %r14
    cmpq    %r12, %rbx
    cmovg   %r12, %rbx
    cmovg   %r14, %r12
    movq    %rbp, %r14
    cmpq    %r13, %rbp
    cmovg   %r13, %rbp
    cmovg   %r14, %r13

    # (1,2) (5,6)
    movq    %r9, %r14
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %r14, %r10
    movq    %rbp, %r14
    cmpq    %r12, %rbp
    cmovg   %r12, %rbp
    cmovg   %r14, %r12

    # (0,4) (3,7)
    movq    %r8, %r14
    cmpq    %rbx, %r8
    cmovg   %rbx, %r8
    cmovg   %r14, %rbx
    movq    %r11, %r14
    cmpq    %r13, %r11
    cmovg   %r13, %r11
    cmovg   %r14, %r13

    # (1,5) (2,6)
    movq    %r9, %r14
    cmpq    %rbp, %r9
    cmovg   %rbp, %r9
    cmovg   %r14, %rbp
    movq    %r10, %r14
    cmpq    %r12, %r10
    cmovg   %r12, %r10
    cmovg   %r14, %r12

    # (1,4) (3,6)
    movq    %r9, %r14
    cmpq    %rbx, %r9
    cmovg   %rbx, %r9
    cmovg   %r14, %rbx
    movq    %r11, %r14
    cmpq    %r12, %r11
    cmovg   %r12, %r11
    cmovg   %r14, %r12

    # (2,4) (3,5)
    movq    %r10, %r14
    cmpq    %rbx, %r10
    cmovg   %rbx, %r10
    cmovg   %r14, %rbx
    movq    %r11, %r14
    cmpq    %rbp, %r11
    cmovg   %rbp, %r11
    cmovg   %r14, %rbp

    # (3,4)
    movq    %r11, %r14
    cmpq    %rbx, %r11
    cmovg   %rbx, %r11
    cmovg   %r14, %rbx

    movq    %r8,   (%rsi,%rax,8)
    movq    %r9,  8(%rsi,%rax,8)
    movq    %r10, 16(%rsi,%rax,8)
    movq    %r11, 24(%rsi,%rax,8)
    movq    %rbx, 32(%rsi,%rax,8)
    movq    %rbp, 40(%rsi,%rax,8)
    movq    %r12, 48(%rsi,%rax,8)
    movq    %r13, 56(%rsi,%rax,8)

    addq    $8, %rax
    cmpq    %rdi, %rax
    jl      .Lloop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
