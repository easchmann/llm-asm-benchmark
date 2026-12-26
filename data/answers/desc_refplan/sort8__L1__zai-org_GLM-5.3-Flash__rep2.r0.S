# void sort8(long n, long *a)
# Sorts each group of 8 consecutive longs in ascending order, in place.
# Scalar insertion sort per group, per the plan.

    .text
    .globl sort8
    .type sort8, @function
sort8:
    sarq $3, %rdi              # rdi = number of groups (n / 8), n is a positive multiple of 8
    je .Ldone                  # safety: nothing to do (n should be positive)

.Lgroup:
    movq $1, %rcx              # rcx = i = 1 (insertion sort index)

.Louter:
    movq (%rsi,%rcx,8), %rax   # rax = key = a[i]
    leaq -1(%rcx), %rdx        # rdx = j = i - 1

.Linner:
    testq %rdx, %rdx
    js .Linsert                # j < 0 -> done shifting, insert key at a[j+1]
    movq (%rsi,%rdx,8), %r8    # r8 = a[j]
    cmpq %rax, %r8
    jle .Linsert               # a[j] <= key (signed) -> stop shifting
    movq %r8, 8(%rsi,%rdx,8)   # a[j+1] = a[j]
    decq %rdx                  # j--
    jmp .Linner

.Linsert:
    movq %rax, 8(%rsi,%rdx,8)  # a[j+1] = key
    incq %rcx                  # i++
    cmpq $8, %rcx
    jl .Louter                 # while i < 8

    addq $64, %rsi             # advance to next group of 8 longs
    decq %rdi                  # groups--
    jne .Lgroup

.Ldone:
    ret
    .size sort8, .-sort8
