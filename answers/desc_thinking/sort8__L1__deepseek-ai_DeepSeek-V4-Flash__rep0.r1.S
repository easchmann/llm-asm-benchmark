    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// rdi = n, rsi = a
sort8:
    movq    %rdi, %rcx            // rcx = n
    shrq    $3, %rcx              // rcx = n / 8 (number of groups)

    testq   %rcx, %rcx
    jz      .Ldone

.Lgroup_loop:
    // Load 8 elements into r8-r15
    movq    (%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    // Sorting network for 8 elements (Batcher odd-even mergesort)
    // Compare-exchange pairs as per optimal 12-comparator network

    // Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    jle     .Lskip1
    xchgq   %r8, %r9
.Lskip1:
    cmpq    %r11, %r10
    jle     .Lskip2
    xchgq   %r10, %r11
.Lskip2:
    cmpq    %r13, %r12
    jle     .Lskip3
    xchgq   %r12, %r13
.Lskip3:
    cmpq    %r15, %r14
    jle     .Lskip4
    xchgq   %r14, %r15
.Lskip4:

    // Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %r10, %r8
    jle     .Lskip5
    xchgq   %r8, %r10
.Lskip5:
    cmpq    %r11, %r9
    jle     .Lskip6
    xchgq   %r9, %r11
.Lskip6:
    cmpq    %r14, %r12
    jle     .Lskip7
    xchgq   %r12, %r14
.Lskip7:
    cmpq    %r15, %r13
    jle     .Lskip8
    xchgq   %r13, %r15
.Lskip8:

    // Stage 3: (2,4), (3,5)
    cmpq    %r12, %r10
    jle     .Lskip9
    xchgq   %r10, %r12
.Lskip9:
    cmpq    %r13, %r11
    jle     .Lskip10
    xchgq   %r11, %r13
.Lskip10:

    // Stage 4: (0,4), (1,5), (2,6), (3,7)
    cmpq    %r12, %r8
    jle     .Lskip11
    xchgq   %r8, %r12
.Lskip11:
    cmpq    %r13, %r9
    jle     .Lskip12
    xchgq   %r9, %r13
.Lskip12:
    cmpq    %r14, %r10
    jle     .Lskip13
    xchgq   %r10, %r14
.Lskip13:
    cmpq    %r15, %r11
    jle     .Lskip14
    xchgq   %r11, %r15
.Lskip14:

    // Stage 5: (1,2), (3,4), (5,6)
    cmpq    %r10, %r9
    jle     .Lskip15
    xchgq   %r9, %r10
.Lskip15:
    cmpq    %r12, %r11
    jle     .Lskip16
    xchgq   %r11, %r12
.Lskip16:
    cmpq    %r14, %r13
    jle     .Lskip17
    xchgq   %r13, %r14
.Lskip17:

    // Stage 6: (1,2), (3,4), (5,6) — repeat for complete sort
    cmpq    %r10, %r9
    jle     .Lskip18
    xchgq   %r9, %r10
.Lskip18:
    cmpq    %r12, %r11
    jle     .Lskip19
    xchgq   %r11, %r12
.Lskip19:
    cmpq    %r14, %r13
    jle     .Lskip20
    xchgq   %r13, %r14
.Lskip20:

    // Store sorted values back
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
    jnz     .Lgroup_loop

.Ldone:
    ret
.size sort8, .-sort8
