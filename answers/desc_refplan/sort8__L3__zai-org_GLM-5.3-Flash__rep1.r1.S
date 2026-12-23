# void sort8(long n, long *a)
# Sorts each consecutive group of 8 elements of a into ascending order, in place.
# n is a positive multiple of 8, elements are signed 64-bit.

    .text
    .globl sort8
sort8:
    # rdi = n, rsi = a
    sarq  $3, %rdi          # rdi = number of groups (n / 8)
    jmp   .Lgroup_check

.Lgroup_loop:
    # ---- insertion sort of 8 elements at (%rsi) ----
    leaq  8(%rsi), %rcx     # rcx = pointer to element with outer index i (starts at 1)
    leaq  64(%rsi), %r9     # r9 = one past the last element (end sentinel),
                            # so i runs from 1 through 7 inclusive

.Louter:
    movq  (%rcx), %rax      # rax = key = a[i]
    movq  %rcx, %rdx        # rdx = pointer to element j (starts at j = i-1)
    subq  $8, %rdx

.Linner:
    cmpq  %rsi, %rdx
    jb    .Lplace           # j < 0 (before group start): stop shifting
    movq  (%rdx), %r8       # r8 = a[j]
    cmpq  %rax, %r8
    jle   .Lplace           # a[j] <= key (signed): stop shifting
    movq  %r8, 8(%rdx)      # a[j+1] = a[j]
    subq  $8, %rdx          # j--
    jmp   .Linner

.Lplace:
    movq  %rax, 8(%rdx)     # a[j+1] = key
    addq  $8, %rcx          # i++
    cmpq  %r9, %rcx
    jb    .Louter           # continue while i < 8

    addq  $64, %rsi         # advance to next group
.Lgroup_check:
    testq %rdi, %rdi
    jz    .Ldone
    decq  %rdi
    jmp   .Lgroup_loop

.Ldone:
    ret
