    .text
    .globl sort8
    .type sort8, @function
sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r15
    movq    %rdi, %rcx
    shrq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lsort8_done

.Lsort8_loop:
    # Load 8 elements
    movq    0(%rsi),  %rax     # a[0]
    movq    8(%rsi),  %rbx     # a[1]
    movq    16(%rsi), %rdx     # a[2]
    movq    24(%rsi), %r8      # a[3]
    movq    32(%rsi), %r9      # a[4]
    movq    40(%rsi), %r10     # a[5]
    movq    48(%rsi), %r11     # a[6]
    movq    56(%rsi), %r12     # a[7]

    # Stage 1: (0,4) (1,5) (2,6) (3,7)
    cmpq    %r9, %rax
    movq    %rax, %r15
    cmovg   %r9, %rax
    cmovg   %r15, %r9

    cmpq    %r10, %rbx
    movq    %rbx, %r15
    cmovg   %r10, %rbx
    cmovg   %r15, %r10

    cmpq    %r11, %rdx
    movq    %rdx, %r15
    cmovg   %r11, %rdx
    cmovg   %r15, %r11

    cmpq    %r12, %r8
    movq    %r8, %r15
    cmovg   %r12, %r8
    cmovg   %r15, %r12

    # Stage 2: (0,2) (1,3) (4,6) (5,7)
    cmpq    %rdx, %rax
    movq    %rax, %r15
    cmovg   %rdx, %rax
    cmovg   %r15, %rdx

    cmpq    %r8, %rbx
    movq    %rbx, %r15
    cmovg   %r8, %rbx
    cmovg   %r15, %r8

    cmpq    %r11, %r9
    movq    %r9, %r15
    cmovg   %r11, %r9
    cmovg   %r15, %r11

    cmpq    %r12, %r10
    movq    %r10, %r15
    cmovg   %r12, %r10
    cmovg   %r15, %r12

    # Stage 3: (0,1) (2,3) (4,5) (6,7)
    cmpq    %rbx, %rax
    movq    %rax, %r15
    cmovg   %rbx, %rax
    cmovg   %r15, %rbx

    cmpq    %r8, %rdx
    movq    %rdx, %r15
    cmovg   %r8, %rdx
    cmovg   %r15, %r8

    cmpq    %r10, %r9
    movq    %r9, %r15
    cmovg   %r10, %r9
    cmovg   %r15, %r10

    cmpq    %r12, %r11
    movq    %r11, %r15
    cmovg   %r12, %r11
    cmovg   %r15, %r12

    # Stage 4: (2,4) (3,5)
    cmpq    %r9, %rdx
    movq    %rdx, %r15
    cmovg   %r9, %rdx
    cmovg   %r15, %r9

    cmpq    %r10, %r8
    movq    %r8, %r15
    cmovg   %r10, %r8
    cmovg   %r15, %r10

    # Stage 5: (1,4) (3,6)
    cmpq    %r9, %rbx
    movq    %rbx, %r15
    cmovg   %r9, %rbx
    cmovg   %r15, %r9

    cmpq    %r11, %r8
    movq    %r8, %r15
    cmovg   %r11, %r8
    cmovg   %r15, %r11

    # Stage 6: (1,2) (3,4) (5,6)
    cmpq    %rdx, %rbx
    movq    %rbx, %r15
    cmovg   %rdx, %rbx
    cmovg   %r15, %rdx

    cmpq    %r9, %r8
    movq    %r8, %r15
    cmovg   %r9, %r8
    cmovg   %r15, %r9

    cmpq    %r11, %r10
    movq    %r10, %r15
    cmovg   %r11, %r10
    cmovg   %r15, %r11

    # Stage 7: (2,4)
    cmpq    %r9, %rdx
    movq    %rdx, %r15
    cmovg   %r9, %rdx
    cmovg   %r15, %r9

    # Store 8 elements
    movq    %rax,  0(%rsi)
    movq    %rbx,  8(%rsi)
    movq    %rdx,  16(%rsi)
    movq    %r8,   24(%rsi)
    movq    %r9,   32(%rsi)
    movq    %r10,  40(%rsi)
    movq    %r11,  48(%rsi)
    movq    %r12,  56(%rsi)

    addq    $64, %rsi
    decq    %rcx
    jnz     .Lsort8_loop

.Lsort8_done:
    popq    %r15
    popq    %r12
    popq    %rbx
    ret
    .size sort8, .-sort8
