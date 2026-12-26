# void sort8(long n, long *a)
# n: rdi, a: rsi
#
# Sorts groups of 8 longs using a sorting network, per group.

.globl sort8
.text
sort8:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorq    %rcx, %rcx          # g = 0

.Lgroup_loop:
    cmpq    %rdi, %rcx
    jge     .Lrestore

    movq    %rsi, %rax
    leaq    (%rax,%rcx,8), %rax # v = a + g  (g scaled by 8 bytes per long)

    movq    0(%rax), %r8
    movq    8(%rax), %r9
    movq    16(%rax), %r10
    movq    24(%rax), %r11
    movq    32(%rax), %r12
    movq    40(%rax), %r13
    movq    48(%rax), %r14
    movq    56(%rax), %r15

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
    jle     1f
    movq    %r11, %r10
    movq    %rdx, %r11
1:
    # {4,5}
    movq    %r12, %rdx
    cmpq    %r13, %rdx
    jle     1f
    movq    %r13, %r12
    movq    %rdx, %r13
1:
    # {6,7}
    movq    %r14, %rdx
    cmpq    %r15, %rdx
    jle     1f
    movq    %r15, %r14
    movq    %rdx, %r15
1:
    # {0,2}
    movq    %r8, %rdx
    cmpq    %r10, %rdx
    jle     1f
    movq    %r10, %r8
    movq    %rdx, %r10
1:
    # {1,3}
    movq    %r9, %rdx
    cmpq    %r11, %rdx
    jle     1f
    movq    %r11, %r9
    movq    %rdx, %r11
1:
    # {4,6}
    movq    %r12, %rdx
    cmpq    %r14, %rdx
    jle     1f
    movq    %r14, %r12
    movq    %rdx, %r14
1:
    # {5,7}
    movq    %r13, %rdx
    cmpq    %r15, %rdx
    jle     1f
    movq    %r15, %r13
    movq    %rdx, %r15
1:
    # {1,2}
    movq    %r9, %rdx
    cmpq    %r10, %rdx
    jle     1f
    movq    %r10, %r9
    movq    %rdx, %r10
1:
    # {5,6}
    movq    %r13, %rdx
    cmpq    %r14, %rdx
    jle     1f
    movq    %r14, %r13
    movq    %rdx, %r14
1:
    # {0,4}
    movq    %r8, %rdx
    cmpq    %r12, %rdx
    jle     1f
    movq    %r12, %r8
    movq    %rdx, %r12
1:
    # {3,7}
    movq    %r11, %rdx
    cmpq    %r15, %rdx
    jle     1f
    movq    %r15, %r11
    movq    %rdx, %r15
1:
    # {1,5}
    movq    %r9, %rdx
    cmpq    %r13, %rdx
    jle     1f
    movq    %r13, %r9
    movq    %rdx, %r13
1:
    # {2,6}
    movq    %r10, %rdx
    cmpq    %r14, %rdx
    jle     1f
    movq    %r14, %r10
    movq    %rdx, %r14
1:
    # {1,4}
    movq    %r9, %rdx
    cmpq    %r12, %rdx
    jle     1f
    movq    %r12, %r9
    movq    %rdx, %r12
1:
    # {3,6}
    movq    %r11, %rdx
    cmpq    %r14, %rdx
    jle     1f
    movq    %r14, %r11
    movq    %rdx, %r14
1:
    # {2,4}
    movq    %r10, %rdx
    cmpq    %r12, %rdx
    jle     1f
    movq    %r12, %r10
    movq    %rdx, %r12
1:
    # {3,5}
    movq    %r11, %rdx
    cmpq    %r13, %rdx
    jle     1f
    movq    %r13, %r11
    movq    %rdx, %r13
1:
    # {3,4}
    movq    %r11, %rdx
    cmpq    %r12, %rdx
    jle     1f
    movq    %r12, %r11
    movq    %rdx, %r12
1:

    movq    %r8, 0(%rax)
    movq    %r9, 8(%rax)
    movq    %r10, 16(%rax)
    movq    %r11, 24(%rax)
    movq    %r12, 32(%rax)
    movq    %r13, 40(%rax)
    movq    %r14, 48(%rax)
    movq    %r15, 56(%rax)

    addq    $8, %rcx
    jmp     .Lgroup_loop

.Lrestore:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret
