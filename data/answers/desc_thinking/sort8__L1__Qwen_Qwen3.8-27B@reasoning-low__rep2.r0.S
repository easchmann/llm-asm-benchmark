    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r12          # r12 = pointer to current group
    movq    %rdi, %rcx          # rcx = n
    shrq    $3, %rcx            # rcx = n/8 groups

.Lloop:
    # Load 8 elements
    movq    (%r12),       %r8       # e0
    movq    8(%r12),      %r9       # e1
    movq    16(%r12),     %r10      # e2
    movq    24(%r12),     %r11      # e3
    movq    32(%r12),     %r13      # e4
    movq    40(%r12),     %r14      # e5
    movq    48(%r12),     %r15      # e6
    movq    56(%r12),     %rbx      # e7

    # === Phase 1a: sort pairs (0,1)↑ (2,3)↑ (4,5)↓ (6,7)↓ ===

    # MINMAX(r8, r9):  e0 <= e1
    movq    %r8, %rax
    cmpq    %r9, %r8
    cmovgq  %r9, %r8
    cmovlq  %rax, %r9

    # MINMAX(r10, r11):  e2 <= e3
    movq    %r10, %rax
    cmpq    %r11, %r10
    cmovgq  %r11, %r10
    cmovlq  %rax, %r11

    # MAXMIN(r13, r14):  e4 >= e5
    movq    %r13, %rax
    cmpq    %r14, %r13
    cmovlq  %r14, %r13
    cmovlq  %rax, %r14

    # MAXMIN(r15, rbx):  e6 >= e7
    movq    %r15, %rax
    cmpq    %rbx, %r15
    cmovlq  %rbx, %r15
    cmovlq  %rax, %rbx

    # === Phase 1b: merge into bitonic 4-groups: (0,2)↑ (1,3)↑ (4,6)↓ (5,7)↓ ===

    # MINMAX(r8, r10):  e0 <= e2
    movq    %r8, %rax
    cmpq    %r10, %r8
    cmovgq  %r10, %r8
    cmovlq  %rax, %r10

    # MINMAX(r9, r11):  e1 <= e3
    movq    %r9, %rax
    cmpq    %r11, %r9
    cmovgq  %r11, %r9
    cmovlq  %rax, %r11

    # MAXMIN(r13, r15):  e4 >= e6
    movq    %r13, %rax
    cmpq    %r15, %r13
    cmovlq  %r15, %r13
    cmovlq  %rax, %r15

    # MAXMIN(r14, rbx):  e5 >= e7
    movq    %r14, %rax
    cmpq    %rbx, %r14
    cmovlq  %rbx, %r14
    cmovlq  %rax, %rbx

    # === Phase 2a: merge halves: (0,4)↑ (1,5)↑ (2,6)↑ (3,7)↑ ===

    # MINMAX(r8, r13):  e0 <= e4
    movq    %r8, %rax
    cmpq    %r13, %r8
    cmovgq  %r13, %r8
    cmovlq  %rax, %r13

    # MINMAX(r9, r14):  e1 <= e5
    movq    %r9, %rax
    cmpq    %r14, %r9
    cmovgq  %r14, %r9
    cmovlq  %rax, %r14

    # MINMAX(r10, r15):  e2 <= e6
    movq    %r10, %rax
    cmpq    %r15, %r10
    cmovgq  %r15, %r10
    cmovlq  %rax, %r15

    # MINMAX(r11, rbx):  e3 <= e7
    movq    %r11, %rax
    cmpq    %rbx, %r11
    cmovgq  %rbx, %r11
    cmovlq  %rax, %rbx

    # === Phase 2b: (0,2)↑ (1,3)↑ (4,6)↑ (5,7)↑ ===

    # MINMAX(r8, r10)
    movq    %r8, %rax
    cmpq    %r10, %r8
    cmovgq  %r10, %r8
    cmovlq  %rax, %r10

    # MINMAX(r9, r11)
    movq    %r9, %rax
    cmpq    %r11, %r9
    cmovgq  %r11, %r9
    cmovlq  %rax, %r11

    # MINMAX(r13, r15)
    movq    %r13, %rax
    cmpq    %r15, %r13
    cmovgq  %r15, %r13
    cmovlq  %rax, %r15

    # MINMAX(r14, rbx)
    movq    %r14, %rax
    cmpq    %rbx, %r14
    cmovgq  %rbx, %r14
    cmovlq  %rax, %rbx

    # === Phase 2c: (0,1)↑ (2,3)↑ (4,5)↑ (6,7)↑ ===

    # MINMAX(r8, r9)
    movq    %r8, %rax
    cmpq    %r9, %r8
    cmovgq  %r9, %r8
    cmovlq  %rax, %r9

    # MINMAX(r10, r11)
    movq    %r10, %rax
    cmpq    %r11, %r10
    cmovgq  %r11, %r10
    cmovlq  %rax, %r11

    # MINMAX(r13, r14)
    movq    %r13, %rax
    cmpq    %r14, %r13
    cmovgq  %r14, %r13
    cmovlq  %rax, %r14

    # MINMAX(r15, rbx)
    movq    %r15, %rax
    cmpq    %rbx, %r15
    cmovgq  %rbx, %r15
    cmovlq  %rax, %rbx

    # Store back
    movq    %r8,   (%r12)
    movq    %r9,   8(%r12)
    movq    %r10,  16(%r12)
    movq    %r11,  24(%r12)
    movq    %r13,  32(%r12)
    movq    %r14,  40(%r12)
    movq    %r15,  48(%r12)
    movq    %rbx,  56(%r12)

    addq    $64, %r12
    decq    %rcx
    jnz     .Lloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
