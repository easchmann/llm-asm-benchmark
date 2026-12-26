.text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n, rsi = a
    # Convert n to number of groups (n >> 3)
    movq    %rsi, %r8
    shrq    $3, %rdi
    testq   %rdi, %rdi
    jz      .Lsort8_done

.Lsort8_group_loop:
    # Process one group of 8 elements at r8
    # Load all 8 elements into registers
    movq    (%r8), %rax        # e0
    movq    8(%r8), %rcx       # e1
    movq    16(%r8), %rdx      # e2
    movq    24(%r8), %r10      # e3
    movq    32(%r8), %r11      # e4
    movq    40(%r8), %r12      # e5
    movq    48(%r8), %r13      # e6
    movq    56(%r8), %r14      # e7

    # Insertion sort
    # i = 1: sort e0, e1
    cmpq    %rax, %rcx
    jle     .Lsort8_i1_end
    movq    %rcx, %rax
    .Lsort8_i1_end:

    # i = 2: insert e2 into sorted [e0, e1]
    cmpq    %rax, %rdx
    jle     .Lsort8_i2_j1
    movq    %rax, %rcx
    cmpq    %rcx, %rdx
    jle     .Lsort8_i2_j1
    movq    %rcx, %rax
    .Lsort8_i2_j1:

    # i = 3: insert e3 into sorted [e0, e1, e2]
    cmpq    %rax, %r10
    jle     .Lsort8_i3_j2
    movq    %rax, %rcx
    cmpq    %rcx, %rdx
    jle     .Lsort8_i3_j2
    movq    %rdx, %rax
    cmpq    %rax, %r10
    jle     .Lsort8_i3_j2
    movq    %rax, %rcx
    .Lsort8_i3_j2:

    # i = 4: insert e4 into sorted [e0, e1, e2, e3]
    cmpq    %rax, %r11
    jle     .Lsort8_i4_j3
    movq    %rax, %rcx
    cmpq    %rcx, %r10
    jle     .Lsort8_i4_j3
    movq    %r10, %rax
    cmpq    %rax, %r11
    jle     .Lsort8_i4_j3
    movq    %rax, %rcx
    cmpq    %rcx, %rdx
    jle     .Lsort8_i4_j3
    movq    %rdx, %rax
    cmpq    %rax, %r11
    jle     .Lsort8_i4_j3
    movq    %rax, %rcx
    .Lsort8_i4_j3:

    # i = 5: insert e5 into sorted [e0..e4]
    cmpq    %rax, %r12
    jle     .Lsort8_i5_j4
    movq    %rax, %rcx
    cmpq    %rcx, %r11
    jle     .Lsort8_i5_j4
    movq    %r11, %rax
    cmpq    %rax, %r12
    jle     .Lsort8_i5_j4
    movq    %rax, %rcx
    cmpq    %rcx, %r10
    jle     .Lsort8_i5_j4
    movq    %r10, %rax
    cmpq    %rax, %r12
    jle     .Lsort8_i5_j4
    movq    %rax, %rcx
    cmpq    %rcx, %rdx
    jle     .Lsort8_i5_j4
    movq    %rdx, %rax
    cmpq    %rax, %r12
    jle     .Lsort8_i5_j4
    movq    %rax, %rcx
    .Lsort8_i5_j4:

    # i = 6: insert e6 into sorted [e0..e5]
    cmpq    %rax, %r13
    jle     .Lsort8_i6_j5
    movq    %rax, %rcx
    cmpq    %rcx, %r12
    jle     .Lsort8_i6_j5
    movq    %r12, %rax
    cmpq    %rax, %r13
    jle     .Lsort8_i6_j5
    movq    %rax, %rcx
    cmpq    %rcx, %r11
    jle     .Lsort8_i6_j5
    movq    %r11, %rax
    cmpq    %rax, %r13
    jle     .Lsort8_i6_j5
    movq    %rax, %rcx
    cmpq    %rcx, %r10
    jle     .Lsort8_i6_j5
    movq    %r10, %rax
    cmpq    %rax, %r13
    jle     .Lsort8_i6_j5
    movq    %rax, %rcx
    cmpq    %rcx, %rdx
    jle     .Lsort8_i6_j5
    movq    %rdx, %rax
    cmpq    %rax, %r13
    jle     .Lsort8_i6_j5
    movq    %rax, %rcx
    .Lsort8_i6_j5:

    # i = 7: insert e7 into sorted [e0..e6]
    cmpq    %rax, %r14
    jle     .Lsort8_i7_j6
    movq    %rax, %rcx
    cmpq    %rcx, %r13
    jle     .Lsort8_i7_j6
    movq    %r13, %rax
    cmpq    %rax, %r14
    jle     .Lsort8_i7_j6
    movq    %rax, %rcx
    cmpq    %rcx, %r12
    jle     .Lsort8_i7_j6
    movq    %r12, %rax
    cmpq    %rax, %r14
    jle     .Lsort8_i7_j6
    movq    %rax, %rcx
    cmpq    %rcx, %r11
    jle     .Lsort8_i7_j6
    movq    %r11, %rax
    cmpq    %rax, %r14
    jle     .Lsort8_i7_j6
    movq    %rax, %rcx
    cmpq    %rcx, %r10
    jle     .Lsort8_i7_j6
    movq    %r10, %rax
    cmpq    %rax, %r14
    jle     .Lsort8_i7_j6
    movq    %rax, %rcx
    cmpq    %rcx, %rdx
    jle     .Lsort8_i7_j6
    movq    %rdx, %rax
    cmpq    %rax, %r14
    jle     .Lsort8_i7_j6
    movq    %rax, %rcx
    .Lsort8_i7_j6:

    # Store back
    movq    %rax, (%r8)
    movq    %rcx, 8(%r8)
    movq    %rdx, 16(%r8)
    movq    %r10, 24(%r8)
    movq    %r11, 32(%r8)
    movq    %r12, 40(%r8)
    movq    %r13, 48(%r8)
    movq    %r14, 56(%r8)

    # Advance
    addq    $64, %r8
    decq    %rdi
    jnz     .Lsort8_group_loop

.Lsort8_done:
    ret

.size sort8, .-sort8
