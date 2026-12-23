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

    movq    %rsi, %r12      # r12 = a (base pointer) - saved
    movq    %rdi, %r13      # r13 = n
    shrq    $3, %r13        # r13 = n / 8 = number of groups

    # r14 = group index
    xorl    %r14d, %r14d

.Lgroup_loop:
    cmpq    %r13, %r14
    jge     .Ldone_groups

    # r15 = &a[group * 8]
    leaq    (%r12, %r14, 8), %r15

    # Selection sort on 8 elements at r15
    # Use r8, r9, r10, r11 as temporaries
    # r10 = i, r11 = min_val, r9 = min_idx, r8 = j, rbx = temp for a[j]

    xorl    %r10d, %r10d   # r10 = i

.Lsel_i:
    cmpl    $6, %r10d
    jge     .Lsel_done

    # Find min index from i to 7
    movq    (%r15, %r10, 8), %r11   # r11 = min_val = a[i]
    movl    %r10d, %r9d            # r9 = min_idx = i

    # j from i+1 to 7
    movl    %r10d, %r8d
    addl    $1, %r8d              # r8 = j

.Lsel_j:
    cmpl    $7, %r8d
    jge     .Lsel_swap

    movq    (%r15, %r8, 8), %rbx   # rbx = a[j]
    cmpq    %r11, %rbx             # compare a[j] with min_val
    jge     .Lsel_j_next

    # a[j] < min_val
    movq    %rbx, %r11
    movl    %r8d, %r9d
    jmp     .Lsel_j_next

.Lsel_j_next:
    addl    $1, %r8d
    jmp     .Lsel_j

.Lsel_swap:
    cmpl    %r9d, %r10d
    je      .Lsel_next_i

    movq    (%r15, %r10, 8), %rbx   # rbx = a[i]
    movq    %r11, (%r15, %r10, 8)  # a[i] = min_val
    movq    %rbx, (%r15, %r9, 8)    # a[min_idx] = old a[i]

.Lsel_next_i:
    addl    $1, %r10d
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
