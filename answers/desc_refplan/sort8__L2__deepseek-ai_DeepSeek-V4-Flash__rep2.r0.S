.globl sort8
sort8:
    # rdi = n, rsi = a
    # number of groups = n / 8
    shrq  $3, %rdi
    # if zero groups, return
    testq %rdi, %rdi
    jz    .Lend

.Lgroup_loop:
    # Insertion sort for one group of 8 longs starting at (rsi)
    # i = 1 .. 7
    movl  $1, %ecx
.Li_loop:
    # key = a[i]
    movq  (%rsi,%rcx,8), %rax
    # j = i - 1
    leaq  -1(%rcx), %rdx

.Lj_loop:
    # if j < 0, break
    testq %rdx, %rdx
    js    .Lplace
    # load a[j]
    movq  (%rsi,%rdx,8), %r8
    # if a[j] > key, shift
    cmpq  %rax, %r8
    jle   .Lplace
    # a[j+1] = a[j]
    movq  %r8, 8(%rsi,%rdx,8)
    # j--
    decq  %rdx
    jmp   .Lj_loop

.Lplace:
    # a[j+1] = key
    movq  %rax, 8(%rsi,%rdx,8)
    # i++
    incq  %rcx
    cmpq  $7, %rcx
    jle   .Li_loop

    # next group
    addq  $64, %rsi
    decq  %rdi
    jnz   .Lgroup_loop

.Lend:
    ret
