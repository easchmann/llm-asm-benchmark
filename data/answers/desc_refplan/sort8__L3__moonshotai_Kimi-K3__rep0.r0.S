    .text
    .globl  sort8
    .type   sort8, @function
# void sort8(long n, long *a)
#   rdi = n  (positive multiple of 8), rsi = a
# Sorts each consecutive group of 8 longs in place (insertion sort, signed).
sort8:
    shrq    $3, %rdi                # rdi = number of 8-element groups
.Lgroup:
    movl    $1, %ecx                # i = 1
.Louter:
    movq    (%rsi,%rcx,8), %rax     # key = a[i]
    leaq    -1(%rcx), %rdx          # j = i - 1
.Linner:
    testq   %rdx, %rdx
    js      .Linsert                # j < 0: insert at position 0
    movq    (%rsi,%rdx,8), %r8      # r8 = a[j]
    cmpq    %rax, %r8
    jle     .Linsert                # a[j] <= key (signed): insert at j+1
    movq    %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
    decq    %rdx                    # j--
    jmp     .Linner
.Linsert:
    movq    %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
    incq    %rcx                    # i++
    cmpq    $8, %rcx
    jl      .Louter                 # while i < 8
    addq    $64, %rsi               # advance to next group
    decq    %rdi
    jnz     .Lgroup
    ret
    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
