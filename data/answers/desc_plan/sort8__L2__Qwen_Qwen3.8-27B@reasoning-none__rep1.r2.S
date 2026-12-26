    .globl sort8
    .text

sort8:
    # Arguments: edi = n, rsi = a
    # Save callee-saved registers we will use
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rsi, %rbx       # rbx = base pointer a
    mov    %rdi, %rdx       # rdx = n
    xor    %eax, %eax       # rax = 0 (element index)

.Lloop:
    cmp    %rdx, %rax
    jge    .Lend

    # Load 8 longs into registers
    # r10 = a[0], r11 = a[1], r12 = a[2], r13 = a[3]
    # r14 = a[4], r15 = a[5], r8  = a[6], r9  = a[7]
    mov    (%rbx,%rax,8),        %r10
    mov    8(%rbx,%rax,8),       %r11
    mov    16(%rbx,%rax,8),      %r12
    mov    24(%rbx,%rax,8),      %r13
    mov    32(%rbx,%rax,8),      %r14
    mov    40(%rbx,%rax,8),      %r15
    mov    48(%rbx,%rax,8),      %r8
    mov    56(%rbx,%rax,8),      %r9

    # Sorting network for 8 elements (19 comparators)
    # Each compare-exchange: if a > b, swap a and b
    # Using cmovg (signed greater) to handle equality correctly:
    #   cmp a, b
    #   mov a, rcx
    #   cmovg a, b    ; if a > b, a = b
    #   cmovg b, rcx  ; if a > b, b = a_old

    # Stage 1
    # (0,1)
    cmp    %r11, %r10
    mov    %r10, %rcx
    cmovg  %r11, %r10
    cmovg  %rcx, %r11

    # (2,3)
    cmp    %r13, %r12
    mov    %r12, %rcx
    cmovg  %r13, %r12
    cmovg  %rcx, %r13

    # (4,5)
    cmp    %r15, %r14
    mov    %r14, %rcx
    cmovg  %r15, %r14
    cmovg  %rcx, %r15

    # (6,7)
    cmp    %r9, %r8
    mov    %r8, %rcx
    cmovg  %r9, %r8
    cmovg  %rcx, %r9

    # Stage 2
    # (0,2)
    cmp    %r12, %r10
    mov    %r10, %rcx
    cmovg  %r12, %r10
    cmovg  %rcx, %r12

    # (1,3)
    cmp    %r13, %r11
    mov    %r11, %rcx
    cmovg  %r13, %r11
    cmovg  %rcx, %r13

    # (4,6)
    cmp    %r8, %r14
    mov    %r14, %rcx
    cmovg  %r8, %r14
    cmovg  %rcx, %r8

    # (5,7)
    cmp    %r9, %r15
    mov    %r15, %rcx
    cmovg  %r9, %r15
    cmovg  %rcx, %r9

    # Stage 3
    # (0,1)
    cmp    %r11, %r10
    mov    %r10, %rcx
    cmovg  %r11, %r10
    cmovg  %rcx, %r11

    # (2,3)
    cmp    %r13, %r12
    mov    %r12, %rcx
    cmovg  %r13, %r12
    cmovg  %rcx, %r13

    # (4,5)
    cmp    %r15, %r14
    mov    %r14, %rcx
    cmovg  %r15, %r14
    cmovg  %rcx, %r15

    # (6,7)
    cmp    %r9, %r8
    mov    %r8, %rcx
    cmovg  %r9, %r8
    cmovg  %rcx, %r9

    # Stage 4
    # (1,4)
    cmp    %r14, %r11
    mov    %r11, %rcx
    cmovg  %r14, %r11
    cmovg  %rcx, %r14

    # (2,5)
    cmp    %r15, %r12
    mov    %r12, %rcx
    cmovg  %r15, %r12
    cmovg  %rcx, %r15

    # Stage 5
    # (1,2)
    cmp    %r12, %r11
    mov    %r11, %rcx
    cmovg  %r12, %r11
    cmovg  %rcx, %r12

    # (4,5)
    cmp    %r15, %r14
    mov    %r14, %rcx
    cmovg  %r15, %r14
    cmovg  %rcx, %r15

    # Stage 6
    # (1,3)
    cmp    %r13, %r11
    mov    %r11, %rcx
    cmovg  %r13, %r11
    cmovg  %rcx, %r13

    # (2,4)
    cmp    %r14, %r12
    mov    %r12, %rcx
    cmovg  %r14, %r12
    cmovg  %rcx, %r14

    # (5,7)
    cmp    %r9, %r15
    mov    %r15, %rcx
    cmovg  %r9, %r15
    cmovg  %rcx, %r9

    # Stage 7
    # (2,5)
    cmp    %r15, %r12
    mov    %r12, %rcx
    cmovg  %r15, %r12
    cmovg  %rcx, %r15

    # (3,6)
    cmp    %r8, %r13
    mov    %r13, %rcx
    cmovg  %r8, %r13
    cmovg  %rcx, %r8

    # Store back
    mov    %r10, (%rbx,%rax,8)
    mov    %r11, 8(%rbx,%rax,8)
    mov    %r12, 16(%rbx,%rax,8)
    mov    %r13, 24(%rbx,%rax,8)
    mov    %r14, 32(%rbx,%rax,8)
    mov    %r15, 40(%rbx,%rax,8)
    mov    %r8,  48(%rbx,%rax,8)
    mov    %r9,  56(%rbx,%rax,8)

    # Next block
    add    $8, %rax
    jmp    .Lloop

.Lend:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
