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
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    movq    %rsp, %rbp

    # Save arguments:
    # r12 = tsteps
    # r11 = n
    # r10 = A
    # r9  = B
    # r13 = n2 = n*n
    # r14 = n_minus_2 = n-2
    # r15 = n8 = n*8
    # r8  = n2_8 = n2*8

    movq    %rdi, %r12
    movq    %rsi, %r11
    movq    %rdx, %r10
    movq    %rcx, %r9

    # n2 = n * n
    movq    %r11, %r13
    imulq   %r11, %r13

    # n_minus_2 = n - 2
    movq    %r11, %r14
    subq    $2, %r14

    # n8 = n * 8
    movq    %r11, %r15
    salq    $3, %r15

    # n2_8 = n2 * 8
    movq    %r13, %r8
    salq    $3, %r8

    # Load 0.125 into xmm7
    movsd   .Lc_0125(%rip), %xmm7

    # tsteps loop
.Ltstep:
    testq   %r12, %r12
    jle     .Ldone

    decq    %r12

    # === Pass 1: compute B from A ===
    # i from 1 to n-2
    movl    $1, %eax
.Li1:
    cmpq    %r14, %rax
    jg      .Lend_i1

    # j from 1 to n-2
    movl    $1, %ebx
.Lj1:
    cmpq    %r14, %rbx
    jg      .Lnext_i1

    # Compute base element index for (i, j, 0): i*n2 + j*n
    movq    %rax, %r15_base  # Can't use r15, it has n8. Use different reg.
    # Let me use: 
    #   Compute base_elem = i*n2 + j*n
    #   Use %r15 for temporary, but r15 has n8. 
    #   Let me use %r14? No, r14 has n-2.
    #   I'll compute into %rax or %rbx or use lea.
    #   Actually, I can compute base_elem in %rcx and %rdx.

    movq    %rax, %rcx
    imulq   %r13, %rcx       # rcx = i * n2
    movq    %rbx, %rdx
    imulq   %r11, %rdx       # rdx = j * n
    addq    %rdx, %rcx       # rcx = i*n2 + j*n

    # k from 1 to n-2
    movl    $1, %esi
.Lk1:
    cmpq    %r14, %rsi
    jg      .Lnext_j1

    # Compute byte offset for element (i,j,k):
    #   elem_idx = rcx + k
    #   byte_off = elem_idx * 8
    movq    %rcx, %rdx
    addq    %rsi, %rdx       # rdx = elem_idx
    salq    $3, %rdx         # rdx = byte_off

    # Load A[i,j,k] (center)
    movsd   (%r10, %rdx), %xmm0

    # Load A[i-1,j,k]
    leaq    (%r10, %rdx), %rax
    subq    %r8, %rax
    movsd   (%rax), %xmm1

    # Load A[i+1,j,k]
    leaq    (%r10, %rdx), %rax
    addq    %r8, %rax
    movsd   (%rax), %xmm2

    # Load A[i,j-1,k]
    leaq    (%r10, %rdx), %rax
    subq    %r15, %rax
    movsd   (%rax), %xmm3

    # Load A[i,j+1,k]
    leaq    (%r10, %rdx), %rax
    addq    %r15, %rax
    movsd   (%rax), %xmm4

    # Load A[i,j,k-1]
    leaq    (%r10, %rdx), %rax
    subq    $8, %rax
    movsd   (%rax), %xmm5

    # Load A[i,j,k+1]
    leaq    (%r10, %rdx), %rax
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
    movsd   %xmm2, (%r9, %rdx)

    incq    %rsi
    jmp .Lk1

.Lnext_j1:
    incq    %rbx
    jmp .Lj1

.Lnext_i1:
    incq    %rax
    jmp .Li1

.Lend_i1:

    # === Pass 2: compute A from B ===
    movl    $1, %eax
.Li2:
    cmpq    %r14, %rax
    jg      .Lend_i2

    movl    $1, %ebx
.Lj2:
    cmpq    %r14, %rbx
    jg      .Lnext_i2

    movq    %rax, %rcx
    imulq   %r13, %rcx
    movq    %rbx, %rdx
    imulq   %r11, %rdx
    addq    %rdx, %rcx

    movl    $1, %esi
.Lk2:
    cmpq    %r14, %rsi
    jg      .Lnext_j2

    movq    %rcx, %rdx
    addq    %rsi, %rdx
    salq    $3, %rdx

    # Load B[i,j,k] (center)
    movsd   (%r9, %rdx), %xmm0

    # Load B[i-1,j,k]
    leaq    (%r9, %rdx), %rax
    subq    %r8, %rax
    movsd   (%rax), %xmm1

    # Load B[i+1,j,k]
    leaq    (%r9, %rdx), %rax
    addq    %r8, %rax
    movsd   (%rax), %xmm2

    # Load B[i,j-1,k]
    leaq    (%r9, %rdx), %rax
    subq    %r15, %rax
    movsd   (%rax), %xmm3

    # Load B[i,j+1,k]
    leaq    (%r9, %rdx), %rax
    addq    %r15, %rax
    movsd   (%rax), %xmm4

    # Load B[i,j,k-1]
    leaq    (%r9, %rdx), %rax
    subq    $8, %rax
    movsd   (%rax), %xmm5

    # Load B[i,j,k+1]
    leaq    (%r9, %rdx), %rax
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
    movsd   %xmm2, (%r10, %rdx)

    incq    %rsi
    jmp .Lk2

.Lnext_j2:
    incq    %rbx
    jmp .Lj2

.Lnext_i2:
    incq    %rax
    jmp .Li2

.Lend_i2:

    # Next tstep
    jmp .Ltstep

.Ldone:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size heat3d, .-heat3d
