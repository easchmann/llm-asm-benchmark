    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Convert the element count to a count of eight-element groups.
    shrq $3, %rdi

.Lgroup:
    # Insertion sort: i = 1, ..., 7.
    movq $1, %rcx

.Louter:
    # Keep the element being inserted in rax.
    movq (%rsi,%rcx,8), %rax
    leaq -1(%rcx), %rdx

.Linner:
    # Stop when j < 0, before forming any memory access through j.
    testq %rdx, %rdx
    js .Linsert

    movq (%rsi,%rdx,8), %r8

    # Signed comparison: stop when a[j] <= key.
    cmpq %rax, %r8
    jle .Linsert

    # a[j] > key: shift it one position to the right.
    movq %r8, 8(%rsi,%rdx,8)
    decq %rdx
    jmp .Linner

.Linsert:
    # This also addresses a[0] correctly when j == -1.
    movq %rax, 8(%rsi,%rdx,8)

    incq %rcx
    cmpq $8, %rcx
    jne .Louter

    addq $64, %rsi
    decq %rdi
    jnz .Lgroup

    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
