    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Convert the element count to a count of eight-element groups.
    shrq    $3, %rdi

.Lgroup_loop:
    # Insertion sort: for i = 1, ..., 7.
    movl    $1, %ecx

.Louter_loop:
    # key = a[i], j = i - 1
    movq    (%rsi,%rcx,8), %rax
    leaq    -1(%rcx), %rdx

.Linner_loop:
    # Stop if j < 0.
    testq   %rdx, %rdx
    js      .Linsert_key

    # Stop unless a[j] > key, using a signed comparison.
    movq    (%rsi,%rdx,8), %r8
    cmpq    %rax, %r8
    jle     .Linsert_key

    # Shift a[j] one position to the right.
    movq    %r8, 8(%rsi,%rdx,8)
    decq    %rdx
    jmp     .Linner_loop

.Linsert_key:
    # a[j + 1] = key; j may be -1 here.
    movq    %rax, 8(%rsi,%rdx,8)

    incq    %rcx
    cmpq    $8, %rcx
    jne     .Louter_loop

    # Advance to the next group.
    addq    $64, %rsi
    decq    %rdi
    jne     .Lgroup_loop

    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
