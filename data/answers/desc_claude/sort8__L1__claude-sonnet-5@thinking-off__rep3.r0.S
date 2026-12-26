# void sort8(long n, long *a)
# rdi = n, rsi = a
# For each group of 8 consecutive longs, sort them ascending using
# a sorting network implemented with scalar compare-and-swap operations.

.globl sort8
.text
.p2align 4
sort8:
    testq   %rdi, %rdi
    jle     .Ldone
    xorq    %rcx, %rcx          # group index g = 0
    shrq    $3, %rdi            # number of groups = n/8

.Lgroup_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # base pointer for this group
    movq    %rcx, %rax
    shlq    $6, %rax            # 8 elements * 8 bytes = 64 bytes per group
    leaq    (%rsi, %rax), %r8   # r8 = &a[8g]

    # Load 8 elements into registers r9..r15 and rbx, rbp
    # We need: r9,r10,r11,r12,r13,r14,r15, and rax(reuse), rbx
    # Save callee-saved regs we use: rbx, rbp, r12-r15
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    0(%r8), %r9
    movq    8(%r8), %r10
    movq    16(%r8), %r11
    movq    24(%r8), %r12
    movq    32(%r8), %r13
    movq    40(%r8), %r14
    movq    48(%r8), %r15
    movq    56(%r8), %rbx

    # Sorting network for 8 elements (Batcher's odd-even mergesort), 19 compare-swaps
    # Using registers: r9(0) r10(1) r11(2) r12(3) r13(4) r14(5) r15(6) rbx(7)

    # Macro-like compare-swap sequences via manual code (can't use real macros easily inline,
    # so write a helper using cmov)

    # CSWAP(a,b): if a > b then swap(a,b)  -> result a<=b
    # We'll inline each using a temp register rbp (free) and cmovg

    # Pair (0,1)
    movq    %r9, %rbp
    cmpq    %r10, %r9
    cmovgq  %r10, %r9
    cmovgq  %rbp, %r10
    # (2,3)
    movq    %r11, %rbp
    cmpq    %r12, %r11
    cmovgq  %r12, %r11
    cmovgq  %rbp, %r12
    # (4,5)
    movq    %r13, %rbp
    cmpq    %r14, %r13
    cmovgq  %r14, %r13
    cmovgq  %rbp, %r14
    # (6,7)
    movq    %r15, %rbp
    cmpq    %rbx, %r15
    cmovgq  %rbx, %r15
    cmovgq  %rbp, %rbx

    # (0,2)
    movq    %r9, %rbp
    cmpq    %r11, %r9
    cmovgq  %r11, %r9
    cmovgq  %rbp, %r11
    # (1,3)
    movq    %r10, %rbp
    cmpq    %r12, %r10
    cmovgq  %r12, %r10
    cmovgq  %rbp, %r12
    # (4,6)
    movq    %r13, %rbp
    cmpq    %r15, %r13
    cmovgq  %r15, %r13
    cmovgq  %rbp, %r15
    # (5,7)
    movq    %r14, %rbp
    cmpq    %rbx, %r14
    cmovgq  %rbx, %r14
    cmovgq  %rbp, %rbx

    # (1,2)
    movq    %r10, %rbp
    cmpq    %r11, %r10
    cmovgq  %r11, %r10
    cmovgq  %rbp, %r11
    # (5,6)
    movq    %r14, %rbp
    cmpq    %r15, %r14
    cmovgq  %r15, %r14
    cmovgq  %rbp, %r15

    # (0,4)
    movq    %r9, %rbp
    cmpq    %r13, %r9
    cmovgq  %r13, %r9
    cmovgq  %rbp, %r13
    # (1,5)
    movq    %r10, %rbp
    cmpq    %r14, %r10
    cmovgq  %r14, %r10
    cmovgq  %rbp, %r14
    # (2,6)
    movq    %r11, %rbp
    cmpq    %r15, %r11
    cmovgq  %r15, %r11
    cmovgq  %rbp, %r15
    # (3,7)
    movq    %r12, %rbp
    cmpq    %rbx, %r12
    cmovgq  %rbx, %r12
    cmovgq  %rbp, %rbx

    # (2,4)
    movq    %r11, %rbp
    cmpq    %r13, %r11
    cmovgq  %r13, %r11
    cmovgq  %rbp, %r13
    # (3,5)
    movq    %r12, %rbp
    cmpq    %r14, %r12
    cmovgq  %r14, %r12
    cmovgq  %rbp, %r14

    # (1,2)
    movq    %r10, %rbp
    cmpq    %r11, %r10
    cmovgq  %r11, %r10
    cmovgq  %rbp, %r11
    # (3,4)
    movq    %r12, %rbp
    cmpq    %r13, %r12
    cmovgq  %r13, %r12
    cmovgq  %rbp, %r13
    # (5,6)
    movq    %r14, %rbp
    cmpq    %r15, %r14
    cmovgq  %r15, %r14
    cmovgq  %rbp, %r15

    # Store results back
    movq    %r9, 0(%r8)
    movq    %r10, 8(%r8)
    movq    %r11, 16(%r8)
    movq    %r12, 24(%r8)
    movq    %r13, 32(%r8)
    movq    %r14, 40(%r8)
    movq    %r15, 48(%r8)
    movq    %rbx, 56(%r8)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    incq    %rcx
    jmp     .Lgroup_loop

.Ldone:
    ret
