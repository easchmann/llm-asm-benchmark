    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    # rdi = n, rsi = a  (System V)
    shrq    $3, %rdi              # number of 8-element groups = n >> 3
    jz      .Ldone                # guard (n is a positive multiple of 8)

.Lgroup:
    movq    $1, %rcx              # i = 1
.Li:
    movq    (%rsi,%rcx,8), %rax   # key = a[i]
    leaq    -1(%rcx), %rdx        # j = i - 1

.Lij:
    testq   %rdx, %rdx
    js      .Lplace               # j < 0 -> stop shifting
    movq    (%rsi,%rdx,8), %r8    # tmp = a[j]
    cmpq    %rax, %r8             # signed compare a[j] vs key
    jle     .Lplace               # a[j] <= key -> stop shifting
    movq    %r8, 8(%rsi,%rdx,8)   # a[j+1] = a[j]
    decq    %rdx
    jmp     .Lij

.Lplace:
    movq    %rax, 8(%rsi,%rdx,8)  # a[j+1] = key
    incq    %rcx
    cmpq    $8, %rcx
    jl      .Li                   # i = 1 .. 7

    addq    $64, %rsi             # advance to the next group of 8 (8 * 8 bytes)
    decq    %rdi
    jnz     .Lgroup

.Ldone:
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
