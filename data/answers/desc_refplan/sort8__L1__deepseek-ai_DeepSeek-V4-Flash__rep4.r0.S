.globl sort8
sort8:
    # rdi = n, rsi = a
    shrq $3, %rdi              # number of groups = n / 8
.Lgroup_loop:
    testq %rdi, %rdi
    jz .Ldone

    # Insertion sort for the current group at rsi
    movq $1, %rcx              # i = 1
.Li_loop:
    cmpq $8, %rcx
    jge .Lnext_group

    movq (%rsi,%rcx,8), %rax   # key = a[i]
    leaq -1(%rcx), %rdx        # j = i - 1
.Lj_loop:
    testq %rdx, %rdx
    js .Lstore_key            # if j < 0, store

    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Lstore_key           # if a[j] <= key, done

    movq %r8, 8(%rsi,%rdx,8)  # a[j+1] = a[j]
    decq %rdx
    jmp .Lj_loop

.Lstore_key:
    movq %rax, 8(%rsi,%rdx,8) # a[j+1] = key

    incq %rcx
    jmp .Li_loop

.Lnext_group:
    addq $64, %rsi            # move to next group
    decq %rdi
    jmp .Lgroup_loop

.Ldone:
    ret
