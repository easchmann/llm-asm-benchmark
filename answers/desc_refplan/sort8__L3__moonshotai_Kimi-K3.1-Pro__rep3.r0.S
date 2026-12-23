    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Convert the element count to a count of eight-element groups.
    shrq $3, %rdi

.Lgroup:
    # Insertion sort: for i = 1, ..., 7.
    movq $1, %rcx

.Louter:
    # rax = key = a[i]
    movq (%rsi,%rcx,8), %rax

    # rdx = j = i - 1
    leaq -1(%rcx), %rdx

.Linner:
    # Stop when j < 0, before forming any out-of-bounds access.
    testq %rdx, %rdx
    js .Linsert

    # Shift a[j] right only when a[j] > key (signed comparison).
    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Linsert

    movq %r8, 8(%rsi,%rdx,8)
    decq %rdx
    jmp .Linner

.Linsert:
    # a[j + 1] = key; j == -1 correctly addresses a[0].
    movq %rax, 8(%rsi,%rdx,8)

    incq %rcx
    cmpq $8, %rcx
    jl .Louter

    # Advance to the next group of eight longs.
    addq $64, %rsi
    decq %rdi
    jnz .Lgroup

    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
