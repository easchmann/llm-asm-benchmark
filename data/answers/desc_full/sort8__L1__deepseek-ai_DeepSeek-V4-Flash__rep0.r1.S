    .text
    .globl sort8

# void sort8(long n, long *a)
# rdi = n, rsi = a
# n is a positive multiple of 8.

sort8:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r12          # base pointer a
    movq %rdi, %r13          # number of groups = n / 8
    shrq $3, %r13

    xorl %r14d, %r14d        # group index = 0

.Lloop_groups:
    cmpq %r13, %r14
    jae .Ldone

    # pointer to group start
    movq %r14, %r15
    shlq $3, %r15
    addq %r12, %r15

    # load 8 longs
    movq 0(%r15), %rax
    movq 8(%r15), %rbx
    movq 16(%r15), %rcx
    movq 24(%r15), %rdx
    movq 32(%r15), %rsi
    movq 40(%r15), %rdi
    movq 48(%r15), %r8
    movq 56(%r15), %r9

    # ---- Sorting network for 8 elements (optimal, 19 compare-exchange) ----
    # compare-exchange (0,1)
    cmpq %rbx, %rax
    jle 1f
    xchgq %rax, %rbx
1:
    # (2,3)
    cmpq %rdx, %rcx
    jle 2f
    xchgq %rcx, %rdx
2:
    # (4,5)
    cmpq %rdi, %rsi
    jle 3f
    xchgq %rsi, %rdi
3:
    # (6,7)
    cmpq %r9, %r8
    jle 4f
    xchgq %r8, %r9
4:
    # (0,2)
    cmpq %rcx, %rax
    jle 5f
    xchgq %rax, %rcx
5:
    # (1,3)
    cmpq %rdx, %rbx
    jle 6f
    xchgq %rbx, %rdx
6:
    # (4,6)
    cmpq %r8, %rsi
    jle 7f
    xchgq %rsi, %r8
7:
    # (5,7)
    cmpq %r9, %rdi
    jle 8f
    xchgq %rdi, %r9
8:
    # (0,4)
    cmpq %rsi, %rax
    jle 9f
    xchgq %rax, %rsi
9:
    # (1,5)
    cmpq %rdi, %rbx
    jle 10f
    xchgq %rbx, %rdi
10:
    # (2,6)
    cmpq %r8, %rcx
    jle 11f
    xchgq %rcx, %r8
11:
    # (3,7)
    cmpq %r9, %rdx
    jle 12f
    xchgq %rdx, %r9
12:
    # (1,2)
    cmpq %rcx, %rbx
    jle 13f
    xchgq %rbx, %rcx
13:
    # (3,4)
    cmpq %rsi, %rdx
    jle 14f
    xchgq %rdx, %rsi
14:
    # (5,6)
    cmpq %r8, %rdi
    jle 15f
    xchgq %rdi, %r8
15:
    # (1,4)
    cmpq %rsi, %rbx
    jle 16f
    xchgq %rbx, %rsi
16:
    # (2,5)
    cmpq %rdi, %rcx
    jle 17f
    xchgq %rcx, %rdi
17:
    # (3,6)
    cmpq %r8, %rdx
    jle 18f
    xchgq %rdx, %r8
18:
    # (2,4)
    cmpq %rsi, %rcx
    jle 19f
    xchgq %rcx, %rsi
19:
    # (3,5)
    cmpq %rdi, %rdx
    jle 20f
    xchgq %rdx, %rdi
20:
    # (4,5)
    cmpq %rdi, %rsi
    jle 21f
    xchgq %rsi, %rdi
21:

    # store sorted values back
    movq %rax, 0(%r15)
    movq %rbx, 8(%r15)
    movq %rcx, 16(%r15)
    movq %rdx, 24(%r15)
    movq %rsi, 32(%r15)
    movq %rdi, 40(%r15)
    movq %r8, 48(%r15)
    movq %r9, 56(%r15)

    incq %r14
    jmp .Lloop_groups

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size sort8, .-sort8
