    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    movq    %rdi, %r12
    sarq    $3, %r12            # r12 = n / 8 = number of groups

.Lloop:
    cmpq    $0, %r12
    je      .Lend

    # rsi points to current group base
    # Load 8 elements into registers:
    #   %rax  = v[0]
    #   %rcx  = v[1]
    #   %rdx  = v[2]
    #   %r8   = v[3]
    #   %r9   = v[4]
    #   %r10  = v[5]
    #   %r11  = v[6]
    #   %r13  = v[7]
    #   temp  = %r14

    movq    0*8(%rsi), %rax
    movq    1*8(%rsi), %rcx
    movq    2*8(%rsi), %rdx
    movq    3*8(%rsi), %r8
    movq    4*8(%rsi), %r9
    movq    5*8(%rsi), %r10
    movq    6*8(%rsi), %r11
    movq    7*8(%rsi), %r13

    # Step 0: (0,1) -> rax, rcx
    movq    %rax, %r14
    cmpq    %rcx, %rax
    cmovgq  %rcx, %rax
    cmovgq  %r14, %rcx

    # Step 1: (2,3) -> rdx, r8
    movq    %rdx, %r14
    cmpq    %r8, %rdx
    cmovgq  %r8, %rdx
    cmovgq  %r14, %r8

    # Step 2: (4,5) -> r9, r10
    movq    %r9, %r14
    cmpq    %r10, %r9
    cmovgq  %r10, %r9
    cmovgq  %r14, %r10

    # Step 3: (6,7) -> r11, r13
    movq    %r11, %r14
    cmpq    %r13, %r11
    cmovgq  %r13, %r11
    cmovgq  %r14, %r13

    # Step 4: (0,2) -> rax, rdx
    movq    %rax, %r14
    cmpq    %rdx, %rax
    cmovgq  %rdx, %rax
    cmovgq  %r14, %rdx

    # Step 5: (1,3) -> rcx, r8
    movq    %rcx, %r14
    cmpq    %r8, %rcx
    cmovgq  %r8, %rcx
    cmovgq  %r14, %r8

    # Step 6: (4,6) -> r9, r11
    movq    %r9, %r14
    cmpq    %r11, %r9
    cmovgq  %r11, %r9
    cmovgq  %r14, %r11

    # Step 7: (5,7) -> r10, r13
    movq    %r10, %r14
    cmpq    %r13, %r10
    cmovgq  %r13, %r10
    cmovgq  %r14, %r13

    # Step 8: (1,2) -> rcx, rdx
    movq    %rcx, %r14
    cmpq    %rdx, %rcx
    cmovgq  %rdx, %rcx
    cmovgq  %r14, %rdx

    # Step 9: (5,6) -> r10, r11
    movq    %r10, %r14
    cmpq    %r11, %r10
    cmovgq  %r11, %r10
    cmovgq  %r14, %r11

    # Step 10: (0,4) -> rax, r9
    movq    %rax, %r14
    cmpq    %r9, %rax
    cmovgq  %r9, %rax
    cmovgq  %r14, %r9

    # Step 11: (3,7) -> r8, r13
    movq    %r8, %r14
    cmpq    %r13, %r8
    cmovgq  %r13, %r8
    cmovgq  %r14, %r13

    # Step 12: (1,5) -> rcx, r10
    movq    %rcx, %r14
    cmpq    %r10, %rcx
    cmovgq  %r10, %rcx
    cmovgq  %r14, %r10

    # Step 13: (2,6) -> rdx, r11
    movq    %rdx, %r14
    cmpq    %r11, %rdx
    cmovgq  %r11, %rdx
    cmovgq  %r14, %r11

    # Step 14: (1,4) -> rcx, r9
    movq    %rcx, %r14
    cmpq    %r9, %rcx
    cmovgq  %r9, %rcx
    cmovgq  %r14, %r9

    # Step 15: (3,6) -> r8, r11
    movq    %r8, %r14
    cmpq    %r11, %r8
    cmovgq  %r11, %r8
    cmovgq  %r14, %r11

    # Step 16: (2,4) -> rdx, r9
    movq    %rdx, %r14
    cmpq    %r9, %rdx
    cmovgq  %r9, %rdx
    cmovgq  %r14, %r9

    # Step 17: (3,5) -> r8, r10
    movq    %r8, %r14
    cmpq    %r10, %r8
    cmovgq  %r10, %r8
    cmovgq  %r14, %r10

    # Step 18: (3,4) -> r8, r9
    movq    %r8, %r14
    cmpq    %r9, %r8
    cmovgq  %r9, %r8
    cmovgq  %r14, %r9

    # Store back
    movq    %rax, 0*8(%rsi)
    movq    %rcx, 1*8(%rsi)
    movq    %rdx, 2*8(%rsi)
    movq    %r8,  3*8(%rsi)
    movq    %r9,  4*8(%rsi)
    movq    %r10, 5*8(%rsi)
    movq    %r11, 6*8(%rsi)
    movq    %r13, 7*8(%rsi)

    # Advance to next group
    addq    $64, %rsi
    decq    %r12
    jmp     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
