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
    # rax holds the key being inserted; rdx is j = i - 1.
    movq (%rsi,%rcx,8), %rax
    leaq -1(%rcx), %rdx

.Linner_loop:
    testq %rdx, %rdx
    js .Lplace_key

    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Lplace_key              # Stop unless a[j] > key (signed).

    movq %r8, 8(%rsi,%rdx,8)     # a[j + 1] = a[j]
    decq %rdx
    jmp .Linner_loop

.Lplace_key:
    # When j == -1, this address is a[0].
    movq %rax, 8(%rsi,%rdx,8)

    incq %rcx
    cmpq $8, %rcx
    jl .Louter_loop

    # Advance to the next group of eight longs.
    addq $64, %rsi
    decq %rdi
    jnz .Lgroup_loop

    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
