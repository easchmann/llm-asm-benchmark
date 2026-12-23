    .text
    .globl sort8
    .type sort8, @function
sort8:
    shrq    $3, %rdi
    jz      .Ldone
.Louter:
    movl    $1, %ecx
.Liloop:
    movq    (%rsi,%rcx,8), %rax
    movq    %rcx, %rdx
.Linner:
    testq   %rdx, %rdx
    jz      .Lplace
    movq    -8(%rsi,%rdx,8), %r8
    cmpq    %rax, %r8
    jle     .Lplace
    movq    %r8, (%rsi,%rdx,8)
    decq    %rdx
    jmp     .Linner
.Lplace:
    movq    %rax, (%rsi,%rdx,8)
    incq    %rcx
    cmpq    $8, %rcx
    jb      .Liloop
    addq    $64, %rsi
    decq    %rdi
    jnz     .Louter
.Ldone:
    ret
    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
