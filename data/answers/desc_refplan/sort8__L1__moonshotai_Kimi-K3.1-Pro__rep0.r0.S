    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Convert the element count to a count of eight-element groups.
    shrq    $3, %rdi

.Lgroup_loop:
    # Insertion sort: for i = 1, ..., 7.
    movq    $1, %rcx

.Louter_loop:
    # rax = key = a[i], rdx = j = i - 1.
    movq    (%rsi,%rcx,8), %rax
    leaq    -1(%rcx), %rdx

.Linner_loop:
    # Stop when j < 0, before forming any element load.
    testq   %rdx, %rdx
    js      .Linsert_key

    movq    (%rsi,%rdx,8), %r8

    # Stop unless a[j] > key, using a signed comparison.
    cmpq    %rax, %r8
    jle     .Linsert_key

    # a[j + 1] = a[j]
    movq    %r8, 8(%rsi,%rdx,8)
    decq    %rdx
    jmp     .Linner_loop

.Linsert_key:
    # This address is a[0] when j == -1, otherwise a[j + 1].
    movq    %rax, 8(%rsi,%rdx,8)

    incq    %rcx
    cmpq    $8, %rcx
    jne     .Louter_loop

    # Advance to the next group of 8 longs (64 bytes).
    addq    $64, %rsi
    decq    %rdi
    jne     .Lgroup_loop

    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
