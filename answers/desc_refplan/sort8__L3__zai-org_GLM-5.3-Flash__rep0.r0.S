    .text
    .globl  sort8
    .type   sort8, @function
# void sort8(long n, long *a)
# rdi = n (number of elements, positive multiple of 8)
# rsi = a (pointer to the array)
# Sorts each consecutive group of 8 elements in ascending order (signed).
# Algorithm: classic insertion sort on each group of 8, done in scalar code.
sort8:
    # groups = n / 8 (n is positive, shift right by 3)
    shrq    $3, %rdi
    testq   %rdi, %rdi
    je      .Ldone                  # zero groups -> nothing to do

.Lgroup:
    # inner loop index i counts the element being inserted, 1..7
    movl    $1, %ecx
.Li_loop:
    movq    (%rsi,%rcx,8), %rax     # rax = key = a[i]
    leaq    -1(%rcx), %rdx          # rdx = j = i - 1
.Lj_loop:
    testq   %rdx, %rdx
    js      .Lplace                 # j < 0 -> insert at position 0
    movq    (%rsi,%rdx,8), %r8      # r8 = a[j]
    cmpq    %rax, %r8               # compare a[j] with key (signed)
    jle     .Lplace                 # a[j] <= key -> stop shifting
    movq    %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
    decq    %rdx
    jmp     .Lj_loop
.Lplace:
    movq    %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
    incq    %rcx
    cmpq    $7, %rcx
    jbe     .Li_loop                # next insertion until i == 7

    # advance to the next group of 8 elements
    addq    $64, %rsi
    decq    %rdi
    jne     .Lgroup

.Ldone:
    ret
    .size   sort8, .-sort8
