    .text
    .globl sort8
    .type  sort8, @function
sort8:
    # n -> %rdi, a -> %rsi
    # Save callee-saved registers (RBX is used).
    pushq   %rbx

    # %rax = g = n (index counter, decrements by 8; loop while g != 0)
    movq    %rdi, %rax
    # Early exit if n <= 0
    testq   %rax, %rax
    jle     .Ldone

.Lloop:
    # Load v[0..7] into registers
    movq    0(%rsi),  %r8    # v[0]
    movq    8(%rsi),  %r9    # v[1]
    movq   16(%rsi),  %r10   # v[2]
    movq   24(%rsi),  %r11   # v[3]
    movq   32(%rsi),  %r12   # v[4]
    movq   40(%rsi),  %r13   # v[5]
    movq   48(%rsi),  %r14   # v[6]
    movq   56(%rsi),  %r15   # v[7]

    # {0,1}  min -> r8 (v0), max -> r9 (v1)
    movq    %r8, %rbx
    cmpq    %r9, %r8
    cmovgq  %r9, %rbx
    cmovgq  %r8, %r9
    movq    %rbx, %r8

    # {2,3}  min -> r10 (v2), max -> r11 (v3)
    movq    %r10, %rbx
    cmpq    %r11, %r10
    cmovgq  %r11, %rbx
    cmovgq  %r10, %r11
    movq    %rbx, %r10

    # {4,5}  min -> r12 (v4), max -> r13 (v5)
    movq    %r12, %rbx
    cmpq    %r13, %r12
    cmovgq  %r13, %rbx
    cmovgq  %r12, %r13
    movq    %rbx, %r12

    # {6,7}  min -> r14 (v6), max -> r15 (v7)
    movq    %r14, %rbx
    cmpq    %r15, %r14
    cmovgq  %r15, %rbx
    cmovgq  %r14, %r15
    movq    %rbx, %r14

    # {0,2}  min -> r8 (v0), max -> r10 (v2)
    movq    %r8, %rbx
    cmpq    %r10, %r8
    cmovgq  %r10, %rbx
    cmovgq  %r8, %r10
    movq    %rbx, %r8

    # {1,3}  min -> r9 (v1), max -> r11 (v3)
    movq    %r9, %rbx
    cmpq    %r11, %r9
    cmovgq  %r11, %rbx
    cmovgq  %r9, %r11
    movq    %rbx, %r9

    # {4,6}  min -> r12 (v4), max -> r14 (v6)
    movq    %r12, %rbx
    cmpq    %r14, %r12
    cmovgq  %r14, %rbx
    cmovgq  %r12, %r14
    movq    %rbx, %r12

    # {5,7}  min -> r13 (v5), max -> r15 (v7)
    movq    %r13, %rbx
    cmpq    %r15, %r13
    cmovgq  %r15, %rbx
    cmovgq  %r13, %r15
    movq    %rbx, %r13

    # {1,2}  min -> r9 (v1), max -> r10 (v2)
    movq    %r9, %rbx
    cmpq    %r10, %r9
    cmovgq  %r10, %rbx
    cmovgq  %r9, %r10
    movq    %rbx, %r9

    # {5,6}  min -> r13 (v5), max -> r14 (v6)
    movq    %r13, %rbx
    cmpq    %r14, %r13
    cmovgq  %r14, %rbx
    cmovgq  %r13, %r14
    movq    %rbx, %r13

    # {0,4}  min -> r8 (v0), max -> r12 (v4)
    movq    %r8, %rbx
    cmpq    %r12, %r8
    cmovgq  %r12, %rbx
    cmovgq  %r8, %r12
    movq    %rbx, %r8

    # {3,7}  min -> r11 (v3), max -> r15 (v7)
    movq    %r11, %rbx
    cmpq    %r15, %r11
    cmovgq  %r15, %rbx
    cmovgq  %r11, %r15
    movq    %rbx, %r11

    # {1,5}  min -> r9 (v1), max -> r13 (v5)
    movq    %r9, %rbx
    cmpq    %r13, %r9
    cmovgq  %r13, %rbx
    cmovgq  %r9, %r13
    movq    %rbx, %r9

    # {2,6}  min -> r10 (v2), max -> r14 (v6)
    movq    %r10, %rbx
    cmpq    %r14, %r10
    cmovgq  %r14, %rbx
    cmovgq  %r10, %r14
    movq    %rbx, %r10

    # {1,4}  min -> r9 (v1), max -> r12 (v4)
    movq    %r9, %rbx
    cmpq    %r12, %r9
    cmovgq  %r12, %rbx
    cmovgq  %r9, %r12
    movq    %rbx, %r9

    # {3,6}  min -> r11 (v3), max -> r14 (v6)
    movq    %r11, %rbx
    cmpq    %r14, %r11
    cmovgq  %r14, %rbx
    cmovgq  %r11, %r14
    movq    %rbx, %r11

    # {2,4}  min -> r10 (v2), max -> r12 (v4)
    movq    %r10, %rbx
    cmpq    %r12, %r10
    cmovgq  %r12, %rbx
    cmovgq  %r10, %r12
    movq    %rbx, %r10

    # {3,5}  min -> r11 (v3), max -> r13 (v5)
    movq    %r11, %rbx
    cmpq    %r13, %r11
    cmovgq  %r13, %rbx
    cmovgq  %r11, %r13
    movq    %rbx, %r11

    # {3,4}  min -> r11 (v3), max -> r12 (v4)
    movq    %r11, %rbx
    cmpq    %r12, %r11
    cmovgq  %r12, %rbx
    cmovgq  %r11, %r12
    movq    %rbx, %r11

    # Store back
    movq   %r8,   0(%rsi)
    movq   %r9,   8(%rsi)
    movq   %r10, 16(%rsi)
    movq   %r11, 24(%rsi)
    movq   %r12, 32(%rsi)
    movq   %r13, 40(%rsi)
    movq   %r14, 48(%rsi)
    movq   %r15, 56(%rsi)

    # advance
    addq    $64, %rsi
    subq    $8,  %rax
    jne     .Lloop

.Ldone:
    popq    %rbx
    ret
