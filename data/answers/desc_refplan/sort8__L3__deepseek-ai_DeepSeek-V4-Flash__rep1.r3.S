.globl sort8
sort8:
    # rdi = n, rsi = a
    shrq $3, %rdi          # number of groups = n / 8

.Lgroup_loop:
    testq %rdi, %rdi
    jz .Ldone

    # Insertion sort on 8 elements at (%rsi)
    movq $1, %rcx          # i = 1

.Li_loop:
    cmpq $8, %rcx
    jge .Lnext_group

    movq (%rsi,%rcx,8), %rax    # key = a[i]

    movq %rcx, %rdx
    decq %rdx                    # j = i - 1

.Lj_loop:
    testq %rdx, %rdx
    js .Lplace_key               # j < 0

    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Lplace_key              # a[j] <= key, done

    movq %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
    decq %rdx
    jmp .Lj_loop

.Lplace_key:
    movq %rax, 8(%rsi,%rdx,8)    # a[j+1] = key

    incq %rcx
    jmp .Li_loop

.Lnext_group:
    addq $64, %rsi
    decq %rdi
    jmp .Lgroup_loop

.Ldone:
    ret
