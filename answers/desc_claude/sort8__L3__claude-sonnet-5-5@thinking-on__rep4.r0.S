    .text
    .globl sort8
    .type sort8, @function
sort8:
    shrq    $3, %rdi            # number of groups
    jz      .Lret
.Lgroup:
    movl    $1, %ecx            # i = 1
.Louter:
    movq    (%rsi,%rcx,8), %rax # key = p[i]
    movq    %rcx, %rdx          # j = i
.Linner:
    testq   %rdx, %rdx
    jz      .Ldone
    movq    -8(%rsi,%rdx,8), %r8
    cmpq    %rax, %r8           # p[j-1] <= key ?
    jle     .Ldone
    movq    %r8, (%rsi,%rdx,8)
    decq    %rdx
    jmp     .Linner
.Ldone:
    movq    %rax, (%rsi,%rdx,8)
    incq    %rcx
    cmpq    $8, %rcx
    jb      .Louter
    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup
.Lret:
    ret
    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
