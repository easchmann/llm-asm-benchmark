    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# n is positive multiple of 8, a points to array of n longs
sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r13
    shrq    $3, %r13               # number of groups = n/8
    testq   %r13, %r13
    jz      .Ldone

    movq    %rsi, %r12             # current group pointer
    xorl    %ebx, %ebx

.Lloop:
    # Load 8 longs into r8, r9, r10, r11, rax, rcx, rdx, rsi? 
    # Use only caller-saved registers; no r14/r15.
    movq    (%r12), %r8
    movq    8(%r12), %r9
    movq    16(%r12), %r10
    movq    24(%r12), %r11
    movq    32(%r12), %rax
    movq    40(%r12), %rcx
    movq    48(%r12), %rdx
    movq    56(%r12), %rsi    # OK, rsi is caller-saved, but original pointer is in r12 (saved)

    # Sorting network for 8 elements (ascending), using branch-free compare-exchange
    # Implement with scalar compares and conditional moves; only use r8-r11, rax, rcx, rdx, rsi inside.

    # Stage: (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    cmovg   %r9, %rdi           # temp
    cmovg   %r8, %r9
    cmovg   %rdi, %r8

    cmpq    %r11, %r10
    cmovg   %r11, %rdi
    cmovg   %r10, %r11
    cmovg   %rdi, %r10

    cmpq    %rcx, %rax
    cmovg   %rcx, %rdi
    cmovg   %rax, %rcx
    cmovg   %rdi, %rax

    cmpq    %rsi, %rdx
    cmovg   %rsi, %rdi
    cmovg   %rdx, %rsi
    cmovg   %rdi, %rdx

    # Stage: (0,2), (1,3), (4,6), (5,7)
    cmpq    %r10, %r8
    cmovg   %r10, %rdi
    cmovg   %r8, %r10
    cmovg   %rdi, %r8

    cmpq    %r11, %r9
    cmovg   %r11, %rdi
    cmovg   %r9, %r11
    cmovg   %rdi, %r9

    cmpq    %rdx, %rax
    cmovg   %rdx, %rdi
    cmovg   %rax, %rdx
    cmovg   %rdi, %rax

    cmpq    %rsi, %rcx
    cmovg   %rsi, %rdi
    cmovg   %rcx, %rsi
    cmovg   %rdi, %rcx

    # Stage: (1,2), (5,6)
    cmpq    %r10, %r9
    cmovg   %r10, %rdi
    cmovg   %r9, %r10
    cmovg   %rdi, %r9

    cmpq    %rdx, %rcx
    cmovg   %rdx, %rdi
    cmovg   %rcx, %rdx
    cmovg   %rdi, %rcx

    # Stage: (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    cmovg   %r9, %rdi
    cmovg   %r8, %r9
    cmovg   %rdi, %r8

    cmpq    %r11, %r10
    cmovg   %r11, %rdi
    cmovg   %r10, %r11
    cmovg   %rdi, %r10

    cmpq    %rcx, %rax
    cmovg   %rcx, %rdi
    cmovg   %rax, %rcx
    cmovg   %rdi, %rax

    cmpq    %rsi, %rdx
    cmovg   %rsi, %rdi
    cmovg   %rdx, %rsi
    cmovg   %rdi, %rdx

    # Stage: (0,4), (1,5), (2,6), (3,7)
    cmpq    %rax, %r8
    cmovg   %rax, %rdi
    cmovg   %r8, %rax
    cmovg   %rdi, %r8

    cmpq    %rcx, %r9
    cmovg   %rcx, %rdi
    cmovg   %r9, %rcx
    cmovg   %rdi, %r9

    cmpq    %rdx, %r10
    cmovg   %rdx, %rdi
    cmovg   %r10, %rdx
    cmovg   %rdi, %r10

    cmpq    %rsi, %r11
    cmovg   %rsi, %rdi
    cmovg   %r11, %rsi
    cmovg   %rdi, %r11

    # Stage: (1,2), (3,4), (5,6)
    cmpq    %r10, %r9
    cmovg   %r10, %rdi
    cmovg   %r9, %r10
    cmovg   %rdi, %r9

    cmpq    %rax, %r11
    cmovg   %rax, %rdi
    cmovg   %r11, %rax
    cmovg   %rdi, %r11

    cmpq    %rdx, %rcx
    cmovg   %rdx, %rdi
    cmovg   %rcx, %rdx
    cmovg   %rdi, %rcx

    # Stage: (2,3), (4,5)
    cmpq    %r11, %r10
    cmovg   %r11, %rdi
    cmovg   %r10, %r11
    cmovg   %rdi, %r10

    cmpq    %rdx, %rax
    cmovg   %rdx, %rdi
    cmovg   %rax, %rdx
    cmovg   %rdi, %rax

    # Final clean-up stage: (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    cmovg   %r9, %rdi
    cmovg   %r8, %r9
    cmovg   %rdi, %r8

    cmpq    %r11, %r10
    cmovg   %r11, %rdi
    cmovg   %r10, %r11
    cmovg   %rdi, %r10

    cmpq    %rcx, %rax
    cmovg   %rcx, %rdi
    cmovg   %rax, %rcx
    cmovg   %rdi, %rax

    cmpq    %rsi, %rdx
    cmovg   %rsi, %rdi
    cmovg   %rdx, %rsi
    cmovg   %rdi, %rdx

    # Store back sorted values
    movq    %r8, (%r12)
    movq    %r9, 8(%r12)
    movq    %r10, 16(%r12)
    movq    %r11, 24(%r12)
    movq    %rax, 32(%r12)
    movq    %rcx, 40(%r12)
    movq    %rdx, 48(%r12)
    movq    %rsi, 56(%r12)

    addq    $64, %r12
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lloop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
