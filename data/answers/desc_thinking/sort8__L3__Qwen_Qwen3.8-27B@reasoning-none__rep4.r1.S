    .text
    .globl sort8

sort8:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %rcx
    pushq   %rdx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # %rdi = n, %rsi = a
    # Number of groups = n / 8
    movq    %rsi, %r8       # r8 = a (pointer)
    movq    %rdi, %rcx
    sarq    $3, %rcx        # rcx = n / 8 (number of groups)

    # If no groups, return
    testq   %rcx, %rcx
    je      .Ldone

.Lgroup_loop:
    # For each group, sort 8 consecutive longs
    # Load all 8 elements
    movq    0(%r8),  %rdx      # e0
    movq    8(%r8),  %r9       # e1
    movq    16(%r8), %r10      # e2
    movq    24(%r8), %r11      # e3
    movq    32(%r8), -8(%rbp)  # e4
    movq    40(%r8), -16(%rbp) # e5
    movq    48(%r8), -24(%rbp) # e6
    movq    56(%r8), -32(%rbp) # e7

    # Compare-swap helper: ensures a <= b
    # We use a macro-like approach with explicit code

    # Round 1: (0,1), (2,3), (4,5), (6,7)
    # (e0, e1) = (%rdx, %r9)
    cmpq    %r9, %rdx
    cmovge  %rdx, %r9
    cmovgl  %r9, %rdx
    # (e2, e3) = (%r10, %r11)
    cmpq    %r11, %r10
    cmovge  %r10, %r11
    cmovgl  %r11, %r10
    # (e4, e5) = (-8(%rbp), -16(%rbp))
    movq    -8(%rbp), %rax
    movq    -16(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -16(%rbp)
    # (e6, e7) = (-24(%rbp), -32(%rbp))
    movq    -24(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -24(%rbp)
    movq    %rcx, -32(%rbp)

    # Round 2: (0,2), (1,3), (4,6), (5,7)
    # (e0, e2) = (%rdx, %r10)
    cmpq    %r10, %rdx
    cmovge  %rdx, %r10
    cmovgl  %r10, %rdx
    # (e1, e3) = (%r9, %r11)
    cmpq    %r11, %r9
    cmovge  %r9, %r11
    cmovgl  %r11, %r9
    # (e4, e6) = (-8(%rbp), -24(%rbp))
    movq    -8(%rbp), %rax
    movq    -24(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -24(%rbp)
    # (e5, e7) = (-16(%rbp), -32(%rbp))
    movq    -16(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -16(%rbp)
    movq    %rcx, -32(%rbp)

    # Round 2 continued: (0,1), (2,3), (4,5), (6,7)
    # (e0, e1) = (%rdx, %r9)
    cmpq    %r9, %rdx
    cmovge  %rdx, %r9
    cmovgl  %r9, %rdx
    # (e2, e3) = (%r10, %r11)
    cmpq    %r11, %r10
    cmovge  %r10, %r11
    cmovgl  %r11, %r10
    # (e4, e5) = (-8(%rbp), -16(%rbp))
    movq    -8(%rbp), %rax
    movq    -16(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -16(%rbp)
    # (e6, e7) = (-24(%rbp), -32(%rbp))
    movq    -24(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -24(%rbp)
    movq    %rcx, -32(%rbp)

    # Round 3: (0,4), (1,5), (2,6), (3,7)
    # (e0, e4) = (%rdx, -8(%rbp))
    movq    -8(%rbp), %rax
    cmpq    %rax, %rdx
    cmovge  %rdx, %rax
    cmovgl  %rax, %rdx
    movq    %rax, -8(%rbp)
    # (e1, e5) = (%r9, -16(%rbp))
    movq    -16(%rbp), %rax
    cmpq    %rax, %r9
    cmovge  %r9, %rax
    cmovgl  %rax, %r9
    movq    %rax, -16(%rbp)
    # (e2, e6) = (%r10, -24(%rbp))
    movq    -24(%rbp), %rax
    cmpq    %rax, %r10
    cmovge  %r10, %rax
    cmovgl  %rax, %r10
    movq    %rax, -24(%rbp)
    # (e3, e7) = (%r11, -32(%rbp))
    movq    -32(%rbp), %rax
    cmpq    %rax, %r11
    cmovge  %r11, %rax
    cmovgl  %rax, %r11
    movq    %rax, -32(%rbp)

    # Round 3 continued: (0,2), (1,3), (4,6), (5,7)
    # (e0, e2) = (%rdx, %r10)
    cmpq    %r10, %rdx
    cmovge  %rdx, %r10
    cmovgl  %r10, %rdx
    # (e1, e3) = (%r9, %r11)
    cmpq    %r11, %r9
    cmovge  %r9, %r11
    cmovgl  %r11, %r9
    # (e4, e6) = (-8(%rbp), -24(%rbp))
    movq    -8(%rbp), %rax
    movq    -24(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -24(%rbp)
    # (e5, e7) = (-16(%rbp), -32(%rbp))
    movq    -16(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -16(%rbp)
    movq    %rcx, -32(%rbp)

    # Round 3 continued: (0,1), (2,3), (4,5), (6,7)
    # (e0, e1) = (%rdx, %r9)
    cmpq    %r9, %rdx
    cmovge  %rdx, %r9
    cmovgl  %r9, %rdx
    # (e2, e3) = (%r10, %r11)
    cmpq    %r11, %r10
    cmovge  %r10, %r11
    cmovgl  %r11, %r10
    # (e4, e5) = (-8(%rbp), -16(%rbp))
    movq    -8(%rbp), %rax
    movq    -16(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -16(%rbp)
    # (e6, e7) = (-24(%rbp), -32(%rbp))
    movq    -24(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -24(%rbp)
    movq    %rcx, -32(%rbp)

    # Store back
    movq    %rdx,    0(%r8)
    movq    %r9,     8(%r8)
    movq    %r10,   16(%r8)
    movq    %r11,   24(%r8)
    movq    -8(%rbp),  32(%r8)
    movq    -16(%rbp), 40(%r8)
    movq    -24(%rbp), 48(%r8)
    movq    -32(%rbp), 56(%r8)

    # Advance to next group
    addq    $64, %r8          # 8 * 8 bytes
    decq    %rcx
    jnz     .Lgroup_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rdx
    popq    %rcx
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",%progbits
