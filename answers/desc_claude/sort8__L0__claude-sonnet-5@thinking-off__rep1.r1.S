# void sort8(long n, long *a)
# Sorts groups of 8 longs using a fixed 19-comparator sorting network.
# rdi = n, rsi = a

.globl sort8
.type sort8,@function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          # g = 0

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    leaq    (%rsi,%rcx,8), %rax # v = a + g  (rcx is element index g, *8 bytes)

    movq    0(%rax), %r8        # v0
    movq    8(%rax), %r9        # v1
    movq    16(%rax), %r10      # v2
    movq    24(%rax), %r11      # v3
    movq    32(%rax), %r12      # v4
    movq    40(%rax), %r13      # v5
    movq    48(%rax), %r14      # v6
    movq    56(%rax), %r15      # v7

    # {0,1}
    movq    %r8, %rdx
    cmpq    %r9, %rdx
    jle     1f
    movq    %r9, %r8
    movq    %rdx, %r9
1:
    # {2,3}
    movq    %r10, %rdx
    cmpq    %r11, %rdx
    jle     2f
    movq    %r11, %r10
    movq    %rdx, %r11
2:
    # {4,5}
    movq    %r12, %rdx
    cmpq    %r13, %rdx
    jle     3f
    movq    %r13, %r12
    movq    %rdx, %r13
3:
    # {6,7}
    movq    %r14, %rdx
    cmpq    %r15, %rdx
    jle     4f
    movq    %r15, %r14
    movq    %rdx, %r15
4:
    # {0,2}
    movq    %r8, %rdx
    cmpq    %r10, %rdx
    jle     5f
    movq    %r10, %r8
    movq    %rdx, %r10
5:
    # {1,3}
    movq    %r9, %rdx
    cmpq    %r11, %rdx
    jle     6f
    movq    %r11, %r9
    movq    %rdx, %r11
6:
    # {4,6}
    movq    %r12, %rdx
    cmpq    %r14, %rdx
    jle     7f
    movq    %r14, %r12
    movq    %rdx, %r14
7:
    # {5,7}
    movq    %r13, %rdx
    cmpq    %r15, %rdx
    jle     8f
    movq    %r15, %r13
    movq    %rdx, %r15
8:
    # {1,2}
    movq    %r9, %rdx
    cmpq    %r10, %rdx
    jle     9f
    movq    %r10, %r9
    movq    %rdx, %r10
9:
    # {5,6}
    movq    %r13, %rdx
    cmpq    %r14, %rdx
    jle     10f
    movq    %r14, %r13
    movq    %rdx, %r14
10:
    # {0,4}
    movq    %r8, %rdx
    cmpq    %r12, %rdx
    jle     11f
    movq    %r12, %r8
    movq    %rdx, %r12
11:
    # {3,7}
    movq    %r11, %rdx
    cmpq    %r15, %rdx
    jle     12f
    movq    %r15, %r11
    movq    %rdx, %r15
12:
    # {1,5}
    movq    %r9, %rdx
    cmpq    %r13, %rdx
    jle     13f
    movq    %r13, %r9
    movq    %rdx, %r13
13:
    # {2,6}
    movq    %r10, %rdx
    cmpq    %r14, %rdx
    jle     14f
    movq    %r14, %r10
    movq    %rdx, %r14
14:
    # {1,4}
    movq    %r9, %rdx
    cmpq    %r12, %rdx
    jle     15f
    movq    %r12, %r9
    movq    %rdx, %r12
15:
    # {3,6}
    movq    %r11, %rdx
    cmpq    %r14, %rdx
    jle     16f
    movq    %r14, %r11
    movq    %rdx, %r14
16:
    # {2,4}
    movq    %r10, %rdx
    cmpq    %r12, %rdx
    jle     17f
    movq    %r12, %r10
    movq    %rdx, %r12
17:
    # {3,5}
    movq    %r11, %rdx
    cmpq    %r13, %rdx
    jle     18f
    movq    %r13, %r11
    movq    %rdx, %r13
18:
    # {3,4}
    movq    %r11, %rdx
    cmpq    %r12, %rdx
    jle     19f
    movq    %r12, %r11
    movq    %rdx, %r12
19:

    movq    %r8, 0(%rax)
    movq    %r9, 8(%rax)
    movq    %r10, 16(%rax)
    movq    %r11, 24(%rax)
    movq    %r12, 32(%rax)
    movq    %r13, 40(%rax)
    movq    %r14, 48(%rax)
    movq    %r15, 56(%rax)

    addq    $8, %rcx
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size sort8, .-sort8
