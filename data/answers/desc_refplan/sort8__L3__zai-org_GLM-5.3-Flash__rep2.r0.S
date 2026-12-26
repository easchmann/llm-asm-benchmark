# sort8(long n, long *a)
# Sorts each consecutive group of 8 longs of a[] into ascending order, in place.
# n is a positive multiple of 8. Signed 64-bit comparisons.

    .text
    .globl sort8
    .type  sort8, @function
sort8:
    # System V: n in %rdi, a in %rsi
    # %rdi <- number of groups (n / 8)
    # %rsi <- pointer to current group (advances by 64 bytes per group)
    # Group-local registers:
    #   %rcx = i (outer index, 1..7), %rax = key (element i)
    #   %rdx = j (inner index),       %r8  = temporary (element j)
    shrq    $3, %rdi
    testq   %rdi, %rdi
    jz      .Ldone                 # defensive; n > 0 by contract

.Lgroup:
    movq    $1, %rcx               # i = 1
.Louter:
    movq    (%rsi,%rcx,8), %rax    # key = a_group[i]
    leaq    -1(%rcx), %rdx         # j = i - 1
.Linner:
    testq   %rdx, %rdx
    js      .Lplace                # j < 0 -> insert here (no read outside group)
    movq    (%rsi,%rdx,8), %r8     # r8 = element j
    cmpq    %rax, %r8
    jle     .Lplace                # element j <= key -> insert here (signed)
    movq    %r8, 8(%rsi,%rdx,8)    # element j+1 = element j  (shift right)
    decq    %rdx
    jmp     .Linner
.Lplace:
    movq    %rax, 8(%rsi,%rdx,8)   # element j+1 = key
    incq    %rcx
    cmpq    $8, %rcx
    jl      .Louter                # while i < 8

    addq    $64, %rsi              # next group of 8 elements
    decq    %rdi
    jnz     .Lgroup
.Ldone:
    ret
    .size   sort8, .-sort8
