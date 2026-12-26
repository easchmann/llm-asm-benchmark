# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in ascending order.
#
# Approach: for each group of 8 elements, load into registers and
# run a sorting network using scalar compare-and-swap (CMOVs) to
# avoid branches. 8-element sorting network with 19 compare-exchange
# operations (Batcher's odd-even merge sort for n=8).

.globl sort8
.text
.type sort8,@function

sort8:
    # rdi = n, rsi = a
    # number of groups = n / 8
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %rcx
    shrq $3, %rcx
    testq %rcx, %rcx
    jz .Ldone

.Lgroup_loop:
    # Load 8 elements from rsi into r8..r15
    movq  0(%rsi), %r8
    movq  8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Sorting network (Batcher odd-even mergesort for 8 elements)
    # Compare-and-swap pairs (indices 0-based: r8=0 r9=1 r10=2 r11=3
    # r12=4 r13=5 r14=6 r15=7)
    # Using macro-like sequence of CAS(a,b) -> min(a,b), max in pair

    # Stage 1: (0,1)(2,3)(4,5)(6,7)
    movq %r8, %rax
    cmpq %r9, %rax
    cmovgq %r9, %rax
    cmovgq %r8, %r9
    movq %rax, %r8

    movq %r10, %rax
    cmpq %r11, %rax
    cmovgq %r11, %rax
    cmovgq %r10, %r11
    movq %rax, %r10

    movq %r12, %rax
    cmpq %r13, %rax
    cmovgq %r13, %rax
    cmovgq %r12, %r13
    movq %rax, %r12

    movq %r14, %rax
    cmpq %r15, %rax
    cmovgq %r15, %rax
    cmovgq %r14, %r15
    movq %rax, %r14

    # Stage 2: (0,2)(1,3)(4,6)(5,7)
    movq %r8, %rax
    cmpq %r10, %rax
    cmovgq %r10, %rax
    cmovgq %r8, %r10
    movq %rax, %r8

    movq %r9, %rax
    cmpq %r11, %rax
    cmovgq %r11, %rax
    cmovgq %r9, %r11
    movq %rax, %r9

    movq %r12, %rax
    cmpq %r14, %rax
    cmovgq %r14, %rax
    cmovgq %r12, %r14
    movq %rax, %r12

    movq %r13, %rax
    cmpq %r15, %rax
    cmovgq %r15, %rax
    cmovgq %r13, %r15
    movq %rax, %r13

    # Stage 3: (1,2)(5,6)
    movq %r9, %rax
    cmpq %r10, %rax
    cmovgq %r10, %rax
    cmovgq %r9, %r10
    movq %rax, %r9

    movq %r13, %rax
    cmpq %r14, %rax
    cmovgq %r14, %rax
    cmovgq %r13, %r14
    movq %rax, %r13

    # Stage 4: (0,4)(1,5)(2,6)(3,7)
    movq %r8, %rax
    cmpq %r12, %rax
    cmovgq %r12, %rax
    cmovgq %r8, %r12
    movq %rax, %r8

    movq %r9, %rax
    cmpq %r13, %rax
    cmovgq %r13, %rax
    cmovgq %r9, %r13
    movq %rax, %r9

    movq %r10, %rax
    cmpq %r14, %rax
    cmovgq %r14, %rax
    cmovgq %r10, %r14
    movq %rax, %r10

    movq %r11, %rax
    cmpq %r15, %rax
    cmovgq %r15, %rax
    cmovgq %r11, %r15
    movq %rax, %r11

    # Stage 5: (2,4)(3,5)
    movq %r10, %rax
    cmpq %r12, %rax
    cmovgq %r12, %rax
    cmovgq %r10, %r12
    movq %rax, %r10

    movq %r11, %rax
    cmpq %r13, %rax
    cmovgq %r13, %rax
    cmovgq %r11, %r13
    movq %rax, %r11

    # Stage 6: (1,2)(3,4)(5,6)
    movq %r9, %rax
    cmpq %r10, %rax
    cmovgq %r10, %rax
    cmovgq %r9, %r10
    movq %rax, %r9

    movq %r11, %rax
    cmpq %r12, %rax
    cmovgq %r12, %rax
    cmovgq %r11, %r12
    movq %rax, %r11

    movq %r13, %rax
    cmpq %r14, %rax
    cmovgq %r14, %rax
    cmovgq %r13, %r14
    movq %rax, %r13

    # Store sorted results back
    movq %r8,   0(%rsi)
    movq %r9,   8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi
    decq %rcx
    jnz .Lgroup_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
