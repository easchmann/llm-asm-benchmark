.text
.globl syrk
.type syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = current row of C
    # r13 = current row i of A
    # r14 = size of an A row in bytes
    # r15 = size of a C row in bytes
    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %rsi, %r14
    shlq    $3, %r14
    movq    %rdi, %r15
    shlq    $3, %r15

    xorl    %ebx, %ebx              # i = 0

.Lrow_loop:
    leaq    1(%rbx), %r8            # number of columns: i + 1
    movq    %rcx, %r9               # r9 = row j of A, initially row 0
    movq    %r12, %r11              # r11 = &C[i][0]

.Lcolumn_loop:
    xorpd   %xmm2, %xmm2            # dot product = 0.0
    xorl    %eax, %eax              # k = 0

.Ldot_loop:
    movsd   (%r13,%rax,8), %xmm3
    mulsd   (%r9,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ldot_loop

    mulsd   %xmm0, %xmm2            # alpha * dot product
    movsd   (%r11), %xmm4
    mulsd   %xmm1, %xmm4            # beta * C[i][j]
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r11)

    addq    $8, %r11                # next C column
    addq    %r14, %r9               # next A row (next j)
    decq    %r8
    jnz     .Lcolumn_loop

    addq    %r14, %r13              # next row i of A
    addq    %r15, %r12              # next row of C
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lrow_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
