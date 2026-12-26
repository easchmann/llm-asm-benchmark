    .text

# void sort8(long n, long *a)
# rdi = n, rsi = a (System V)
# Sorts each consecutive group of 8 longs in place using insertion sort.
    .globl sort8
sort8:
    sarq $3, %rdi               # number of groups = n / 8 (n is a positive multiple of 8)

.Lgroup:
    testq %rdi, %rdi            # groups remaining?
    je .Ldone

    # Insertion sort of the 8 elements at (%rsi) ... 56(%rsi).
    # i in rcx (1..7), key = a[i]
    movq $1, %rcx
.Louter:
    movq (%rsi, %rcx, 8), %rax  # key = a[i]
    leaq -1(%rcx), %rdx         # j = i - 1
.Linner:
    testq %rdx, %rdx
    js .Lplace                  # j < 0 -> place key at a[j+1]
    movq (%rsi, %rdx, 8), %r8   # r8 = a[j]
    cmpq %rax, %r8              # compare a[j] with key (signed)
    jle .Lplace                 # a[j] <= key -> place key at a[j+1]
    movq %r8, 8(%rsi, %rdx, 8)  # a[j+1] = a[j]
    decq %rdx                   # j--
    jmp .Linner
.Lplace:
    movq %rax, 8(%rsi, %rdx, 8) # a[j+1] = key
    incq %rcx
    cmpq $7, %rcx
    jbe .Louter                 # while i <= 7

    addq $64, %rsi              # advance to next group of 8
    decq %rdi
    jmp .Lgroup

.Ldone:
    ret
