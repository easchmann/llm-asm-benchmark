    .text
    .globl sort8
    .type sort8, @function
sort8:
    testq   %rdi, %rdi
    je      .Lreturn

    movq    %rsi, %r8                   # current group's first element
    leaq    (%rsi,%rdi,8), %r9          # one past the entire array

.Lgroup:
    leaq    64(%r8), %r10               # one past this group of 8
    leaq    8(%r8), %rcx                # element to insert, starting at a[1]

.Louter:
    cmpq    %r10, %rcx
    je      .Lgroup_done

    movq    (%rcx), %rax                # key = *rcx
    movq    %rcx, %rdx                  # current insertion position

.Lshift:
    cmpq    %r8, %rdx
    je      .Lstore_key                 # reached beginning of group

    movq    -8(%rdx), %r11              # preceding element
    cmpq    %rax, %r11
    jle     .Lstore_key                 # signed preceding <= key

    movq    %r11, (%rdx)                # shift preceding element right
    subq    $8, %rdx
    jmp     .Lshift

.Lstore_key:
    movq    %rax, (%rdx)
    addq    $8, %rcx
    jmp     .Louter

.Lgroup_done:
    addq    $64, %r8
    cmpq    %r9, %r8
    jne     .Lgroup

.Lreturn:
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
