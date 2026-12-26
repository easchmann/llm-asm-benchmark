.globl sort8
.text

sort8:
    # System V: rdi = n, rsi = a
    shrq $3, %rdi              # number of groups = n / 8
    testq %rdi, %rdi
    je .Ldone                   # n is positive multiple of 8, so this is just safety

.Lgroup_loop:
    # Insertion sort on the 8 elements at (%rsi)
    movq $1, %rcx               # i = 1

.Louter:
    # key = a[i]
    movq (%rsi,%rcx,8), %rax
    leaq -1(%rcx), %rdx         # j = i - 1

.Linner:
    # while j >= 0 and a[j] > key
    testq %rdx, %rdx
    js .Lplace                  # j < 0 -> done

    # compare a[j] with key (signed)
    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Lplace                 # a[j] <= key -> done

    # a[j+1] = a[j]
    movq %r8, 8(%rsi,%rdx,8)
    decq %rdx
    jmp .Linner

.Lplace:
    # a[j+1] = key
    leaq 1(%rdx), %r8
    movq %rax, (%rsi,%r8,8)

    incq %rcx
    cmpq $8, %rcx
    jne .Louter

    # next group
    addq $64, %rsi
    decq %rdi
    jne .Lgroup_loop

.Ldone:
    ret
