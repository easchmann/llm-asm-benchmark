.globl sort8
sort8:
    # rdi = n, rsi = a
    # We need to process n/8 groups
    shrq $3, %rdi          # number of groups = n / 8

    # Outer loop over each group of 8
.Lgroup_loop:
    testq %rdi, %rdi
    jz .Ldone

    # Insertion sort on the 8 long elements at (%rsi)
    # We'll use rcx as index i from 1 to 7
    movl $1, %ecx

.Li_loop:
    cmpl $8, %ecx
    jge .Lnext_group

    # key = a[i]
    movq (%rsi,%rcx,8), %rax

    # j = i - 1
    movl %ecx, %edx
    decl %edx

.Lj_loop:
    # while j >= 0 and a[j] > key
    testl %edx, %edx
    js .Lplace_key
    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Lplace_key

    # a[j+1] = a[j]
    movq %r8, 8(%rsi,%rdx,8)
    decl %edx
    jmp .Lj_loop

.Lplace_key:
    # a[j+1] = key
    movq %rax, 8(%rsi,%rdx,8)

    incl %ecx
    jmp .Li_loop

.Lnext_group:
    addq $64, %rsi         # advance to next group
    decq %rdi
    jmp .Lgroup_loop

.Ldone:
    ret
