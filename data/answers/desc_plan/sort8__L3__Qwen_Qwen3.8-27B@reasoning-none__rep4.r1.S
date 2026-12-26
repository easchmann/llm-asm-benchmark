# x86-64 Linux, System V calling convention
# void sort8(long n, long *a)
# rdi = n, rsi = a

    .text
    .globl sort8
    .p2align 4

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # rdi = n, rsi = a
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = pointer to current block

    # Number of groups = n / 8
    movq    %rbx, %rcx
    shrq    $3, %rcx

    testq   %rcx, %rcx
    jz      .Ldone

.Lloop:
    # Load 8 elements
    movq    0(%r12),  %rax
    movq    8(%r12),  %rdx
    movq    16(%r12), %r8
    movq    24(%r12), %r9
    movq    32(%r12), %r10
    movq    40(%r12), %r11
    movq    48(%r12), %r13
    movq    56(%r12), %r14

    # Sorting network for 8 elements using comparators
    # Comparator (i, j): if reg_i > reg_j, swap them.
    # We'll implement each comparator.

    # (0,1): rax, rdx
    cmpq    %rax, %rdx
    jle     .Lc01_done
    xchgq   %rax, %rdx
.Lc01_done:

    # (2,3): r8, r9
    cmpq    %r8, %r9
    jle     .Lc23_done
    xchgq   %r8, %r9
.Lc23_done:

    # (4,5): r10, r11
    cmpq    %r10, %r11
    jle     .Lc45_done
    xchgq   %r10, %r11
.Lc45_done:

    # (6,7): r13, r14
    cmpq    %r13, %r14
    jle     .Lc67_done
    xchgq   %r13, %r14
.Lc67_done:

    # (0,2): rax, r8
    cmpq    %rax, %r8
    jle     .Lc02_done
    xchgq   %rax, %r8
.Lc02_done:

    # (1,3): rdx, r9
    cmpq    %rdx, %r9
    jle     .Lc13_done
    xchgq   %rdx, %r9
.Lc13_done:

    # (4,6): r10, r13
    cmpq    %r10, %r13
    jle     .Lc46_done
    xchgq   %r10, %r13
.Lc46_done:

    # (5,7): r11, r14
    cmpq    %r11, %r14
    jle     .Lc57_done
    xchgq   %r11, %r14
.Lc57_done:

    # (0,4): rax, r10
    cmpq    %rax, %r10
    jle     .Lc04_done
    xchgq   %rax, %r10
.Lc04_done:

    # (1,5): rdx, r11
    cmpq    %rdx, %r11
    jle     .Lc15_done
    xchgq   %rdx, %r11
.Lc15_done:

    # (2,6): r8, r13
    cmpq    %r8, %r13
    jle     .Lc26_done
    xchgq   %r8, %r13
.Lc26_done:

    # (3,7): r9, r14
    cmpq    %r9, %r14
    jle     .Lc37_done
    xchgq   %r9, %r14
.Lc37_done:

    # (1,5): rdx, r11
    cmpq    %rdx, %r11
    jle     .Lc15b_done
    xchgq   %rdx, %r11
.Lc15b_done:

    # (2,6): r8, r13
    cmpq    %r8, %r13
    jle     .Lc26b_done
    xchgq   %r8, %r13
.Lc26b_done:

    # (0,4): rax, r10
    cmpq    %rax, %r10
    jle     .Lc04b_done
    xchgq   %rax, %r10
.Lc04b_done:

    # (1,5): rdx, r11
    cmpq    %rdx, %r11
    jle     .Lc15c_done
    xchgq   %rdx, %r11
.Lc15c_done:

    # (2,6): r8, r13
    cmpq    %r8, %r13
    jle     .Lc26c_done
    xchgq   %r8, %r13
.Lc26c_done:

    # (3,7): r9, r14
    cmpq    %r9, %r14
    jle     .Lc37b_done
    xchgq   %r9, %r14
.Lc37b_done:

    # (1,3): rdx, r9
    cmpq    %rdx, %r9
    jle     .Lc13b_done
    xchgq   %rdx, %r9
.Lc13b_done:

    # (5,7): r11, r14
    cmpq    %r11, %r14
    jle     .Lc57b_done
    xchgq   %r11, %r14
.Lc57b_done:

    # (0,2): rax, r8
    cmpq    %rax, %r8
    jle     .Lc02b_done
    xchgq   %rax, %r8
.Lc02b_done:

    # (4,6): r10, r13
    cmpq    %r10, %r13
    jle     .Lc46b_done
    xchgq   %r10, %r13
.Lc46b_done:

    # (0,1): rax, rdx
    cmpq    %rax, %rdx
    jle     .Lc01b_done
    xchgq   %rax, %rdx
.Lc01b_done:

    # (2,3): r8, r9
    cmpq    %r8, %r9
    jle     .Lc23b_done
    xchgq   %r8, %r9
.Lc23b_done:

    # (4,5): r10, r11
    cmpq    %r10, %r11
    jle     .Lc45b_done
    xchgq   %r10, %r11
.Lc45b_done:

    # (6,7): r13, r14
    cmpq    %r13, %r14
    jle     .Lc67b_done
    xchgq   %r13, %r14
.Lc67b_done:

    # Store back
    movq    %rax,  0(%r12)
    movq    %rdx,  8(%r12)
    movq    %r8,   16(%r12)
    movq    %r9,   24(%r12)
    movq    %r10,  32(%r12)
    movq    %r11,  40(%r12)
    movq    %r13,  48(%r12)
    movq    %r14,  56(%r12)

    # Advance pointer
    addq    $64, %r12
    decq    %rcx
    jne     .Lloop

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
