    .text
    .globl sort8
    .type sort8, @function
sort8:
    shrq $3, %rdi              # number of groups of 8
    jz .Ldone
.Lgroup:
    movl $1, %ecx              # i = 1
.Louter:
    movq (%rsi,%rcx,8), %rax   # key = a[i]
    movq %rcx, %rdx            # j = i
.Linner:
    testq %rdx, %rdx
    jz .Lplace
    movq -8(%rsi,%rdx,8), %r8  # a[j-1]
    cmpq %rax, %r8             # a[j-1] - key
    jle .Lplace                # a[j-1] <= key (signed)
    movq %r8, (%rsi,%rdx,8)    # shift up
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
