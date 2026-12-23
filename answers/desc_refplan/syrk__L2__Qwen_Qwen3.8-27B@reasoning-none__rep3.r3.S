# syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C = alpha * A * A^T + beta * C on the lower triangle of C (j <= i)
# C is n x n, A is n x m, both row-major.
# Only lower triangle of C (including diagonal) is updated.
#
# Calling convention (System V x86-64):
#   rdi = n, rsi = m, rdx = C, rcx = A
#   xmm0 = alpha, xmm1 = beta

    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Save inputs
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    movq    %rdx, %r14      # r14 = C base
    movq    %rcx, %r15      # r15 = A base

    # rbx = m & ~3 (largest multiple of 4 <= m)
    movq    %r13, %rbx
    andq    $-4, %rbx

    # Precompute byte strides
    movq    %r13, %r11      # r11 = m
    salq    $3, %r11        # r11 = 8*m (A row stride in bytes)

    movq    %r12, %r10      # r10 = n
    salq    $3, %r10        # r10 = 8*n (C row stride in bytes)

    # i loop: for i = 0 to n-1
    xorq    %r9, %r9        # r9 = i

.Li_loop:
    cmpq    %r12, %r9
    jge     .Ldone

    # r8 = pointer to A[i][0]
    imulq   %r9, %r11       # r11 = i * 8*m
    leaq    (%r15, %r11), %r8

    # r7 = pointer to C[i][0]
    imulq   %r9, %r10       # r10 = i * 8*n
    leaq    (%r14, %r10), %r7

    # j loop: for j = 0 to i
    xorl    %eax, %eax      # rax = j = 0

.Lj_loop:
    cmpq    %r9, %rax       # j <= i?
    jg      .Lnext_i

    # Compute pointer to A[j][0]
    movq    %r13, %rdx      # rdx = m
    salq    $3, %rdx        # rdx = 8*m
    imulq   %rax, %rdx      # rdx = j * 8*m
    leaq    (%r15, %rdx), %r10  # r10 = &A[j][0]

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # Vector part: process rbx doubles in chunks of 4
    vpxor   %ymm2, %ymm2, %ymm2    # ymm2 = 0 (accumulator)

    movq    %rbx, %rcx      # rcx = rbx (count of vector-able doubles)
    shrq    $2, %rcx        # rcx = rbx/4 (number of 4-double chunks)
    testq   %rcx, %rcx
    jz      .Lscalar_tail

    movq    %r8, %r11       # r11 = pointer into A[i]
    movq    %r10, %rdx      # rdx = pointer into A[j]

.Lvec_dot:
    vmovupd (%r11), %ymm3
    vmulupd (%rdx), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    addq    $32, %r11       # advance by 4 doubles = 32 bytes
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_dot

.Lscalar_tail:
    # Handle scalar tail if m % 4 != 0
    movq    %r13, %rdx
    andq    $3, %rdx        # rdx = m % 4
    testq   %rdx, %rdx
    jz      .Lreduce_ymm

    # Advance pointers past the vector part
    movq    %rbx, %r11
    salq    $3, %r11
    addq    %r11, %r8       # r8 = &A[i][rbx]
    addq    %r11, %r10      # r10 = &A[j][rbx]

    # First reduce ymm2 to scalar in xmm2
    vmovhpd %ymm2, %xmm3
    vmovlpd %ymm2, %xmm2
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = {d0+d2, d1+d3}
    vmovhlpd %xmm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = {total, total}

    # Now add scalar tail to xmm2
    movq    %rdx, %rcx       # rcx = loop counter for scalar tail
.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Lupdate_c
    vmulsd  (%r10), %xmm2
    vaddsd  (%r8), %xmm2, %xmm2
    addq    $8, %r8
    addq    $8, %r10
    decq    %rcx
    jmp     .Lscalar_loop

.Lreduce_ymm:
    # No scalar tail, just reduce ymm2
    vmovhpd %ymm2, %xmm3
    vmovlpd %ymm2, %xmm2
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = {d0+d2, d1+d3}
    vmovhlpd %xmm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = {total, total}

.Lupdate_c:
    # C[i][j] = beta * C[i][j] + alpha * dot
    # r7 = &C[i][0], rax = j
    # &C[i][j] = r7 + j*8
    movq    %rax, %rdx
    salq    $3, %rdx
    leaq    (%r7, %rdx), %rdx    # rdx = &C[i][j]

    # xmm2 has the dot product
    vmulsd  %xmm1, (%rdx), %xmm3  # xmm3 = beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2   # xmm2 = alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3   # xmm3 = beta*C[i][j] + alpha*dot
    vmovsd  %xmm3, (%rdx)         # store back

    # Advance to next j
    incq    %rax
    jmp     .Lj_loop

.Lnext_i:
    # Advance to next i
    incq    %r9
    jmp     .Li_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    # Zero upper halves of XMM registers (required after using YMM)
    vzeroupper
    ret

    .size syrk, .-syrk
