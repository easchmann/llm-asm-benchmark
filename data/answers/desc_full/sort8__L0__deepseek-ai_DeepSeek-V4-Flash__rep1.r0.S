    .text
    .globl sort8

# void sort8(long n, long *a)
# rdi = n, rsi = a
sort8:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10        # r10 = n
    movq    %rsi, %r11        # r11 = a (base pointer)

    # Outer loop: for (g = 0; g < n; g += 8)
    xorl    %ebx, %ebx        # g = 0
.Louter:
    cmpq    %r10, %rbx
    jge     .Ldone

    leaq    (%r11,%rbx,8), %r12   # v = a + g

    # The 19 comparators stored in a static table; we'll use immediates.
    # The algorithm is fully unrolled for 8 elements.

    # Step 0: (0,1)
    movq    0(%r12), %rax
    movq    8(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip01
    movq    %rcx, 0(%r12)
    movq    %rax, 8(%r12)
.Lskip01:

    # Step 1: (2,3)
    movq    16(%r12), %rax
    movq    24(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip23
    movq    %rcx, 16(%r12)
    movq    %rax, 24(%r12)
.Lskip23:

    # Step 2: (4,5)
    movq    32(%r12), %rax
    movq    40(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip45
    movq    %rcx, 32(%r12)
    movq    %rax, 40(%r12)
.Lskip45:

    # Step 3: (6,7)
    movq    48(%r12), %rax
    movq    56(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip67
    movq    %rcx, 48(%r12)
    movq    %rax, 56(%r12)
.Lskip67:

    # Step 4: (0,2)
    movq    0(%r12), %rax
    movq    16(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip02
    movq    %rcx, 0(%r12)
    movq    %rax, 16(%r12)
.Lskip02:

    # Step 5: (1,3)
    movq    8(%r12), %rax
    movq    24(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip13
    movq    %rcx, 8(%r12)
    movq    %rax, 24(%r12)
.Lskip13:

    # Step 6: (4,6)
    movq    32(%r12), %rax
    movq    48(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip46
    movq    %rcx, 32(%r12)
    movq    %rax, 48(%r12)
.Lskip46:

    # Step 7: (5,7)
    movq    40(%r12), %rax
    movq    56(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip57
    movq    %rcx, 40(%r12)
    movq    %rax, 56(%r12)
.Lskip57:

    # Step 8: (1,2)
    movq    8(%r12), %rax
    movq    16(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip12
    movq    %rcx, 8(%r12)
    movq    %rax, 16(%r12)
.Lskip12:

    # Step 9: (5,6)
    movq    40(%r12), %rax
    movq    48(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip56
    movq    %rcx, 40(%r12)
    movq    %rax, 48(%r12)
.Lskip56:

    # Step 10: (0,4)
    movq    0(%r12), %rax
    movq    32(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip04
    movq    %rcx, 0(%r12)
    movq    %rax, 32(%r12)
.Lskip04:

    # Step 11: (3,7)
    movq    24(%r12), %rax
    movq    56(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip37
    movq    %rcx, 24(%r12)
    movq    %rax, 56(%r12)
.Lskip37:

    # Step 12: (1,5)
    movq    8(%r12), %rax
    movq    40(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip15
    movq    %rcx, 8(%r12)
    movq    %rax, 40(%r12)
.Lskip15:

    # Step 13: (2,6)
    movq    16(%r12), %rax
    movq    48(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip26
    movq    %rcx, 16(%r12)
    movq    %rax, 48(%r12)
.Lskip26:

    # Step 14: (1,4)
    movq    8(%r12), %rax
    movq    32(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip14
    movq    %rcx, 8(%r12)
    movq    %rax, 32(%r12)
.Lskip14:

    # Step 15: (3,6)
    movq    24(%r12), %rax
    movq    48(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip36
    movq    %rcx, 24(%r12)
    movq    %rax, 48(%r12)
.Lskip36:

    # Step 16: (2,4)
    movq    16(%r12), %rax
    movq    32(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip24
    movq    %rcx, 16(%r12)
    movq    %rax, 32(%r12)
.Lskip24:

    # Step 17: (3,5)
    movq    24(%r12), %rax
    movq    40(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip35
    movq    %rcx, 24(%r12)
    movq    %rax, 40(%r12)
.Lskip35:

    # Step 18: (3,4)
    movq    24(%r12), %rax
    movq    32(%r12), %rcx
    cmpq    %rcx, %rax
    jle     .Lskip34
    movq    %rcx, 24(%r12)
    movq    %rax, 32(%r12)
.Lskip34:

    # advance g by 8
    addq    $8, %rbx
    jmp     .Louter

.Ldone:
    # restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
