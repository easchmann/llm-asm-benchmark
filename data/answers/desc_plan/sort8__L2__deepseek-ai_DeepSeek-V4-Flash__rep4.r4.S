    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# n is positive multiple of 8, a points to array of n longs
sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r13
    shrq    $3, %r13               # number of groups = n/8
    testq   %r13, %r13
    jz      .Ldone

    movq    %rsi, %r12             # current group pointer
    xorl    %ebx, %ebx

.Lloop:
    # Load 8 longs into r8, r9, r10, r11, rax, rcx, rdx, rsi
    movq    (%r12), %r8
    movq    8(%r12), %r9
    movq    16(%r12), %r10
    movq    24(%r12), %r11
    movq    32(%r12), %rax
    movq    40(%r12), %rcx
    movq    48(%r12), %rdx
    movq    56(%r12), %rsi

    # Sorting network for 8 elements (ascending)
    # Well-known network with 19 compare-exchange stages
    # We'll use rdi as a temporary register (it's caller-saved)

    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    jle     .L1_skip01
    movq    %r8, %rdi
    movq    %r9, %r8
    movq    %rdi, %r9
.L1_skip01:
    cmpq    %r11, %r10
    jle     .L1_skip23
    movq    %r10, %rdi
    movq    %r11, %r10
    movq    %rdi, %r11
.L1_skip23:
    cmpq    %rcx, %rax
    jle     .L1_skip45
    movq    %rax, %rdi
    movq    %rcx, %rax
    movq    %rdi, %rcx
.L1_skip45:
    cmpq    %rsi, %rdx
    jle     .L1_skip67
    movq    %rdx, %rdi
    movq    %rsi, %rdx
    movq    %rdi, %rsi
.L1_skip67:

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %r10, %r8
    jle     .L2_skip02
    movq    %r8, %rdi
    movq    %r10, %r8
    movq    %rdi, %r10
.L2_skip02:
    cmpq    %r11, %r9
    jle     .L2_skip13
    movq    %r9, %rdi
    movq    %r11, %r9
    movq    %rdi, %r11
.L2_skip13:
    cmpq    %rdx, %rax
    jle     .L2_skip46
    movq    %rax, %rdi
    movq    %rdx, %rax
    movq    %rdi, %rdx
.L2_skip46:
    cmpq    %rsi, %rcx
    jle     .L2_skip57
    movq    %rcx, %rdi
    movq    %rsi, %rcx
    movq    %rdi, %rsi
.L2_skip57:

    # Stage 3: (1,2), (5,6)
    cmpq    %r10, %r9
    jle     .L3_skip12
    movq    %r9, %rdi
    movq    %r10, %r9
    movq    %rdi, %r10
.L3_skip12:
    cmpq    %rdx, %rcx
    jle     .L3_skip56
    movq    %rcx, %rdi
    movq    %rdx, %rcx
    movq    %rdi, %rdx
.L3_skip56:

    # Stage 4: (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    jle     .L4_skip01
    movq    %r8, %rdi
    movq    %r9, %r8
    movq    %rdi, %r9
.L4_skip01:
    cmpq    %r11, %r10
    jle     .L4_skip23
    movq    %r10, %rdi
    movq    %r11, %r10
    movq    %rdi, %r11
.L4_skip23:
    cmpq    %rcx, %rax
    jle     .L4_skip45
    movq    %rax, %rdi
    movq    %rcx, %rax
    movq    %rdi, %rcx
.L4_skip45:
    cmpq    %rsi, %rdx
    jle     .L4_skip67
    movq    %rdx, %rdi
    movq    %rsi, %rdx
    movq    %rdi, %rsi
.L4_skip67:

    # Stage 5: (0,4), (1,5), (2,6), (3,7)
    cmpq    %rax, %r8
    jle     .L5_skip04
    movq    %r8, %rdi
    movq    %rax, %r8
    movq    %rdi, %rax
.L5_skip04:
    cmpq    %rcx, %r9
    jle     .L5_skip15
    movq    %r9, %rdi
    movq    %rcx, %r9
    movq    %rdi, %rcx
.L5_skip15:
    cmpq    %rdx, %r10
    jle     .L5_skip26
    movq    %r10, %rdi
    movq    %rdx, %r10
    movq    %rdi, %rdx
.L5_skip26:
    cmpq    %rsi, %r11
    jle     .L5_skip37
    movq    %r11, %rdi
    movq    %rsi, %r11
    movq    %rdi, %rsi
.L5_skip37:

    # Stage 6: (1,2), (3,4), (5,6)
    cmpq    %r10, %r9
    jle     .L6_skip12
    movq    %r9, %rdi
    movq    %r10, %r9
    movq    %rdi, %r10
.L6_skip12:
    cmpq    %rax, %r11
    jle     .L6_skip34
    movq    %r11, %rdi
    movq    %rax, %r11
    movq    %rdi, %rax
.L6_skip34:
    cmpq    %rdx, %rcx
    jle     .L6_skip56
    movq    %rcx, %rdi
    movq    %rdx, %rcx
    movq    %rdi, %rdx
.L6_skip56:

    # Stage 7: (2,3), (4,5)
    cmpq    %r11, %r10
    jle     .L7_skip23
    movq    %r10, %rdi
    movq    %r11, %r10
    movq    %rdi, %r11
.L7_skip23:
    cmpq    %rdx, %rax
    jle     .L7_skip45
    movq    %rax, %rdi
    movq    %rdx, %rax
    movq    %rdi, %rdx
.L7_skip45:

    # Store back sorted values
    movq    %r8, (%r12)
    movq    %r9, 8(%r12)
    movq    %r10, 16(%r12)
    movq    %r11, 24(%r12)
    movq    %rax, 32(%r12)
    movq    %rcx, 40(%r12)
    movq    %rdx, 48(%r12)
    movq    %rsi, 56(%r12)

    addq    $64, %r12
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lloop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
