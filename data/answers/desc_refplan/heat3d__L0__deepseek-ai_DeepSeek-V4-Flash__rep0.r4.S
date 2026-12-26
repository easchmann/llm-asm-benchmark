    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    # r8 = n, r9 = 2*tsteps
    movq %rsi, %r8
    movq %rdi, %r9
    addq %r9, %r9

    # r10 = 8*n*n, r11 = 8*n
    movq %r8, %r10
    imulq %r10, %r10
    shlq $3, %r10
    movq %r8, %r11
    shlq $3, %r11

    # r12 = A, r13 = B (source/dest will swap)
    movq %rdx, %r12
    movq %rcx, %r13

.half_loop:
    movq $1, %rbx           # i
.i_loop:
    movq $1, %rcx           # j
.j_loop:
    movq $1, %rdx           # k
.k_loop:
    # compute indices
    # (i*n + j)*n + k
    movq %rbx, %rax
    imulq %r8, %rax
    addq %rcx, %rax
    imulq %r8, %rax
    addq %rdx, %rax
    shlq $3, %rax           # byte offset

    # source = r12 + offset, dest = r13 + offset
    leaq (%r12,%rax), %rsi
    leaq (%r13,%rax), %rdi

    # center value A[i][j][k]
    movsd (%rsi), %xmm0     # c

    # d_i = A[i+1][j][k] - 2c + A[i-1][j][k]
    movq %rax, %rbp
    addq %r10, %rbp
    movsd (%r12,%rbp), %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    subq %r10, %rbp
    subq %r10, %rbp
    movsd (%r12,%rbp), %xmm2
    addsd %xmm2, %xmm1      # d_i

    # d_j = A[i][j+1][k] - 2c + A[i][j-1][k]
    movq %rax, %rbp
    addq %r11, %rbp
    movsd (%r12,%rbp), %xmm2
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
    subq %r11, %rbp
    subq %r11, %rbp
    movsd (%r12,%rbp), %xmm3
    addsd %xmm3, %xmm2      # d_j

    # d_k = A[i][j][k+1] - 2c + A[i][j][k-1]
    movq %rax, %rbp
    addq $8, %rbp
    movsd (%r12,%rbp), %xmm3
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    subq $16, %rbp
    movsd (%r12,%rbp), %xmm4
    addsd %xmm4, %xmm3      # d_k

    # result = c + 0.125*(d_i + d_j + d_k)
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    mulsd .Lhalf(%rip), %xmm2
    addsd %xmm0, %xmm2

    movsd %xmm2, (%rdi)

    incq %rdx
    movq %r8, %rax
    decq %rax
    cmpq %rax, %rdx
    jl .k_loop

    incq %rcx
    movq %r8, %rax
    decq %rax
    cmpq %rax, %rcx
    jl .j_loop

    incq %rbx
    movq %r8, %rax
    decq %rax
    cmpq %rax, %rbx
    jl .i_loop

    # swap A and B
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13

    decq %r9
    jnz .half_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
.Lhalf:
    .double 0.125
