.globl sort8
.type sort8, @function

sort8:
    # rdi = n, rsi = a
    # Convert n (elements) to number of groups (8 elements per group)
    shrq $3, %rdi          # rdi = n / 8

.Lgroup_loop:
    testq %rdi, %rdi
    jz .Ldone

    # Insertion sort for current group of 8 at rsi
    movq $1, %rcx          # i = 1
.Louter:
    cmpq $8, %rcx
    jge .Lnext_group

    # key = a[i]
    movq (%rsi,%rcx,8), %rax

    # j = i - 1
    leaq -1(%rcx), %rdx

.Linner:
    # while j >= 0 && a[j] > key
    testq %rdx, %rdx
    js .Lstore

    cmpq %rax, (%rsi,%rdx,8)
    jle .Lstore

    # a[j+1] = a[j]
    movq (%rsi,%rdx,8), %r8
    movq %r8, 8(%rsi,%rdx,8)

    # j--
    decq %rdx
    jmp .Linner

.Lstore:
    # a[j+1] = key
    movq %rax, 8(%rsi,%rdx,8)

    # i++
    incq %rcx
    jmp .Louter

.Lnext_group:
    # advance to next group
    addq $64, %rsi
    decq %rdi
    jmp .Lgroup_loop

.Ldone:
    ret
.size sort8, .-sort8
