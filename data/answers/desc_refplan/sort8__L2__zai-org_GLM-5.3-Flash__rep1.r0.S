# void sort8(long n, long *a)
# Sorts each aligned group of 8 elements independently using an
# in-place insertion sort (strict '>' comparison, so equal elements
# are never swapped past each other).
#
# System V AMD64: n in %rdi, a in %rsi.
#
# Register usage per plan:
#   %rdi - group counter (n >> 3), counts down
#   %rsi - pointer to current group, advances 64 bytes per group
#   %rcx - outer index i (1..7)
#   %rax - key (element being inserted)
#   %rdx - inner index j
#   %r8  - temporary (element a[j])
# Only caller-saved registers are used.

    .text
    .globl sort8
    .type  sort8, @function
sort8:
    sarq    $3, %rdi            # number of groups (n is a positive
                                # multiple of 8, so this is exact)

.Lgroup:                        # loop over groups
    testq   %rdi, %rdi
    jz      .Ldone
    movl    $1, %ecx            # i = 1

.Li_loop:                       # for i = 1 .. 7
    movq    (%rsi,%rcx,8), %rax # key = a[i]
    leaq    -1(%rcx), %rdx      # j = i - 1

.Lj_loop:
    testq   %rdx, %rdx
    js      .Linsert            # j < 0 -> place key at a[0]
    movq    (%rsi,%rdx,8), %r8  # r8 = a[j]
    cmpq    %rax, %r8           # compare a[j] with key (signed)
    jle     .Linsert            # a[j] <= key -> insert here
    movq    %r8, 8(%rsi,%rdx,8) # a[j+1] = a[j]
    decq    %rdx
    jmp     .Lj_loop

.Linsert:
    movq    %rax, 8(%rsi,%rdx,8)# a[j+1] = key
    incq    %rcx
    cmpq    $8, %rcx
    jb      .Li_loop            # next i

    addq    $64, %rsi           # next group of 8 elements
    decq    %rdi
    jnz     .Lgroup

.Ldone:
    ret
    .size sort8, . - sort8
