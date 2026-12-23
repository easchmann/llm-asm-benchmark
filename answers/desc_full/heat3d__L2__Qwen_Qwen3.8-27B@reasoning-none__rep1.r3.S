# x86-64 assembly implementation of heat3d
# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

    .section .rodata
    .align 8
.Lc_0125:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save arguments:
    # r12 = tsteps
    # r13 = n
    # r14 = A
    # r15 = B
    # rbx = n2 = n*n
    # r11 = n_minus_2 = n-2
    # r10 = n8 = n*8 (stride in j direction, in bytes)
    # r9  = n2_8 = n2*8 (stride in i direction, in bytes)

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # n2 = n * n
    movq    %r13, %rbx
    imulq   %r13, %rbx

    # n_minus_2 = n - 2
    movq    %r13, %r11
    subq    $2, %r11

    # n8 = n * 8
    movq    %r13, %r10
    salq    $3, %r10

    # n2_8 = n2 * 8
    movq    %rbx, %r9
    salq    $3, %r9

    # Load 0.125 into xmm7
    movsd   .Lc_0125(%rip), %xmm7

    # tsteps loop
.Ltstep:
    testq   %r12, %r12
    jle     .Ldone

    decq    %r12

    # === Pass 1: compute B from A ===
    # i from 1 to n-2
    movq    $1, %rax
.Li1:
    cmpq    %r11, %rax
    jg      .Lend_i1

    # j from 1 to n-2
    movq    $1, %rdx
.Lj1:
    cmpq    %r11, %rdx
    jg      .Lnext_i1

    # Compute base element index for (i, j, 0): i*n2 + j*n
    # r8 = i * n2 + j * n
    movq    %rax, %r8
    imulq   %rbx, %r8
    movq    %rdx, %rcx
    imulq   %r13, %rcx
    addq    %rcx, %r8

    # k from 1 to n-2
    movq    $1, %rsi
.Lk1:
    cmpq    %r11, %rsi
    jg      .Lnext_j1

    # Compute byte offset for element (i,j,k):
    #   elem_idx = r8 + k
    #   byte_off = elem_idx * 8
    movq    %r8, %rcx
    addq    %rsi, %rcx
    salq    $3, %rcx

    # Load A[i,j,k] (center)
    movsd   (%r14, %rcx), %xmm0

    # Load A[i-1,j,k]
    leaq    (%r14, %rcx), %rax
    subq    %r9, %rax
    movsd   (%rax), %xmm1

    # Load A[i+1,j,k]
    leaq    (%r14, %rcx), %rax
    addq    %r9, %rax
    movsd   (%rax), %xmm2

    # Load A[i,j-1,k]
    leaq    (%r14, %rcx), %rax
    subq    %r10, %rax
    movsd   (%rax), %xmm3

    # Load A[i,j+1,k]
    leaq    (%r14, %rcx), %rax
    addq    %r10, %rax
    movsd   (%rax), %xmm4

    # Load A[i,j,k-1]
    leaq    (%r14, %rcx), %rax
    subq    $8, %rax
    movsd   (%rax), %xmm5

    # Load A[i,j,k+1]
    leaq    (%r14, %rcx), %rax
    addq    $8, %rax
    movsd   (%rax), %xmm6

    # Sum the 6 neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # 0.125 * sum
    mulsd   %xmm7, %xmm1

    # 0.25 * center = center * 0.125 * 2
    movsd   %xmm0, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm2

    # result = 0.25*center + 0.125*sum
    addsd   %xmm1, %xmm2

    # Store to B
    movsd   %xmm2, (%r15, %rcx)

    incq    %rsi
    jmp .Lk1

.Lnext_j1:
    addq    $1, %rdx
    jmp .Lj1

.Lnext_i1:
    incq    %rax
    jmp .Li1

.Lend_i1:

    # === Pass 2: compute A from B ===
    movq    $1, %rax
.Li2:
    cmpq    %r11, %rax
    jg      .Lend_i2

    movq    $1, %rdx
.Lj2:
    cmpq    %r11, %rdx
    jg      .Lnext_i2

    # Compute base element index for (i, j, 0): i*n2 + j*n
    # r8 = i * n2 + j * n
    movq    %rax, %r8
    imulq   %rbx, %r8
    movq    %rdx, %rcx
    imulq   %r13, %rcx
    addq    %rcx, %r8

    movq    $1, %rsi
.Lk2:
    cmpq    %r11, %rsi
    jg      .Lnext_j2

    # Compute byte offset for element (i,j,k):
    #   elem_idx = r8 + k
    #   byte_off = elem_idx * 8
    movq    %r8, %rcx
    addq    %rsi, %rcx
    salq    $3, %rcx

    # Load B[i,j,k] (center)
    movsd   (%r15, %rcx), %xmm0

    # Load B[i-1,j,k]
    leaq    (%r15, %rcx), %rax
    subq    %r9, %rax
    movsd   (%rax), %xmm1

    # Load B[i+1,j,k]
    leaq    (%r15, %rcx), %rax
    addq    %r9, %rax
    movsd   (%rax), %xmm2

    # Load B[i,j-1,k]
    leaq    (%r15, %rcx), %rax
    subq    %r10, %rax
    movsd   (%rax), %xmm3

    # Load B[i,j+1,k]
    leaq    (%r15, %rcx), %rax
    addq    %r10, %rax
    movsd   (%rax), %xmm4

    # Load B[i,j,k-1]
    leaq    (%r15, %rcx), %rax
    subq    $8, %rax
    movsd   (%rax), %xmm5

    # Load B[i,j,k+1]
    leaq    (%r15, %rcx), %rax
    addq    $8, %rax
    movsd   (%rax), %xmm6

    # Sum 6 neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # 0.125 * sum
    mulsd   %xmm7, %xmm1

    # 0.25 * center
    movsd   %xmm0, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm2

    # result = 0.25*center + 0.125*sum
    addsd   %xmm1, %xmm2

    # Store to A
    movsd   %xmm2, (%r14, %rcx)

    incq    %rsi
    jmp .Lk2

.Lnext_j2:
    addq    $1, %rdx
    jmp .Lj2

.Lnext_i2:
    incq    %rax
    jmp .Li2

.Lend_i2:

    # Next tstep
    jmp .Ltstep

.Ldone:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size heat3d, .-heat3d
