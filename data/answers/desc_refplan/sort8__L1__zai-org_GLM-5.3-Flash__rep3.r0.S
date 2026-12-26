# sort8(long n, long *a)
# Sorts each group of 8 consecutive signed 64-bit elements of a[] in
# ascending order, in place, using a scalar insertion sort per group.
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl sort8
    .type  sort8, @function
sort8:
    # rdi = n, rsi = a
    shr  $3, %rdi                 # number of groups = n / 8
    test %rdi, %rdi
    je   .Ldone                   # n == 0 (defensive; n is positive)

.Lgroup:                          # rsi points at the current group
    mov  $1, %ecx                 # i = 1

.Lins_i:                          # insert element i into sorted prefix [0..i-1]
    movq (%rsi,%rcx,8), %rax      # key = a[i]
    lea  -1(%rcx), %rdx           # j = i - 1

.Lins_j:
    test %rdx, %rdx
    js   .Lplace                  # j < 0  -> insert at position 0
    movq (%rsi,%rdx,8), %r8       # r8 = a[j]
    cmp  %rax, %r8
    jle  .Lplace                  # a[j] <= key (signed) -> stop shifting
    movq %r8, 8(%rsi,%rdx,8)      # a[j+1] = a[j]
    dec  %rdx
    jmp  .Lins_j

.Lplace:
    movq %rax, 8(%rsi,%rdx,8)     # a[j+1] = key
    inc  %rcx
    cmp  $7, %rcx
    jbe  .Lins_i                  # while i <= 7

    add  $64, %rsi                # advance to next group of 8
    dec  %rdi
    jne  .Lgroup

.Ldone:
    ret
    .size sort8, .-sort8
