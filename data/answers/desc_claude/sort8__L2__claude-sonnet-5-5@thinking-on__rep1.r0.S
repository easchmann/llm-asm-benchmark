    .text
    .globl sort8
    .type sort8, @function
sort8:
    shr     $3, %rdi            # number of groups
    jz      .Ldone
.Lgroup:
    mov     $1, %ecx            # i = 1
.Louter:
    mov     (%rsi,%rcx,8), %rax # key = a[i]
    mov     %rcx, %rdx          # j = i
.Linner:
    test    %rdx, %rdx
    jz      .Lplace
    mov     -8(%rsi,%rdx,8), %r8
    cmp     %rax, %r8           # a[j-1] <= key ?
    jle     .Lplace
    mov     %r8, (%rsi,%rdx,8)
    dec     %rdx
    jmp     .Linner
.Lplace:
    mov     %rax, (%rsi,%rdx,8)
    inc     %rcx
    cmp     $8, %rcx
    jb      .Louter
    add     $64, %rsi
    dec     %rdi
    jnz     .Lgroup
.Ldone:
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
