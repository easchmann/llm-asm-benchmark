# sort8: Sort each consecutive group of 8 elements in place
# Arguments (System V): rdi = n, rsi = a
# n is a positive multiple of 8
# Each element is 64-bit signed (long)

    .section .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n (number of elements), rsi = a (pointer)
    # n is a multiple of 8
    # We'll process n/8 groups of 8 elements each.

    movq    %rsi, %r12      # r12 = a (base pointer)
    movq    %rdi, %r13      # r13 = n
    shrq    $3, %r13        # r13 = n / 8 = number of groups

    # Loop over each group
    # We'll use a simple selection sort for each group of 8
    # For each group, we do 7 passes to place the minimum in position

    xorl    %r14d, %r14d    # r14 = group index (0 to n/8 - 1)

.Lgroup_loop:
    cmpl    %r13, %r14
    jge     .Ldone_groups

    # Start of group r14: elements at r12 + r14*8*8 = r12 + r14*64
    # lea r15, [r12 + r14*64]
    leaq    (%r12, %r14, 8), %r15   # r15 = &a[group * 8]

    # Now sort the 8 elements at r15 using selection sort
    # For i = 0 to 6:
    #   Find the minimum in a[i..7]
    #   Swap a[i] with the minimum

    # i is the outer loop variable for selection sort
    xorl    %r8d, %r8d       # r8 = i (0 to 6)

.Lsel_i:
    cmpl    $6, %r8d
    jge     .Lsel_done

    # Find minimum index from i to 7
    # current min = a[i], min_idx = i
    movq    (%r15, %r8, 8), %rcx     # rcx = current min value
    movl    %r8d, %r9d               # r9 = min_idx = i

    # j goes from i+1 to 7
    movl    %r8d, %r11d
    addl    $1, %r11d                # r11 = j = i + 1

.Lsel_j:
    cmpl    $7, %r11d
    jge     .Lsel_swap

    # Compare a[j] with current min
    movq    (%r15, %r11, 8), %rdx    # rdx = a[j]
    cmpq    %rcx, %rdx
    jge     .Lsel_j_next

    # a[j] < min, update
    movq    %rdx, %rcx
    movl    %r11d, %r9d
    jmp     .Lsel_j_next

.Lsel_j_next:
    addl    $1, %r11d
    jmp     .Lsel_j

.Lsel_swap:
    # Swap a[i] and a[min_idx] if they are different
    cmpl    %r9d, %r8d
    je      .Lsel_next_i

    movq    (%r15, %r8, 8), %rdx     # rdx = a[i]
    movq    (%r15, %r9, 8), %r10     # r10 = a[min_idx]
    movq    %r10, (%r15, %r8, 8)     # a[i] = a[min_idx]
    movq    %rdx, (%r15, %r9, 8)     # a[min_idx] = old a[i]

.Lsel_next_i:
    addl    $1, %r8d
    jmp     .Lsel_i

.Lsel_done:
    # Done with this group
    addl    $1, %r14d
    jmp     .Lgroup_loop

.Ldone_groups:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size sort8, .-sort8
