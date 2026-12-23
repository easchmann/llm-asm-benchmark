    .file   "sort8.S"
    .globl  sort8
    .type   sort8, @function

sort8:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r9
    movq    %rdi, %r15
    shrq    $3, %r15

.Lloop:
    movq    (%r9),     %rax
    movq    8(%r9),    %rcx
    movq    16(%r9),   %rdx
    movq    24(%r9),   %r8
    movq    32(%r9),   %r10
    movq    40(%r9),   %r11
    movq    48(%r9),   %r12
    movq    56(%r9),   %r13

    # --- Sort first 4 ascending (bitonic sort phase 1a) ---
    # (e0,e1)
    movq    %rax, %r14
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %r14, %rcx
    # (e2,e3)
    movq    %rdx, %r14
    cmpq    %r8, %rdx
    cmovg   %r8, %rdx
    cmovg   %r14, %r8
    # (e0,e2)
    movq    %rax, %r14
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax
    cmovg   %r14, %rdx
    # (e1,e3)
    movq    %rcx, %r14
    cmpq    %r8, %rcx
    cmovg   %r8, %rcx
    cmovg   %r14, %r8
    # (e1,e2)
    movq    %rcx, %r14
    cmpq    %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %r14, %rdx

    # --- Sort last 4 descending (bitonic sort phase 1b) ---
    # (e4,e5)
    movq    %r10, %r14
    cmpq    %r11, %r10
    cmovl   %r11, %r10
    cmovl   %r14, %r11
    # (e6,e7)
    movq    %r12, %r14
    cmpq    %r13, %r12
    cmovl   %r13, %r12
    cmovl   %r14, %r13
    # (e4,e6)
    movq    %r10, %r14
    cmpq    %r12, %r10
    cmovl   %r12, %r10
    cmovl   %r14, %r12
    # (e5,e7)
    movq    %r11, %r14
    cmpq    %r13, %r11
    cmovl   %r13, %r11
    cmovl   %r14, %r13
    # (e5,e6)
    movq    %r11, %r14
    cmpq    %r12, %r11
    cmovl   %r12, %r11
    cmovl   %r14, %r12

    # --- Bitonic merge (phase 2) ---
    # Row 1: (e0,e4) (e1,e5) (e2,e6) (e3,e7)
    movq    %rax, %r14
    cmpq    %r10, %rax
    cmovg   %r10, %rax
    cmovg   %r14, %r10
    movq    %rcx, %r14
    cmpq    %r11, %rcx
    cmovg   %r11, %rcx
    cmovg   %r14, %r11
    movq    %rdx, %r14
    cmpq    %r12, %rdx
    cmovg   %r12, %rdx
    cmovg   %r14, %r12
    movq    %r8, %r14
    cmpq    %r13, %r8
    cmovg   %r13, %r8
    cmovg   %r14, %r13

    # Row 2: (e0,e2) (e1,e3) (e4,e6) (e5,e7)
    movq    %rax, %r14
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax
    cmovg   %r14, %rdx
    movq    %rcx, %r14
    cmpq    %r8, %rcx
    cmovg   %r8, %rcx
    cmovg   %r14, %r8
    movq    %r10, %r14
    cmpq    %r12, %r10
    cmovg   %r12, %r10
    cmovg   %r14, %r12
    movq    %r11, %r14
    cmpq    %r13, %r11
    cmovg   %r13, %r11
    cmovg   %r14, %r13

    # Row 3: (e0,e1) (e2,e3) (e4,e5) (e6,e7)
    movq    %rax, %r14
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %r14, %rcx
    movq    %rdx, %r14
    cmpq    %r8, %rdx
    cmovg   %r8, %rdx
    cmovg   %r14, %r8
    movq    %r10, %r14
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %r14, %r11
    movq    %r12, %r14
    cmpq    %r13, %r12
    cmovg   %r13, %r12
    cmovg   %r14, %r13

    # Store sorted group back
    movq    %rax, 0(%r9)
    movq    %rcx, 8(%r9)
    movq    %rdx, 16(%r9)
    movq    %r8, 24(%r9)
    movq    %r10, 32(%r9)
    movq    %r11, 40(%r9)
    movq    %r12, 48(%r9)
    movq    %r13, 56(%r9)

    addq    $64, %r9
    decq    %r15
    jnz     .Lloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size sort8, .-sort8
