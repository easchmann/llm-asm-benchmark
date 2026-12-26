    .text
    .globl sort8
    .type sort8, @function
sort8:
    shrq $3, %rdi            # number of groups
    jz .Ldone
.Lgroup:
    movl $1, %ecx            # i = 1
.Louter:
    movq (%rsi,%rcx,8), %rax # key = a[i]
    movq %rcx, %rdx          # insertion position
.Linner:
    testq %rdx, %rdx
    jz .Lplace
    movq -8(%rsi,%rdx,8), %r8
    cmpq %rax, %r8           # r8 - key
    jle .Lplace              # a[pos-1] <= key (signed)
    movq %r8, (%rsi,%rdx,8)
    decq %rdx
    jmp .Linner
.Lplace:
    movq %rax, (%rsi,%rdx,8)
    incq %rcx
    cmpq $8, %rcx
    jb .Louter
    addq $64, %rsi
    decq %rdi
    jnz .Lgroup
.Ldone:
    ret
    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
