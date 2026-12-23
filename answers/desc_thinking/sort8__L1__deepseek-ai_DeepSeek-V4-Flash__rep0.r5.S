    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// rdi = n, rsi = a
sort8:
    // rcx = number of groups of 8
    movq    %rdi, %rcx
    shrq    $3, %rcx

.Lloop:
    testq   %rcx, %rcx
    jz      .Ldone

    // Load 8 elements
    movq    (%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    // Sorting network (8 elements, 19 comparators)
    // Step 1: (0,1),(2,3),(4,5),(6,7)
    cmpq    %r9, %r8
    jle     .L1
    xchgq   %r8, %r9
.L1:
    cmpq    %r11, %r10
    jle     .L2
    xchgq   %r10, %r11
.L2:
    cmpq    %r13, %r12
    jle     .L3
    xchgq   %r12, %r13
.L3:
    cmpq    %r15, %r14
    jle     .L4
    xchgq   %r14, %r15
.L4:

    // Step 2: (0,2),(1,3),(4,6),(5,7)
    cmpq    %r10, %r8
    jle     .L5
    xchgq   %r8, %r10
.L5:
    cmpq    %r11, %r9
    jle     .L6
    xchgq   %r9, %r11
.L6:
    cmpq    %r14, %r12
    jle     .L7
    xchgq   %r12, %r14
.L7:
    cmpq    %r15, %r13
    jle     .L8
    xchgq   %r13, %r15
.L8:

    // Step 3: (0,4),(1,5),(2,6),(3,7)
    cmpq    %r12, %r8
    jle     .L9
    xchgq   %r8, %r12
.L9:
    cmpq    %r13, %r9
    jle     .L10
    xchgq   %r9, %r13
.L10:
    cmpq    %r14, %r10
    jle     .L11
    xchgq   %r10, %r14
.L11:
    cmpq    %r15, %r11
    jle     .L12
    xchgq   %r11, %r15
.L12:

    // Step 4: (1,2),(3,4),(5,6)
    cmpq    %r10, %r9
    jle     .L13
    xchgq   %r9, %r10
.L13:
    cmpq    %r12, %r11
    jle     .L14
    xchgq   %r11, %r12
.L14:
    cmpq    %r14, %r13
    jle     .L15
    xchgq   %r13, %r14
.L15:

    // Step 5: (2,3),(4,5)
    cmpq    %r11, %r10
    jle     .L16
    xchgq   %r10, %r11
.L16:
    cmpq    %r13, %r12
    jle     .L17
    xchgq   %r12, %r13
.L17:

    // Step 6: (3,4)
    cmpq    %r12, %r11
    jle     .L18
    xchgq   %r11, %r12
.L18:

    // Store sorted results
    movq    %r8, (%rsi)
    movq    %r9, 8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi
    decq    %rcx
    jmp     .Lloop

.Ldone:
    ret
.size sort8, .-sort8
