        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        # Convert the element count to a group count.
        shrq    $3, %rdi

.Lgroup_loop:
        # Insertion sort of the current group of eight elements.
        movq    $1, %rcx                # i = 1

.Louter_loop:
        movq    (%rsi,%rcx,8), %rax     # key = a[i]
        leaq    -1(%rcx), %rdx          # j = i - 1

.Linner_loop:
        testq   %rdx, %rdx
        js      .Linsert_key            # Stop if j < 0.

        movq    (%rsi,%rdx,8), %r8      # r8 = a[j]
        cmpq    %rax, %r8
        jle     .Linsert_key            # Stop if a[j] <= key (signed).

        movq    %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
        decq    %rdx
        jmp     .Linner_loop

.Linsert_key:
        movq    %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
        incq    %rcx
        cmpq    $8, %rcx
        jne     .Louter_loop

        addq    $64, %rsi               # Advance to the next group.
        decq    %rdi
        jne     .Lgroup_loop

        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
