    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sort each group of 8 consecutive longs in ascending order.
sort8:
    // rdi = n (multiple of 8), rsi = a
    movq %rdi, %rcx
    shrq $3, %rcx            // number of groups
    testq %rcx, %rcx
    jz .Ldone

.Lloop:
    // For this group of 8, we use a sorting network via registers.
    // We will use r8-r15 (callee-saved) to hold the values.
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    // Sorting network: 7 passes of compare-exchange adjacent
    // (Bubble sort, but with fixed 8 elements)
    // Pass 1
    cmpq %r9, %r8
    jle 1f
    xchgq %r8, %r9
1:
    cmpq %r10, %r9
    jle 2f
    xchgq %r9, %r10
2:
    cmpq %r11, %r10
    jle 3f
    xchgq %r10, %r11
3:
    cmpq %r12, %r11
    jle 4f
    xchgq %r11, %r12
4:
    cmpq %r13, %r12
    jle 5f
    xchgq %r12, %r13
5:
    cmpq %r14, %r13
    jle 6f
    xchgq %r13, %r14
6:
    cmpq %r15, %r14
    jle 7f
    xchgq %r14, %r15
7:
    // Pass 2
    cmpq %r9, %r8
    jle 8f
    xchgq %r8, %r9
8:
    cmpq %r10, %r9
    jle 9f
    xchgq %r9, %r10
9:
    cmpq %r11, %r10
    jle 10f
    xchgq %r10, %r11
10:
    cmpq %r12, %r11
    jle 11f
    xchgq %r11, %r12
11:
    cmpq %r13, %r12
    jle 12f
    xchgq %r12, %r13
12:
    cmpq %r14, %r13
    jle 13f
    xchgq %r13, %r14
13:
    cmpq %r15, %r14
    jle 14f
    xchgq %r14, %r15
14:
    // Pass 3
    cmpq %r9, %r8
    jle 15f
    xchgq %r8, %r9
15:
    cmpq %r10, %r9
    jle 16f
    xchgq %r9, %r10
16:
    cmpq %r11, %r10
    jle 17f
    xchgq %r10, %r11
17:
    cmpq %r12, %r11
    jle 18f
    xchgq %r11, %r12
18:
    cmpq %r13, %r12
    jle 19f
    xchgq %r12, %r13
19:
    cmpq %r14, %r13
    jle 20f
    xchgq %r13, %r14
20:
    cmpq %r15, %r14
    jle 21f
    xchgq %r14, %r15
21:
    // Pass 4
    cmpq %r9, %r8
    jle 22f
    xchgq %r8, %r9
22:
    cmpq %r10, %r9
    jle 23f
    xchgq %r9, %r10
23:
    cmpq %r11, %r10
    jle 24f
    xchgq %r10, %r11
24:
    cmpq %r12, %r11
    jle 25f
    xchgq %r11, %r12
25:
    cmpq %r13, %r12
    jle 26f
    xchgq %r12, %r13
26:
    cmpq %r14, %r13
    jle 27f
    xchgq %r13, %r14
27:
    cmpq %r15, %r14
    jle 28f
    xchgq %r14, %r15
28:
    // Pass 5
    cmpq %r9, %r8
    jle 29f
    xchgq %r8, %r9
29:
    cmpq %r10, %r9
    jle 30f
    xchgq %r9, %r10
30:
    cmpq %r11, %r10
    jle 31f
    xchgq %r10, %r11
31:
    cmpq %r12, %r11
    jle 32f
    xchgq %r11, %r12
32:
    cmpq %r13, %r12
    jle 33f
    xchgq %r12, %r13
33:
    cmpq %r14, %r13
    jle 34f
    xchgq %r13, %r14
34:
    cmpq %r15, %r14
    jle 35f
    xchgq %r14, %r15
35:
    // Pass 6
    cmpq %r9, %r8
    jle 36f
    xchgq %r8, %r9
36:
    cmpq %r10, %r9
    jle 37f
    xchgq %r9, %r10
37:
    cmpq %r11, %r10
    jle 38f
    xchgq %r10, %r11
38:
    cmpq %r12, %r11
    jle 39f
    xchgq %r11, %r12
39:
    cmpq %r13, %r12
    jle 40f
    xchgq %r12, %r13
40:
    cmpq %r14, %r13
    jle 41f
    xchgq %r13, %r14
41:
    cmpq %r15, %r14
    jle 42f
    xchgq %r14, %r15
42:
    // Pass 7
    cmpq %r9, %r8
    jle 43f
    xchgq %r8, %r9
43:
    cmpq %r10, %r9
    jle 44f
    xchgq %r9, %r10
44:
    cmpq %r11, %r10
    jle 45f
    xchgq %r10, %r11
45:
    cmpq %r12, %r11
    jle 46f
    xchgq %r11, %r12
46:
    cmpq %r13, %r12
    jle 47f
    xchgq %r12, %r13
47:
    cmpq %r14, %r13
    jle 48f
    xchgq %r13, %r14
48:
    cmpq %r15, %r14
    jle 49f
    xchgq %r14, %r15
49:

    // Store back sorted values
    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi
    decq %rcx
    jnz .Lloop

.Ldone:
    ret
.size sort8, .-sort8
