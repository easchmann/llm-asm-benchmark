    .text
    .globl sort8
    .type sort8, @function
sort8:
    test %rdi, %rdi
    jle .Ldone
    lea (%rsi,%rdi,8), %r8
.Louter:
    mov $1, %ecx
.Li:
    mov (%rsi,%rcx,8), %rax
    mov %rcx, %rdx
.Lj:
    test %rdx, %rdx
    jz .Lplace
    mov -8(%rsi,%rdx,8), %r9
    cmp %rax, %r9
    jle .Lplace
    mov %r9, (%rsi,%rdx,8)
    dec %rdx
    jmp .Lj
.Lplace:
    mov %rax, (%rsi,%rdx,8)
    inc %rcx
    cmp $8, %rcx
    jb .Li
    add $64, %rsi
    cmp %r8, %rsi
    jb .Louter
.Ldone:
    ret
    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
