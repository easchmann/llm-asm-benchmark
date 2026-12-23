    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    # rdi = n (positive multiple of 8), rsi = a
    shrq    $3, %rdi                # rdi = number of 8-element groups

.Lgroup:
    # Insertion sort of the 8 signed longs at (%rsi) .. 56(%rsi)
    movl    $1, %ecx                # i = 1
.Louter:
    movq    (%rsi,%rcx,8), %rax     # key = a[i]
    leaq    -1(%rcx), %rdx          # j = i - 1
.Linner:
    testq   %rdx, %rdx
    js      .Lplace                 # j < 0: key goes to a[0]
    movq    (%rsi,%rdx,8), %r8      # r8 = a[j]
    cmpq    %rax, %r8
    jle     .Lplace                 # a[j] <= key (signed): stop shifting
    movq    %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
    decq    %rdx
    jmp     .Linner
.Lplace:
    movq    %rax, 8(%rsi,%rdx,8)    # a[j+1] = key
    incq    %rcx
    cmpq    $8, %rcx
    jb      .Louter                 # next i (1..7)

    addq    $64, %rsi               # advance to next group
    decq    %rdi
    jnz     .Lgroup
    ret
    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
