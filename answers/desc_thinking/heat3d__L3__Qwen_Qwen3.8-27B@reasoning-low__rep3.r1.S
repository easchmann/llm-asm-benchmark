.text
.globl heat3d

heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r8
    push %r9
    push %r10
    push %r11

    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B

    # r8 = n * 8  (j-stride in bytes)
    mov %r13, %r8
    shl $3, %r8

    # r9 = n * n * 8  (i-stride in bytes)
    mov %r13, %r9
    imul %r13, %r9
    shl $3, %r9

    # r10 = n - 2  (interior count per dimension)
    mov %r13, %r10
    sub $2, %r10

    # r11 = 16  (bytes to skip over 2 boundary k-elements)
    mov $16, %r11

    # xmm0 = 0.125
    movsd .Lconst0125(%rip), %xmm0

.Ltsteps:
    # ============ Pass 1: A -> B ============
    mov %r9, %rax
    add %r8, %rax
    add $8, %rax
    lea (%r14, %rax), %rcx      # rcx = &A[1][1][1]
    lea (%r15, %rax), %rdx      # rdx = &B[1][1][1]

    mov %r10, %rax              # i-loop counter
.Li1:
    mov %r10, %rbx              # j-loop counter
.Lj1:
    mov %r10, %rsi              # k-loop counter
.Lk1:
    movsd (%rcx), %xmm1         # center
    movsd -8(%rcx), %xmm2       # k-1
    addsd 8(%rcx), %xmm2        # + k+1

    lea (%rcx, %r8), %rdi       # &src[i][j+1][k]
    addsd (%rdi), %xmm2
    sub %r8, %rdi
    sub %r8, %rdi               # &src[i][j-1][k]
    addsd (%rdi), %xmm2

    lea (%rcx, %r9), %rbp       # &src[i+1][j][k]
    addsd (%rbp), %xmm2
    sub %r9, %rbp
    sub %r9, %rbp               # &src[i-1][j][k]
    addsd (%rbp), %xmm2

    # xmm2 = sum of 6 neighbors, xmm1 = center
    # result = 0.25 * center + 0.125 * sum_of_6
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3          # xmm3 = 0.125 * sum_of_6
    movsd %xmm1, %xmm4
    addsd %xmm1, %xmm4          # xmm4 = 2*center
    mulsd %xmm0, %xmm4          # xmm4 = 0.25 * center
    addsd %xmm4, %xmm3          # xmm3 = result

    movsd %xmm3, (%rdx)

    add $8, %rcx
    add $8, %rdx
    dec %rsi
    jnz .Lk1

    add %r11, %rcx
    add %r11, %rdx
    dec %rbx
    jnz .Lj1

    add %r8, %rcx
    add %r8, %rcx
    add %r8, %rdx
    add %r8, %rdx
    dec %rax
    jnz .Li1

    # ============ Pass 2: B -> A ============
    mov %r9, %rax
    add %r8, %rax
    add $8, %rax
    lea (%r15, %rax), %rcx      # rcx = &B[1][1][1]
    lea (%r14, %rax), %rdx      # rdx = &A[1][1][1]

    mov %r10, %rax              # i-loop counter
.Li2:
    mov %r10, %rbx              # j-loop counter
.Lj2:
    mov %r10, %rsi              # k-loop counter
.Lk2:
    movsd (%rcx), %xmm1         # center
    movsd -8(%rcx), %xmm2       # k-1
    addsd 8(%rcx), %xmm2        # + k+1

    lea (%rcx, %r8), %rdi
    addsd (%rdi), %xmm2
    sub %r8, %rdi
    sub %r8, %rdi
    addsd (%rdi), %xmm2

    lea (%rcx, %r9), %rbp
    addsd (%rbp), %xmm2
    sub %r9, %rbp
    sub %r9, %rbp
    addsd (%rbp), %xmm2

    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm1, %xmm4
    addsd %xmm1, %xmm4
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm3

    movsd %xmm3, (%rdx)

    add $8, %rcx
    add $8, %rdx
    dec %rsi
    jnz .Lk2

    add %r11, %rcx
    add %r11, %rdx
    dec %rbx
    jnz .Lj2

    add %r8, %rcx
    add %r8, %rcx
    add %r8, %rdx
    add %r8, %rdx
    dec %rax
    jnz .Li2

    dec %r12
    jnz .Ltsteps

    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lconst0125:
    .double 0.125
