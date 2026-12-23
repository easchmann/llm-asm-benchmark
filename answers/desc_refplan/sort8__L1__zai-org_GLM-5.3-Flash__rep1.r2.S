# sort8: sort each group of 8 consecutive longs in ascending order.
# void sort8(long n, long *a)
# System V AMD64: n in rdi, a in rsi.

    .text
    .code64
    .globl sort8
    .type  sort8, @function
sort8:
    # r8 = number of groups = n / 8
    movq    %rdi, %r8
    shrq    $3, %r8
    testq   %r8, %r8
    jz      .Ldone                  # nothing to do (defensive)

    # Per group: insertion sort of a[0..7]
    # rcx = i (index of key, 1..7)
    # rax = key
    # rdx = j (index scanning leftwards)
    # r9  = temporary for shifting
.Lgroup:
    movq    $1, %rcx                # i = 1
.Liloop:
    movq    (%rsi,%rcx,8), %rax     # key = a[i]
    leaq    -1(%rcx), %rdx          # j = i - 1
.Ljloop:
    testq   %rdx, %rdx
    js      .Lplace                 # j < 0 -> insert
    cmpq    %rax, (%rsi,%rdx,8)     # signed compare a[j] > key ?
    jle     .Lplace                 # a[j] <= key -> insert here
    movq    (%rsi,%rdx,8), %r9      # a[j+1] = a[j]
    movq    %r9, 8(%rsi,%rdx,8)
    decq    %rdx
    jmp     .Ljloop
.Lplace:
    movq    %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
    incq    %rcx
    cmpq    $7, %rcx
    jbe     .Liloop                 # while i <= 7

    addq    $64, %rsi               # next group of 8 longs
    decq    %r8
    jnz     .Lgroup
.Ldone:
    ret
    .size sort8, .-sort8
