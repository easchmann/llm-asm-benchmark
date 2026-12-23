    .text
    .globl sort8
    .type sort8, @function
sort8:
    # n is a positive multiple of 8; convert it to a group count.
    shrq    $3, %rdi
    testq   %rdi, %rdi
    je      .Ldone

.Lgroup_loop:
    # Insertion sort of the eight signed 64-bit elements at %rsi.
    movq    $1, %rcx                # i = 1

.Louter_loop:
    cmpq    $8, %rcx
    jge     .Lgroup_sorted

    movq    (%rsi,%rcx,8), %rax      # key = a[i]
    leaq    -1(%rcx), %rdx           # j = i - 1

.Linner_loop:
    testq   %rdx, %rdx
    js      .Linsert_key             # stop when j < 0

    movq    (%rsi,%rdx,8), %r8       # a[j]
    cmpq    %rax, %r8
    jle     .Linsert_key             # stop when a[j] <= key (signed)

    movq    %r8, 8(%rsi,%rdx,8)      # a[j + 1] = a[j]
    decq    %rdx
    jmp     .Linner_loop

.Linsert_key:
    movq    %rax, 8(%rsi,%rdx,8)     # a[j + 1] = key
    incq    %rcx
    jmp     .Louter_loop

.Lgroup_sorted:
    addq    $64, %rsi                # advance to the next group
    decq    %rdi
    jnz     .Lgroup_loop

.Ldone:
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
