# void sort8(long n, long *a)
# Sorts each group of 8 longs in place with an insertion sort.
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl sort8
    .type  sort8, @function
sort8:
    # rdi = n, rsi = a
    movq   %rdi, %r9
    shrq   $3, %r9             # r9 = number of groups (n/8)
    je     .Ldone

.Lgroup:
    # Insertion sort of the 8 longs at (%rsi) ... 56(%rsi)
    movq   $1, %rcx            # rcx = i = 1
.Li_loop:
    movq   (%rsi,%rcx,8), %rax # rax = key = a[i]
    leaq   -1(%rcx), %rdx      # rdx = j = i - 1
.Lj_loop:
    testq  %rdx, %rdx
    js     .Linsert            # j < 0 -> place key at a[0]
    movq   (%rsi,%rdx,8), %r8  # r8 = a[j]
    cmpq   %rax, %r8
    jle    .Linsert            # a[j] <= key (signed) -> stop shifting
    movq   %r8, 8(%rsi,%rdx,8) # a[j+1] = a[j]
    decq   %rdx
    jmp    .Lj_loop
.Linsert:
    movq   %rax, 8(%rsi,%rdx,8) # a[j+1] = key
    incq   %rcx
    cmpq   $8, %rcx
    jl     .Li_loop            # i < 8 -> next key

    addq   $64, %rsi           # advance to next group
    decq   %r9
    jne    .Lgroup

.Ldone:
    ret
    .size sort8, . - sort8
