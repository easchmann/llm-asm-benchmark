# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in place using insertion sort.
# GNU assembler, AT&T syntax, x86-64 System V.

.text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n, rsi = a
    sar $3, %rdi            # group count = n / 8
    # loop over groups
.Lgroup:
    # insertion sort of 8 elements at [rsi .. rsi+56]
    movq $1, %rcx           # i = 1
.Liloop:
    movq (%rsi,%rcx,8), %rax    # key = a[i]
    leaq -1(%rcx), %rdx         # j = i - 1
.Linloop:
    testq %rdx, %rdx
    js .Lplace                   # j < 0 -> done shifting
    movq (%rsi,%rdx,8), %r8      # r8 = a[j]
    cmpq %rax, %r8
    jle .Lplace                  # a[j] <= key -> done shifting
    movq %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
    decq %rdx
    jmp .Linloop
.Lplace:
    movq %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
    incq %rcx
    cmpq $8, %rcx
    jb .Liloop                   # next i while i < 8
    # group done, advance to next group
    addq $64, %rsi
    decq %rdi
    jnz .Lgroup
    ret
.size sort8, . - sort8
