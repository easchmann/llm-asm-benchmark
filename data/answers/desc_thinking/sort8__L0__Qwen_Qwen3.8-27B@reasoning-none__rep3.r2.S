# x86-64 Linux, System V calling convention
# void sort8(long n, long *a)

.text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n, rsi = a
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r12 = a (base pointer)
    movq %rsi, %r12
    # r13 = n
    movq %rdi, %r13
    # r14 = g (offset, in elements)
    xorl %r14d, %r14d

.sort_outer:
    cmpq %r13, %r14
    jge .sort_done

    # v = a + g
    leaq (,%r14,8), %rbx

    # Comparison 0: (0,1)
    movq 0*8(%rbx), %r15
    movq 1*8(%rbx), %r13
    cmpq %r13, %r15
    jle 1f
    movq %r13, 0*8(%rbx)
    movq %r15, 1*8(%rbx)
1:
    # Comparison 1: (2,3)
    movq 2*8(%rbx), %r15
    movq 3*8(%rbx), %r13
    cmpq %r13, %r15
    jle 2f
    movq %r13, 2*8(%rbx)
    movq %r15, 3*8(%rbx)
2:
    # Comparison 2: (4,5)
    movq 4*8(%rbx), %r15
    movq 5*8(%rbx), %r13
    cmpq %r13, %r15
    jle 3f
    movq %r13, 4*8(%rbx)
    movq %r15, 5*8(%rbx)
3:
    # Comparison 3: (6,7)
    movq 6*8(%rbx), %r15
    movq 7*8(%rbx), %r13
    cmpq %r13, %r15
    jle 4f
    movq %r13, 6*8(%rbx)
    movq %r15, 7*8(%rbx)
4:
    # Comparison 4: (0,2)
    movq 0*8(%rbx), %r15
    movq 2*8(%rbx), %r13
    cmpq %r13, %r15
    jle 5f
    movq %r13, 0*8(%rbx)
    movq %r15, 2*8(%rbx)
5:
    # Comparison 5: (1,3)
    movq 1*8(%rbx), %r15
    movq 3*8(%rbx), %r13
    cmpq %r13, %r15
    jle 6f
    movq %r13, 1*8(%rbx)
    movq %r15, 3*8(%rbx)
6:
    # Comparison 6: (4,6)
    movq 4*8(%rbx), %r15
    movq 6*8(%rbx), %r13
    cmpq %r13, %r15
    jle 7f
    movq %r13, 4*8(%rbx)
    movq %r15, 6*8(%rbx)
7:
    # Comparison 7: (5,7)
    movq 5*8(%rbx), %r15
    movq 7*8(%rbx), %r13
    cmpq %r13, %r15
    jle 8f
    movq %r13, 5*8(%rbx)
    movq %r15, 7*8(%rbx)
8:
    # Comparison 8: (1,2)
    movq 1*8(%rbx), %r15
    movq 2*8(%rbx), %r13
    cmpq %r13, %r15
    jle 9f
    movq %r13, 1*8(%rbx)
    movq %r15, 2*8(%rbx)
9:
    # Comparison 9: (5,6)
    movq 5*8(%rbx), %r15
    movq 6*8(%rbx), %r13
    cmpq %r13, %r15
    jle 10f
    movq %r13, 5*8(%rbx)
    movq %r15, 6*8(%rbx)
10:
    # Comparison 10: (0,4)
    movq 0*8(%rbx), %r15
    movq 4*8(%rbx), %r13
    cmpq %r13, %r15
    jle 11f
    movq %r13, 0*8(%rbx)
    movq %r15, 4*8(%rbx)
11:
    # Comparison 11: (3,7)
    movq 3*8(%rbx), %r15
    movq 7*8(%rbx), %r13
    cmpq %r13, %r15
    jle 12f
    movq %r13, 3*8(%rbx)
    movq %r15, 7*8(%rbx)
12:
    # Comparison 12: (1,5)
    movq 1*8(%rbx), %r15
    movq 5*8(%rbx), %r13
    cmpq %r13, %r15
    jle 13f
    movq %r13, 1*8(%rbx)
    movq %r15, 5*8(%rbx)
13:
    # Comparison 13: (2,6)
    movq 2*8(%rbx), %r15
    movq 6*8(%rbx), %r13
    cmpq %r13, %r15
    jle 14f
    movq %r13, 2*8(%rbx)
    movq %r15, 6*8(%rbx)
14:
    # Comparison 14: (1,4)
    movq 1*8(%rbx), %r15
    movq 4*8(%rbx), %r13
    cmpq %r13, %r15
    jle 15f
    movq %r13, 1*8(%rbx)
    movq %r15, 4*8(%rbx)
15:
    # Comparison 15: (3,6)
    movq 3*8(%rbx), %r15
    movq 6*8(%rbx), %r13
    cmpq %r13, %r15
    jle 16f
    movq %r13, 3*8(%rbx)
    movq %r15, 6*8(%rbx)
16:
    # Comparison 16: (2,4)
    movq 2*8(%rbx), %r15
    movq 4*8(%rbx), %r13
    cmpq %r13, %r15
    jle 17f
    movq %r13, 2*8(%rbx)
    movq %r15, 4*8(%rbx)
17:
    # Comparison 17: (3,5)
    movq 3*8(%rbx), %r15
    movq 5*8(%rbx), %r13
    cmpq %r13, %r15
    jle 18f
    movq %r13, 3*8(%rbx)
    movq %r15, 5*8(%rbx)
18:
    # Comparison 18: (3,4)
    movq 3*8(%rbx), %r15
    movq 4*8(%rbx), %r13
    cmpq %r13, %r15
    jle 19f
    movq %r13, 3*8(%rbx)
    movq %r15, 4*8(%rbx)
19:

    # Restore n
    movq %r13, %rdi
    # r12 = a, rdi = n (restored)
    # Advance to next group
    addq $8, %r14
    jmp .sort_outer

.sort_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size sort8, .-sort8
