    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Convert the element count to a count of eight-element groups.
    shrq $3, %rdi

.Lgroup_loop:
    # Insertion sort: i = 1, ..., 7.
    movl $1, %ecx

.Louter_loop:
    # rax = key = a[i], rdx = j = i - 1.
    movq (%rsi,%rcx,8), %rax
    movq %rcx, %rdx
    decq %rdx

.Linner_loop:
    # Stop when a[j] <= key, using a signed 64-bit comparison.
    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Linsert_key

    # a[j] > key: shift it right and continue while j >= 0.
    movq %r8, 8(%rsi,%rdx,8)
    decq %rdx
    jns .Linner_loop

.Linsert_key:
    # Store key at a[j+1]; j may be -1 here.
    movq %rax, 8(%rsi,%rdx,8)

    incq %rcx
    cmpq $8, %rcx
    jne .Louter_loop

    # Advance to the next group of eight elements.
    addq $64, %rsi
    decq %rdi
    jne .Lgroup_loop

    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
