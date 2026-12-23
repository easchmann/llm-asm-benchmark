    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Convert the element count to a count of eight-element groups.
    shrq    $3, %rdi

.Lgroup:
    # Insertion sort of the group at %rsi, for i = 1, ..., 7.
    movl    $1, %ecx

.Louter:
    movq    (%rsi,%rcx,8), %rax       # key = a[i]
    movq    %rcx, %rdx
    decq    %rdx                      # j = i - 1

.Linner:
    testq   %rdx, %rdx
    js      .Lplace                   # stop when j < 0

    movq    (%rsi,%rdx,8), %r8        # r8 = a[j]
    cmpq    %rax, %r8
    jle     .Lplace                   # signed: stop if a[j] <= key

    movq    %r8, 8(%rsi,%rdx,8)       # a[j + 1] = a[j]
    decq    %rdx
    jmp     .Linner

.Lplace:
    movq    %rax, 8(%rsi,%rdx,8)      # a[j + 1] = key
    incq    %rcx
    cmpq    $8, %rcx
    jb      .Louter

    addq    $64, %rsi                 # advance to the next group
    decq    %rdi
    jnz     .Lgroup

    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
