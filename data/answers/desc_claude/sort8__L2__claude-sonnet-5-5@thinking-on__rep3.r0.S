    .text
    .globl sort8
    .type sort8, @function
sort8:
    test    %rdi, %rdi
    jle     .Ldone
    shr     $3, %rdi
.Lgroup:
    mov     $1, %ecx
.Li:
    mov     (%rsi,%rcx,8), %rax
    mov     %rcx, %rdx
.Lj:
    test    %rdx, %rdx
    jz      .Lplace
    mov     -8(%rsi,%rdx,8), %r8
    cmp     %rax, %r8
    jle     .Lplace
    mov     %r8, (%rsi,%rdx,8)
    dec     %rdx
    jmp     .Lj
.Lplace:
    mov     %rax, (%rsi,%rdx,8)
    inc     %rcx
    cmp     $8, %rcx
    jl      .Li
    add     $64, %rsi
    dec     %rdi
    jnz     .Lgroup
.Ldone:
    ret
    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
