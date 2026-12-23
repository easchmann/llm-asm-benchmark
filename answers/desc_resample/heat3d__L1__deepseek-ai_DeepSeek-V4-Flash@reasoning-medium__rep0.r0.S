.section .rodata
.LC0:
    .double 0.125

.text
.macro PASS name
    # i loop: i = 1..n-2
    movq $1, %r8
    movq %r12, %r10
    subq $2, %r10              # r10 = n-2

.L\name\_i_loop:
    cmpq %r10, %r8
    jg .L\name\_i_end

    # j loop
    movq $1, %r9
.L\name\_j_loop:
    cmpq %r10, %r9
    jg .L\name\_j_end

    # k loop
    movq $1, %r11
.L\name\_k_loop:
    cmpq %r10, %r11
    jg .L\name\_k_end

    # offset = i*n^2 + j*n + k
    movq %r8, %rax
    imulq %rbx, %rax           # i*n^2
    movq %r9, %rcx
    imulq %r12, %rcx           # j*n
    addq %rcx, %rax
    addq %r11, %rax            # rax = offset

    # load center A[i][j][k]
    leaq (%rsi, %rax, 8), %rdx
    movsd (%rdx), %xmm0

    # A[i-1][j][k]
    movq %rax, %rcx
    subq %rbx, %rcx
    movsd (%rsi, %rcx, 8), %xmm1

    # A[i+1][j][k]
    leaq (%rax, %rbx), %rcx
    movsd (%rsi, %rcx, 8), %xmm2

    # A[i][j-1][k]
    movq %rax, %rcx
    subq %r12, %rcx
    movsd (%rsi, %rcx, 8), %xmm3

    # A[i][j+1][k]
    leaq (%rax, %r12), %rcx
    movsd (%rsi, %rcx, 8), %xmm4

    # A[i][j][k-1]
    leaq -1(%rax), %rcx
    movsd (%rsi, %rcx, 8), %xmm5

    # A[i][j][k+1]
    leaq 1(%rax), %rcx
    movsd (%rsi, %rcx, 8), %xmm6

    # result = 0.125 * (2*center + sum of six neighbors)
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7         # 2*center
    addsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7
    mulsd .LC0(%rip), %xmm7    # *0.125

    # store to dst
    leaq (%rdi, %rax, 8), %rcx
    movsd %xmm7, (%rcx)

    incq %r11
    jmp .L\name\_k_loop
.L\name\_k_end:
    incq %r9
    jmp .L\name\_j_loop
.L\name\_j_end:
    incq %r8
    jmp .L\name\_i_loop
.L\name\_i_end:
.endm

.globl heat3d
heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r12           # n
    movq %rdi, %r13           # tsteps
    movq %rdx, %r14           # A
    movq %rcx, %r15           # B

    # n^2
    movq %r12, %rax
    imulq %r12, %rax
    movq %rax, %rbx           # rbx = n*n

    xorl %ebp, %ebp           # tsteps counter

.Ltloop:
    cmpq %r13, %rbp
    jge .Ldone

    # pass1: A -> B
    movq %r14, %rsi
    movq %r15, %rdi
    PASS pass1

    # pass2: B -> A
    movq %r15, %rsi
    movq %r14, %rdi
    PASS pass2

    incq %rbp
    jmp .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
