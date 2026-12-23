    .file   "sort8.S"
    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    # void sort8(long n, long *a)
    # System V ABI: %rdi = n, %rsi = a
    #
    # Sort each group of 8 consecutive 64-bit integers in ascending order.
    # Using an 8-element sorting network with 19 compare-exchange operations.

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx      # rbx = pointer a
    movq    %rdi, %r12      # r12 = n
    shrq    $3, %r12        # r12 = n/8 = number of groups

    xorl    %r13d, %r13d    # r13 = group index = 0

.Lsort8_loop:
    cmpq    %r13, %r12
    jge     .Lsort8_done

    # Compute base address: a + r13*8
    leaq    0(%rbx,%r13,8), %r14

    # Load 8 elements
    movq    (%r14), %rax            # a[0]
    movq    8(%r14), %rcx           # a[1]
    movq    16(%r14), %rdx          # a[2]
    movq    24(%r14), %r8           # a[3]
    movq    32(%r14), %r9           # a[4]
    movq    40(%r14), %r10          # a[5]
    movq    48(%r14), %r11          # a[6]
    movq    56(%r14), %r15          # a[7]

    # Sorting network (19 compare-exchanges):
    # Round 1: (0,1), (2,3), (4,5), (6,7)
    # CE(0,1): rax, rcx
    cmpq    %rcx, %rax
    jle     .Lce_01_done
    movq    %rax, %r11
    movq    %rcx, %rax
    movq    %r11, %rcx
    .Lce_01_done:

    # CE(2,3): rdx, r8
    cmpq    %r8, %rdx
    jle     .Lce_23_done
    movq    %rdx, %r11
    movq    %r8, %rdx
    movq    %r11, %r8
    .Lce_23_done:

    # CE(4,5): r9, r10
    cmpq    %r10, %r9
    jle     .Lce_45_done
    movq    %r9, %r11
    movq    %r10, %r9
    movq    %r11, %r10
    .Lce_45_done:

    # CE(6,7): r11, r15
    cmpq    %r15, %r11
    jle     .Lce_67_done
    movq    %r11, %r12
    movq    %r15, %r11
    movq    %r12, %r15
    .Lce_67_done:

    # Round 2: (0,2), (1,3), (4,6), (5,7)
    # CE(0,2): rax, rdx
    cmpq    %rdx, %rax
    jle     .Lce_02_done
    movq    %rax, %r11
    movq    %rdx, %rax
    movq    %r11, %rdx
    .Lce_02_done:

    # CE(1,3): rcx, r8
    cmpq    %r8, %rcx
    jle     .Lce_13_done
    movq    %rcx, %r11
    movq    %r8, %rcx
    movq    %r11, %r8
    .Lce_13_done:

    # CE(4,6): r9, r11
    cmpq    %r11, %r9
    jle     .Lce_46_done
    movq    %r9, %r12
    movq    %r11, %r9
    movq    %r12, %r11
    .Lce_46_done:

    # CE(5,7): r10, r15
    cmpq    %r15, %r10
    jle     .Lce_57_done
    movq    %r10, %r12
    movq    %r15, %r10
    movq    %r12, %r15
    .Lce_57_done:

    # Round 3: (0,4), (1,5), (2,6), (3,7)
    # CE(0,4): rax, r9
    cmpq    %r9, %rax
    jle     .Lce_04_done
    movq    %rax, %r11
    movq    %r9, %rax
    movq    %r11, %r9
    .Lce_04_done:

    # CE(1,5): rcx, r10
    cmpq    %r10, %rcx
    jle     .Lce_15_done
    movq    %rcx, %r11
    movq    %r10, %rcx
    movq    %r11, %r10
    .Lce_15_done:

    # CE(2,6): rdx, r11
    cmpq    %r11, %rdx
    jle     .Lce_26_done
    movq    %rdx, %r12
    movq    %r11, %rdx
    movq    %r12, %r11
    .Lce_26_done:

    # CE(3,7): r8, r15
    cmpq    %r15, %r8
    jle     .Lce_37_done
    movq    %r8, %r12
    movq    %r15, %r8
    movq    %r12, %r15
    .Lce_37_done:

    # Round 4: (1,2), (3,4), (5,6)
    # CE(1,2): rcx, rdx
    cmpq    %rdx, %rcx
    jle     .Lce_12_done
    movq    %rcx, %r11
    movq    %rdx, %rcx
    movq    %r11, %rdx
    .Lce_12_done:

    # CE(3,4): r8, r9
    cmpq    %r9, %r8
    jle     .Lce_34_done
    movq    %r8, %r11
    movq    %r9, %r8
    movq    %r11, %r9
    .Lce_34_done:

    # CE(5,6): r10, r11
    cmpq    %r11, %r10
    jle     .Lce_56_done
    movq    %r10, %r12
    movq    %r11, %r10
    movq    %r12, %r11
    .Lce_56_done:

    # Round 5: (1,3), (2,4), (3,5)
    # CE(1,3): rcx, r8
    cmpq    %r8, %rcx
    jle     .Lce_13b_done
    movq    %rcx, %r11
    movq    %r8, %rcx
    movq    %r11, %r8
    .Lce_13b_done:

    # CE(2,4): rdx, r9
    cmpq    %r9, %rdx
    jle     .Lce_24_done
    movq    %rdx, %r11
    movq    %r9, %rdx
    movq    %r11, %r9
    .Lce_24_done:

    # CE(3,5): r8, r10
    cmpq    %r10, %r8
    jle     .Lce_35_done
    movq    %r8, %r11
    movq    %r10, %r8
    movq    %r11, %r10
    .Lce_35_done:

    # Round 6: (2,3)
    # CE(2,3): rdx, r8
    cmpq    %r8, %rdx
    jle     .Lce_23b_done
    movq    %rdx, %r11
    movq    %r8, %rdx
    movq    %r11, %r8
    .Lce_23b_done:

    # Store back
    movq    %rax, 0(%r14)
    movq    %rcx, 8(%r14)
    movq    %rdx, 16(%r14)
    movq    %r8, 24(%r14)
    movq    %r9, 32(%r14)
    movq    %r10, 40(%r14)
    movq    %r11, 48(%r14)
    movq    %r15, 56(%r14)

    incq    %r13
    jmp     .Lsort8_loop

.Lsort8_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size sort8, .-sort8
