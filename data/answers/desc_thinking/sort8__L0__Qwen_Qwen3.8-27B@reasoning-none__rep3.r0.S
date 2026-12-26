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
    xorl %r14, %r14

.sort_outer:
    cmpq %r13, %r14
    jge .sort_done

    # v = a + g
    leaq (,%r14,8), %rbx

    # Load 8 longs into xmm registers
    # Each pair will go into a register
    movdqa 0*8(%rbx), %xmm0   # v[0], v[1]
    movdqa 2*8(%rbx), %xmm1   # v[2], v[3]
    movdqa 4*8(%rbx), %xmm2   # v[4], v[5]
    movdqa 6*8(%rbx), %xmm3   # v[6], v[7]

    # We'll use additional registers to hold intermediates
    # For each comparison, we need to compare two 64-bit values and conditionally swap.
    # We'll do this scalarly for clarity, operating on the memory locations directly
    # after loading, but since we loaded into xmm, let's work with memory directly.
    # Actually, let me just do everything in memory to keep it simple.

    # Let's reload from memory each time for the network operations.
    # The network has 19 comparisons.

    # Comparison 0: (0,1)
    movq 0*8(%rbx), %r15
    movq 1*8(%rbx), %r14
    cmpq %r14, %r15
    jle 1f
    movq %r14, 0*8(%rbx)
    movq %r15, 1*8(%rbx)
1:
    # Comparison 1: (2,3)
    movq 2*8(%rbx), %r15
    movq 3*8(%rbx), %r14
    cmpq %r14, %r15
    jle 2f
    movq %r14, 2*8(%rbx)
    movq %r15, 3*8(%rbx)
2:
    # Comparison 2: (4,5)
    movq 4*8(%rbx), %r15
    movq 5*8(%rbx), %r14
    cmpq %r14, %r15
    jle 3f
    movq %r14, 4*8(%rbx)
    movq %r15, 5*8(%rbx)
3:
    # Comparison 3: (6,7)
    movq 6*8(%rbx), %r15
    movq 7*8(%rbx), %r14
    cmpq %r14, %r15
    jle 4f
    movq %r14, 6*8(%rbx)
    movq %r15, 7*8(%rbx)
4:
    # Comparison 4: (0,2)
    movq 0*8(%rbx), %r15
    movq 2*8(%rbx), %r14
    cmpq %r14, %r15
    jle 5f
    movq %r14, 0*8(%rbx)
    movq %r15, 2*8(%rbx)
5:
    # Comparison 5: (1,3)
    movq 1*8(%rbx), %r15
    movq 3*8(%rbx), %r14
    cmpq %r14, %r15
    jle 6f
    movq %r14, 1*8(%rbx)
    movq %r15, 3*8(%rbx)
6:
    # Comparison 6: (4,6)
    movq 4*8(%rbx), %r15
    movq 6*8(%rbx), %r14
    cmpq %r14, %r15
    jle 7f
    movq %r14, 4*8(%rbx)
    movq %r15, 6*8(%rbx)
7:
    # Comparison 7: (5,7)
    movq 5*8(%rbx), %r15
    movq 7*8(%rbx), %r14
    cmpq %r14, %r15
    jle 8f
    movq %r14, 5*8(%rbx)
    movq %r15, 7*8(%rbx)
8:
    # Comparison 8: (1,2)
    movq 1*8(%rbx), %r15
    movq 2*8(%rbx), %r14
    cmpq %r14, %r15
    jle 9f
    movq %r14, 1*8(%rbx)
    movq %r15, 2*8(%rbx)
9:
    # Comparison 9: (5,6)
    movq 5*8(%rbx), %r15
    movq 6*8(%rbx), %r14
    cmpq %r14, %r15
    jle 10f
    movq %r14, 5*8(%rbx)
    movq %r15, 6*8(%rbx)
10:
    # Comparison 10: (0,4)
    movq 0*8(%rbx), %r15
    movq 4*8(%rbx), %r14
    cmpq %r14, %r15
    jle 11f
    movq %r14, 0*8(%rbx)
    movq %r15, 4*8(%rbx)
11:
    # Comparison 11: (3,7)
    movq 3*8(%rbx), %r15
    movq 7*8(%rbx), %r14
    cmpq %r14, %r15
    jle 12f
    movq %r14, 3*8(%rbx)
    movq %r15, 7*8(%rbx)
12:
    # Comparison 12: (1,5)
    movq 1*8(%rbx), %r15
    movq 5*8(%rbx), %r14
    cmpq %r14, %r15
    jle 13f
    movq %r14, 1*8(%rbx)
    movq %r15, 5*8(%rbx)
13:
    # Comparison 13: (2,6)
    movq 2*8(%rbx), %r15
    movq 6*8(%rbx), %r14
    cmpq %r14, %r15
    jle 14f
    movq %r14, 2*8(%rbx)
    movq %r15, 6*8(%rbx)
14:
    # Comparison 14: (1,4)
    movq 1*8(%rbx), %r15
    movq 4*8(%rbx), %r14
    cmpq %r14, %r15
    jle 15f
    movq %r14, 1*8(%rbx)
    movq %r15, 4*8(%rbx)
15:
    # Comparison 15: (3,6)
    movq 3*8(%rbx), %r15
    movq 6*8(%rbx), %r14
    cmpq %r14, %r15
    jle 16f
    movq %r14, 3*8(%rbx)
    movq %r15, 6*8(%rbx)
16:
    # Comparison 16: (2,4)
    movq 2*8(%rbx), %r15
    movq 4*8(%rbx), %r14
    cmpq %r14, %r15
    jle 17f
    movq %r14, 2*8(%rbx)
    movq %r15, 4*8(%rbx)
17:
    # Comparison 17: (3,5)
    movq 3*8(%rbx), %r15
    movq 5*8(%rbx), %r14
    cmpq %r14, %r15
    jle 18f
    movq %r14, 3*8(%rbx)
    movq %r15, 5*8(%rbx)
18:
    # Comparison 18: (3,4)
    movq 3*8(%rbx), %r15
    movq 4*8(%rbx), %r14
    cmpq %r14, %r15
    jle 19f
    movq %r14, 3*8(%rbx)
    movq %r15, 4*8(%rbx)
19:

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
