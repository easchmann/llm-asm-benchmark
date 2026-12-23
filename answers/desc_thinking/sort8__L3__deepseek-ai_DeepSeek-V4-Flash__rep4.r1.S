    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sort each consecutive group of 8 longs in ascending order.
sort8:
    // rdi = n, rsi = a
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx
    shrq $3, %rcx            // number of groups
    testq %rcx, %rcx
    jz .Ldone

.Lloop:
    // Load 8 longs into ymm0
    vmovdqu (%rsi), %ymm0

    // Sorting network using 8 comparisons, optimized for a single 8-element sort
    // We use a sequence of VPCMPGTQ + VPBLENDVQ-style operations (AVX2)
    // but for simplicity, we use a small unrolled network in registers.

    // Extract to 64-bit general registers for clarity.
    // We'll use rax, rbx, rcx, rdx, r8, r9, r10, r11 as scratch.
    vmovq %xmm0, %rax
    vpextrq $1, %xmm0, %rbx
    vpextrq $2, %xmm0, %rcx
    vpextrq $3, %xmm0, %rdx
    vextracti128 $1, %ymm0, %xmm1
    vmovq %xmm1, %r8
    vpextrq $1, %xmm1, %r9
    vpextrq $2, %xmm1, %r10
    vpextrq $3, %xmm1, %r11

    // 8-element sorting network (optimal comparisons = 19)
    // We'll use a known sorted network for width 8.
    // Pairs are: (0,1), (2,3), (4,5), (6,7),
    //            (0,2), (1,3), (4,6), (5,7),
    //            (1,2), (5,6),
    //            (0,4), (1,5), (2,6), (3,7),
    //            (1,4), (3,6), (3,4), (2,5), (2,3)

    // Compare-exchange using a macro-like sequence.
    // We'll inline all.

    // (0,1)
    cmpq %rbx, %rax
    jle 1f
    xchgq %rax, %rbx
1:
    // (2,3)
    cmpq %rdx, %rcx
    jle 2f
    xchgq %rcx, %rdx
2:
    // (4,5)
    cmpq %r9, %r8
    jle 3f
    xchgq %r8, %r9
3:
    // (6,7)
    cmpq %r11, %r10
    jle 4f
    xchgq %r10, %r11
4:
    // (0,2)
    cmpq %rcx, %rax
    jle 5f
    xchgq %rax, %rcx
5:
    // (1,3)
    cmpq %rdx, %rbx
    jle 6f
    xchgq %rbx, %rdx
6:
    // (4,6)
    cmpq %r10, %r8
    jle 7f
    xchgq %r8, %r10
7:
    // (5,7)
    cmpq %r11, %r9
    jle 8f
    xchgq %r9, %r11
8:
    // (1,2)
    cmpq %rcx, %rbx
    jle 9f
    xchgq %rbx, %rcx
9:
    // (5,6)
    cmpq %r10, %r9
    jle 10f
    xchgq %r9, %r10
10:
    // (0,4)
    cmpq %r8, %rax
    jle 11f
    xchgq %rax, %r8
11:
    // (1,5)
    cmpq %r9, %rbx
    jle 12f
    xchgq %rbx, %r9
12:
    // (2,6)
    cmpq %r10, %rcx
    jle 13f
    xchgq %rcx, %r10
13:
    // (3,7)
    cmpq %r11, %rdx
    jle 14f
    xchgq %rdx, %r11
14:
    // (1,4)
    cmpq %r8, %rbx
    jle 15f
    xchgq %rbx, %r8
15:
    // (3,6)
    cmpq %r10, %rdx
    jle 16f
    xchgq %rdx, %r10
16:
    // (3,4)
    cmpq %r8, %rdx
    jle 17f
    xchgq %rdx, %r8
17:
    // (2,5)
    cmpq %r9, %rcx
    jle 18f
    xchgq %rcx, %r9
18:
    // (2,3)
    cmpq %rdx, %rcx
    jle 19f
    xchgq %rcx, %rdx
19:

    // Store back in order
    vmovq %rax, %xmm0
    vpinsrq $1, %rbx, %xmm0, %xmm0
    vpinsrq $2, %rcx, %xmm0, %xmm0
    vpinsrq $3, %rdx, %xmm0, %xmm0
    vmovq %r8, %xmm1
    vpinsrq $1, %r9, %xmm1, %xmm1
    vpinsrq $2, %r10, %xmm1, %xmm1
    vpinsrq $3, %r11, %xmm1, %xmm1
    vinserti128 $1, %xmm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%rsi)

    addq $64, %rsi
    decq %rcx
    jnz .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size sort8, .-sort8
