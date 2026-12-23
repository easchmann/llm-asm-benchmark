    .text
    .globl sort8
    .type sort8, @function

sort8:
    # void sort8(long n, long *a)
    # %rdi = n, %rsi = a
    # n is a positive multiple of 8

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %r12 = number of groups = n/8
    movq    %rdi, %r12
    shrq    $3, %r12

    .Lgroup_loop:
    cmpq    $0, %r12
    je      .Ldone

    # Load 8 long values from %rsi
    # a[0]=%rax, a[1]=%rbx, a[2]=%rcx, a[3]=%rdx
    # a[4]=%r8,  a[5]=%r9, a[6]=%r10, a[7]=%r11
    movq    (%rsi),       %rax
    movq    8(%rsi),      %rbx
    movq    16(%rsi),     %rcx
    movq    24(%rsi),     %rdx
    movq    32(%rsi),     %r8
    movq    40(%rsi),     %r9
    movq    48(%rsi),     %r10
    movq    56(%rsi),     %r11

    # Compare-exchange macro: if src1 > src2, swap src1 and src2
    # Using %r13 as temporary

    # Phase 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rbx, %rax
    jle     101f
    movq    %rax, %r13
    movq    %rbx, %rax
    movq    %r13, %rbx
101:
    cmpq    %rdx, %rcx
    jle     102f
    movq    %rcx, %r13
    movq    %rdx, %rcx
    movq    %r13, %rdx
102:
    cmpq    %r9, %r8
    jle     103f
    movq    %r8, %r13
    movq    %r9, %r8
    movq    %r13, %r9
103:
    cmpq    %r11, %r10
    jle     104f
    movq    %r10, %r13
    movq    %r11, %r10
    movq    %r13, %r11
104:

    # Phase 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rcx, %rax
    jle     105f
    movq    %rax, %r13
    movq    %rcx, %rax
    movq    %r13, %rcx
105:
    cmpq    %rdx, %rbx
    jle     106f
    movq    %rbx, %r13
    movq    %rdx, %rbx
    movq    %r13, %rdx
106:
    cmpq    %r10, %r8
    jle     107f
    movq    %r8, %r13
    movq    %r10, %r8
    movq    %r13, %r10
107:
    cmpq    %r11, %r9
    jle     108f
    movq    %r9, %r13
    movq    %r11, %r9
    movq    %r13, %r11
108:

    # Phase 3: (0,4), (1,5), (2,6), (3,7)
    cmpq    %r8, %rax
    jle     109f
    movq    %rax, %r13
    movq    %r8, %rax
    movq    %r13, %r8
109:
    cmpq    %r9, %rbx
    jle     110f
    movq    %rbx, %r13
    movq    %r9, %rbx
    movq    %r13, %r9
110:
    cmpq    %r10, %rcx
    jle     111f
    movq    %rcx, %r13
    movq    %r10, %rcx
    movq    %r13, %r10
111:
    cmpq    %r11, %rdx
    jle     112f
    movq    %rdx, %r13
    movq    %r11, %rdx
    movq    %r13, %r11
112:

    # Phase 4: (1,4), (2,5), (3,6)
    cmpq    %r8, %rbx
    jle     113f
    movq    %rbx, %r13
    movq    %r8, %rbx
    movq    %r13, %r8
113:
    cmpq    %r9, %rcx
    jle     114f
    movq    %rcx, %r13
    movq    %r9, %rcx
    movq    %r13, %r9
114:
    cmpq    %r10, %rdx
    jle     115f
    movq    %rdx, %r13
    movq    %r10, %rdx
    movq    %r13, %r10
115:

    # Phase 5: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rcx, %rax
    jle     116f
    movq    %rax, %r13
    movq    %rcx, %rax
    movq    %r13, %rcx
116:
    cmpq    %rdx, %rbx
    jle     117f
    movq    %rbx, %r13
    movq    %rdx, %rbx
    movq    %r13, %rdx
117:
    cmpq    %r10, %r8
    jle     118f
    movq    %r8, %r13
    movq    %r10, %r8
    movq    %r13, %r10
118:
    cmpq    %r11, %r9
    jle     119f
    movq    %r9, %r13
    movq    %r11, %r9
    movq    %r13, %r11
119:

    # Phase 6: (2,4), (3,5), (5,7)
    cmpq    %r8, %rcx
    jle     120f
    movq    %rcx, %r13
    movq    %r8, %rcx
    movq    %r13, %r8
120:
    cmpq    %r9, %rdx
    jle     121f
    movq    %rdx, %r13
    movq    %r9, %rdx
    movq    %r13, %r9
121:
    cmpq    %r11, %r9
    jle     122f
    movq    %r9, %r13
    movq    %r11, %r9
    movq    %r13, %r11
122:

    # Store sorted values back
    movq    %rax, (%rsi)
    movq    %rbx, 8(%rsi)
    movq    %rcx, 16(%rsi)
    movq    %rdx, 24(%rsi)
    movq    %r8, 32(%rsi)
    movq    %r9, 40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    # Advance to next group
    addq    $64, %rsi
    decq    %r12
    jmp     .Lgroup_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
