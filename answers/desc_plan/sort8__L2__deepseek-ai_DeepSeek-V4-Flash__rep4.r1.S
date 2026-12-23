    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# n is a positive multiple of 8, a points to the array.
sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13
    shrq    $3, %r13               # number of groups

    testq   %r13, %r13
    jz      .Ldone

    movq    %rsi, %r12             # current group pointer
    xorl    %ebx, %ebx

.Lloop:
    # Load 8 longs into r8, r9, r10, r11, r14, r15, rax, rcx
    vmovdqu (%r12), %ymm0
    vmovdqu 32(%r12), %ymm1

    vmovq   %xmm0, %r8
    vpextrq $1, %xmm0, %r9
    vextracti128 $1, %ymm0, %xmm2
    vmovq   %xmm2, %r10
    vpextrq $1, %xmm2, %r11

    vmovq   %xmm1, %r14
    vpextrq $1, %xmm1, %r15
    vextracti128 $1, %ymm1, %xmm2
    vmovq   %xmm2, %rax
    vpextrq $1, %xmm2, %rcx

    # Full 8‑element sorting network (ascending)
    # Compare‐exchange steps: (0,1), (2,3), (4,5), (6,7)
    movq    %r8, %rdx
    cmpq    %r9, %rdx
    jle     1f
    xchgq   %r8, %r9
1:
    movq    %r10, %rdx
    cmpq    %r11, %rdx
    jle     2f
    xchgq   %r10, %r11
2:
    movq    %r14, %rdx
    cmpq    %r15, %rdx
    jle     3f
    xchgq   %r14, %r15
3:
    movq    %rax, %rdx
    cmpq    %rcx, %rdx
    jle     4f
    xchgq   %rax, %rcx
4:

    # (0,2), (1,3), (4,6), (5,7)
    movq    %r8, %rdx
    cmpq    %r10, %rdx
    jle     5f
    xchgq   %r8, %r10
5:
    movq    %r9, %rdx
    cmpq    %r11, %rdx
    jle     6f
    xchgq   %r9, %r11
6:
    movq    %r14, %rdx
    cmpq    %rax, %rdx
    jle     7f
    xchgq   %r14, %rax
7:
    movq    %r15, %rdx
    cmpq    %rcx, %rdx
    jle     8f
    xchgq   %r15, %rcx
8:

    # (1,2), (5,6)
    movq    %r9, %rdx
    cmpq    %r10, %rdx
    jle     9f
    xchgq   %r9, %r10
9:
    movq    %r15, %rdx
    cmpq    %rax, %rdx
    jle     10f
    xchgq   %r15, %rax
10:

    # (0,1), (2,3), (4,5), (6,7)
    movq    %r8, %rdx
    cmpq    %r9, %rdx
    jle     11f
    xchgq   %r8, %r9
11:
    movq    %r10, %rdx
    cmpq    %r11, %rdx
    jle     12f
    xchgq   %r10, %r11
12:
    movq    %r14, %rdx
    cmpq    %r15, %rdx
    jle     13f
    xchgq   %r14, %r15
13:
    movq    %rax, %rdx
    cmpq    %rcx, %rdx
    jle     14f
    xchgq   %rax, %rcx
14:

    # (0,4), (1,5), (2,6), (3,7)
    movq    %r8, %rdx
    cmpq    %r14, %rdx
    jle     15f
    xchgq   %r8, %r14
15:
    movq    %r9, %rdx
    cmpq    %r15, %rdx
    jle     16f
    xchgq   %r9, %r15
16:
    movq    %r10, %rdx
    cmpq    %rax, %rdx
    jle     17f
    xchgq   %r10, %rax
17:
    movq    %r11, %rdx
    cmpq    %rcx, %rdx
    jle     18f
    xchgq   %r11, %rcx
18:

    # (1,2), (3,4), (5,6)
    movq    %r9, %rdx
    cmpq    %r10, %rdx
    jle     19f
    xchgq   %r9, %r10
19:
    movq    %r11, %rdx
    cmpq    %r14, %rdx
    jle     20f
    xchgq   %r11, %r14
20:
    movq    %r15, %rdx
    cmpq    %rax, %rdx
    jle     21f
    xchgq   %r15, %rax
21:

    # (2,3), (4,5)
    movq    %r10, %rdx
    cmpq    %r11, %rdx
    jle     22f
    xchgq   %r10, %r11
22:
    movq    %r14, %rdx
    cmpq    %r15, %rdx
    jle     23f
    xchgq   %r14, %r15
23:

    # (0,1), (2,3), (4,5), (6,7)
    movq    %r8, %rdx
    cmpq    %r9, %rdx
    jle     24f
    xchgq   %r8, %r9
24:
    movq    %r10, %rdx
    cmpq    %r11, %rdx
    jle     25f
    xchgq   %r10, %r11
25:
    movq    %r14, %rdx
    cmpq    %r15, %rdx
    jle     26f
    xchgq   %r14, %r15
26:
    movq    %rax, %rdx
    cmpq    %rcx, %rdx
    jle     27f
    xchgq   %rax, %rcx
27:

    # Now sorted: r8 <= r9 <= r10 <= r11 <= r14 <= r15 <= rax <= rcx
    # Pack back into YMM
    vmovq   %r8, %xmm0
    vpinsrq $1, %r9, %xmm0, %xmm0
    vmovq   %r10, %xmm2
    vpinsrq $1, %r11, %xmm2, %xmm2
    vinserti128 $1, %xmm2, %ymm0, %ymm0

    vmovq   %r14, %xmm1
    vpinsrq $1, %r15, %xmm1, %xmm1
    vmovq   %rax, %xmm2
    vpinsrq $1, %rcx, %xmm2, %xmm2
    vinserti128 $1, %xmm2, %ymm1, %ymm1

    vmovdqu %ymm0, (%r12)
    vmovdqu %ymm1, 32(%r12)

    addq    $64, %r12
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
