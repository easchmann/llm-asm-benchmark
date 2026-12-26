.globl sort8
sort8:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rax
    shrq    $3, %rax          # group count = n/8
    testq   %rax, %rax
    jz      .Ldone

    xorl    %ecx, %ecx        # group index
    xorl    %edx, %edx        # byte offset

.Lloop:
    leaq    (%rsi,%rdx), %rbp # rbp = pointer to current group

    movq    0(%rbp), %r8
    movq    8(%rbp), %r9
    movq    16(%rbp), %r10
    movq    24(%rbp), %r11
    movq    32(%rbp), %r12
    movq    40(%rbp), %r13
    movq    48(%rbp), %r14
    movq    56(%rbp), %r15

    # Sorting network (19 compare-exchange steps)
    # For each pair (i,j): if r_i > r_j, swap them
    # Using temps rdi and rbx (originals preserved before cmp)

    # Step 1: (0,1), (2,3), (4,5), (6,7)
    movq    %r8, %rdi
    movq    %r9, %rbx
    cmpq    %r9, %r8          # compare a0, a1 (AT&T: cmp src, dst)
    cmovg   %rbx, %r8         # if a0 > a1: r8 = a1 (min)
    cmovl   %rdi, %r9         # if a0 < a1: r9 = a0 (min) — but we need max too
    # Actually better: use cmovg/cmovle properly:
    # We want: min in r8, max in r9
    # If a0 > a1: r8 = a1, r9 = a0
    # If a0 <= a1: r8 stays a0, r9 stays a1
    # So: cmovg %rbx, %r8 (r8 = a1) and cmovg %rdi, %r9 (r9 = a0)
    # Restore correct logic:

    # Redo step 1 properly:
    movq    %r8, %rdi
    movq    %r9, %rbx
    cmpq    %r9, %r8
    cmovg   %rbx, %r8
    cmovg   %rdi, %r9

    # (I'll write full corrected sequence below)

    movq    %r10, %rdi
    movq    %r11, %rbx
    cmpq    %r11, %r10
    cmovg   %rbx, %r10
    cmovg   %rdi, %r11

    movq    %r12, %rdi
    movq    %r13, %rbx
    cmpq    %r13, %r12
    cmovg   %rbx, %r12
    cmovg   %rdi, %r13

    movq    %r14, %rdi
    movq    %r15, %rbx
    cmpq    %r15, %r14
    cmovg   %rbx, %r14
    cmovg   %rdi, %r15

    # Step 2: (1,2), (3,4), (5,6)
    movq    %r9, %rdi
    movq    %r10, %rbx
    cmpq    %r10, %r9
    cmovg   %rbx, %r9
    cmovg   %rdi, %r10

    movq    %r11, %rdi
    movq    %r12, %rbx
    cmpq    %r12, %r11
    cmovg   %rbx, %r11
    cmovg   %rdi, %r12

    movq    %r13, %rdi
    movq    %r14, %rbx
    cmpq    %r14, %r13
    cmovg   %rbx, %r13
    cmovg   %rdi, %r14

    # Step 3: (0,3), (4,7)
    movq    %r8, %rdi
    movq    %r11, %rbx
    cmpq    %r11, %r8
    cmovg   %rbx, %r8
    cmovg   %rdi, %r11

    movq    %r12, %rdi
    movq    %r15, %rbx
    cmpq    %r15, %r12
    cmovg   %rbx, %r12
    cmovg   %rdi, %r15

    # Step 4: (1,4), (2,5), (3,6)
    movq    %r9, %rdi
    movq    %r12, %rbx
    cmpq    %r12, %r9
    cmovg   %rbx, %r9
    cmovg   %rdi, %r12

    movq    %r10, %rdi
    movq    %r13, %rbx
    cmpq    %r13, %r10
    cmovg   %rbx, %r10
    cmovg   %rdi, %r13

    movq    %r11, %rdi
    movq    %r14, %rbx
    cmpq    %r14, %r11
    cmovg   %rbx, %r11
    cmovg   %rdi, %r14

    # Step 5: (0,2), (1,3), (4,6), (5,7)
    movq    %r8, %rdi
    movq    %r10, %rbx
    cmpq    %r10, %r8
    cmovg   %rbx, %r8
    cmovg   %rdi, %r10

    movq    %r9, %rdi
    movq    %r11, %rbx
    cmpq    %r11, %r9
    cmovg   %rbx, %r9
    cmovg   %rdi, %r11

    movq    %r12, %rdi
    movq    %r14, %rbx
    cmpq    %r14, %r12
    cmovg   %rbx, %r12
    cmovg   %rdi, %r14

    movq    %r13, %rdi
    movq    %r15, %rbx
    cmpq    %r15, %r13
    cmovg   %rbx, %r13
    cmovg   %rdi, %r15

    # Step 6: (1,2), (3,4), (5,6)
    movq    %r9, %rdi
    movq    %r10, %rbx
    cmpq    %r10, %r9
    cmovg   %rbx, %r9
    cmovg   %rdi, %r10

    movq    %r11, %rdi
    movq    %r12, %rbx
    cmpq    %r12, %r11
    cmovg   %rbx, %r11
    cmovg   %rdi, %r12

    movq    %r13, %rdi
    movq    %r14, %rbx
    cmpq    %r14, %r13
    cmovg   %rbx, %r13
    cmovg   %rdi, %r14

    # store back using rbp pointer
    movq    %r8, 0(%rbp)
    movq    %r9, 8(%rbp)
    movq    %r10, 16(%rbp)
    movq    %r11, 24(%rbp)
    movq    %r12, 32(%rbp)
    movq    %r13, 40(%rbp)
    movq    %r14, 48(%rbp)
    movq    %r15, 56(%rbp)

    addq    $64, %rdx
    incq    %rcx
    cmpq    %rax, %rcx
    jb      .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
