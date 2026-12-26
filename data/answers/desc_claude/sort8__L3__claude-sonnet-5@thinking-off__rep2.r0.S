.text
.globl sort8

/*
 * void sort8(long n, long *a)
 * rdi = n, rsi = a
 * Sorts each consecutive group of 8 longs in ascending order.
 * Uses a sorting network (19 compare-exchanges) per group of 8.
 */
sort8:
    # rdi = n, rsi = a
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          # rcx = group index (in elements, step 8)

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    leaq    (%rsi,%rcx,8), %rdx  # rdx = pointer to current group of 8 longs

    # Sorting network for 8 elements (Batcher odd-even mergesort), 19 CEs.
    # Pairs (0-indexed offsets in elements): 
    # Stage: (0,1)(2,3)(4,5)(6,7)
    # (0,2)(1,3)(4,6)(5,7)
    # (1,2)(5,6)(0,4)(3,7)
    # (1,5)(2,6)
    # (1,4)(3,6)
    # (2,4)(3,5)
    # (3,4)

    #define CE(i,j) \
    #   movq i*8(%rdx), %rax ;\
    #   movq j*8(%rdx), %rbx ;\
    #   cmpq %rbx, %rax ;\
    #   movq %rax, %r8 ;\
    #   movq %rbx, %r9 ;\
    #   cmovg %rbx, %rax ;\
    #   cmovg %r8, %rbx ;\
    #   movq %rax, i*8(%rdx) ;\
    #   movq %rbx, j*8(%rdx)

    .macro CE i, j
        movq \i*8(%rdx), %rax
        movq \j*8(%rdx), %rbx
        movq %rax, %r8
        cmpq %rbx, %rax
        cmovg %rbx, %rax
        cmovg %r8, %rbx
        movq %rax, \i*8(%rdx)
        movq %rbx, \j*8(%rdx)
    .endm

    CE 0,1
    CE 2,3
    CE 4,5
    CE 6,7

    CE 0,2
    CE 1,3
    CE 4,6
    CE 5,7

    CE 1,2
    CE 5,6
    CE 0,4
    CE 3,7

    CE 1,5
    CE 2,6

    CE 1,4
    CE 3,6

    CE 2,4
    CE 3,5

    CE 3,4

    addq    $8, %rcx
    jmp     .Lloop

.Ldone:
    ret

.purgem CE
