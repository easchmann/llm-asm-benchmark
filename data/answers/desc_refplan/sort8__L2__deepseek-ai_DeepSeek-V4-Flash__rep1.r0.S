.globl sort8
.text

sort8:
    # rdi = n (multiple of 8), rsi = a
    shrq $3, %rdi                     # rdi = number of groups (n/8)

    # Outer loop over groups
.Lgroup_loop:
    testq %rdi, %rdi
    jz .Ldone

    # Insertion sort for this group (8 elements starting at rsi)
    movq $1, %rcx                     # i = 1
.Lfor_i:
    cmpq $8, %rcx
    jge .Lnext_group

    movq (%rsi,%rcx,8), %rax          # key = a[i]
    leaq -1(%rcx), %rdx               # j = i - 1
.Lwhile_j:
    testq %rdx, %rdx
    js .Lplace_key                    # j < 0 -> place key

    movq (%rsi,%rdx,8), %r8           # r8 = a[j]
    cmpq %rax, %r8
    jle .Lplace_key                   # if a[j] <= key, stop

    # shift a[j] to a[j+1]
    movq %r8, 8(%rsi,%rdx,8)
    decq %rdx
    jmp .Lwhile_j

.Lplace_key:
    movq %rax, 8(%rsi,%rdx,8)         # a[j+1] = key

    incq %rcx
    jmp .Lfor_i

.Lnext_group:
    addq $64, %rsi                    # advance to next group
    decq %rdi
    jmp .Lgroup_loop

.Ldone:
    ret
