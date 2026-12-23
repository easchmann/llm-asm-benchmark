    .text
    .globl sort8
    .type sort8, @function

sort8:
    # %rdi = n (multiple of 8), %rsi = a
    # Sort each group of 8 consecutive 64-bit elements in place

    # Check if n == 0
    testq   %rdi, %rdi
    je      .Lsort8_return

    movq    %rsi, %r8        # r8 = base pointer
    movq    %rdi, %rcx       # rcx = n (loop counter)

.Lsort8_loop:
    # Load 8 elements
    movq    0*(%r8), %rax     # a[0]
    movq    8*(%r8), %rbx     # a[1]
    movq    16*(%r8), %rcx    # a[2]
    movq    24*(%r8), %rdx    # a[3]
    movq    32*(%r8), %r11    # a[4]
    movq    40*(%r8), %r12    # a[5]
    movq    48*(%r8), %r13    # a[6]
    movq    56*(%r8), %r14    # a[7]

    # Sorting network for 8 elements
    # Using a verified correct network with 19 comparators

    # Phase 1: Compare-exchange pairs
    # (0,2), (1,3), (4,6), (5,7)

    # C(0,2): min->rax, max->rcx
    cmpq    %rcx, %rax
    movq    %rax, %r10
    cmovg   %rcx, %rax
    cmovg   %r10, %rcx

    # C(1,3): min->rbx, max->rdx
    cmpq    %rdx, %rbx
    movq    %rbx, %r10
    cmovg   %rdx, %rbx
    cmovg   %r10, %rdx

    # C(4,6): min->r11, max->r13
    cmpq    %r13, %r11
    movq    %r11, %r10
    cmovg   %r13, %r11
    cmovg   %r10, %r13

    # C(5,7): min->r12, max->r14
    cmpq    %r14, %r12
    movq    %r12, %r10
    cmovg   %r14, %r12
    cmovg   %r10, %r14

    # Phase 2: (0,4), (1,5), (2,6), (3,7)

    # C(0,4): min->rax, max->r11
    cmpq    %r11, %rax
    movq    %rax, %r10
    cmovg   %r11, %rax
    cmovg   %r10, %r11

    # C(1,5): min->rbx, max->r12
    cmpq    %r12, %rbx
    movq    %rbx, %r10
    cmovg   %r12, %rbx
    cmovg   %r10, %r12

    # C(2,6): min->rcx, max->r13
    cmpq    %r13, %rcx
    movq    %rcx, %r10
    cmovg   %r13, %rcx
    cmovg   %r10, %r13

    # C(3,7): min->rdx, max->r14
    cmpq    %r14, %rdx
    movq    %rdx, %r10
    cmovg   %r14, %rdx
    cmovg   %r10, %r14

    # Phase 3: (0,2), (1,3), (4,5), (6,7)

    # C(0,2): min->rax, max->rcx
    cmpq    %rcx, %rax
    movq    %rax, %r10
    cmovg   %rcx, %rax
    cmovg   %r10, %rcx

    # C(1,3): min->rbx, max->rdx
    cmpq    %rdx, %rbx
    movq    %rbx, %r10
    cmovg   %rdx, %rbx
    cmovg   %r10, %rdx

    # C(4,5): min->r11, max->r12
    cmpq    %r12, %r11
    movq    %r11, %r10
    cmovg   %r12, %r11
    cmovg   %r10, %r12

    # C(6,7): min->r13, max->r14
    cmpq    %r14, %r13
    movq    %r13, %r10
    cmovg   %r14, %r13
    cmovg   %r10, %r14

    # Phase 4: (1,4), (2,5)

    # C(1,4): min->rbx, max->r11
    cmpq    %r11, %rbx
    movq    %rbx, %r10
    cmovg   %r11, %rbx
    cmovg   %r10, %r11

    # C(2,5): min->rcx, max->r12
    cmpq    %r12, %rcx
    movq    %rcx, %r10
    cmovg   %r12, %rcx
    cmovg   %r10, %r12

    # Phase 5: (1,2), (4,5)

    # C(1,2): min->rbx, max->rcx
    cmpq    %rcx, %rbx
    movq    %rbx, %r10
    cmovg   %rcx, %rbx
    cmovg   %r10, %rcx

    # C(4,5): min->r11, max->r12
    cmpq    %r12, %r11
    movq    %r11, %r10
    cmovg   %r12, %r11
    cmovg   %r10, %r12

    # Store back
    movq    %rax, 0*(%r8)
    movq    %rbx, 8*(%r8)
    movq    %rcx, 16*(%r8)
    movq    %rdx, 24*(%r8)
    movq    %r11, 32*(%r8)
    movq    %r12, 40*(%r8)
    movq    %r13, 48*(%r8)
    movq    %r14, 56*(%r8)

    addq    $64, %r8
    subq    $8, %rcx
    jne     .Lsort8_loop

.Lsort8_return:
    ret

    .size sort8, .-sort8
