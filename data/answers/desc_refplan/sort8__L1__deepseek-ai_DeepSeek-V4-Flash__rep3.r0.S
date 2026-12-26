.globl sort8
.text

sort8:
    # rdi = n, rsi = a
    shrq $3, %rdi               # rdi = number of groups (n / 8)
    testq %rdi, %rdi
    jz .Ldone                   # if n==0 (shouldn't happen) return

.Lgroup_loop:
    # insertion sort for one group of 8 at (rsi)
    movq $1, %rcx               # outer i = 1

.Louter:
    cmpq $8, %rcx
    je .Lnext_group

    movq (%rsi,%rcx,8), %rax    # key = a[i]
    movq %rcx, %rdx             # j = i - 1
    decq %rdx

.Linner:
    # while (j >= 0 && a[j] > key)
    cmpq $0, %rdx
    jl .Lstore_key              # if j < 0, done

    movq (%rsi,%rdx,8), %r8
    cmpq %rax, %r8
    jle .Lstore_key             # if a[j] <= key, done

    # shift a[j] to a[j+1]
    movq %r8, 8(%rsi,%rdx,8)
    decq %rdx                   # j--
    jmp .Linner

.Lstore_key:
    # a[j+1] = key
    incq %rdx
    movq %rax, (%rsi,%rdx,8)

    incq %rcx                   # i++
    jmp .Louter

.Lnext_group:
    addq $64, %rsi              # move to next group (8 * 8 bytes)
    decq %rdi
    jnz .Lgroup_loop

.Ldone:
    ret
