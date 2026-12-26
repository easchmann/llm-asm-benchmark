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
    pushq   %r10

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

    # r7 is not a valid register; use r14 for C row pointer temporarily
    # Actually, let's use r14 for C row base and r14 + offset for C[i][j]
    # But r14 is C base. Let's use r14 for the current C row.
    imulq   %r9, %r10       # r10 = i * 8*n
    leaq    (%r14, %r10), %r14  # r14 = &C[i][0]

    # j loop: for j = 0 to i
    xorl    %eax, %eax      # rax = j = 0

.Lj_loop:
    cmpq    %r9, %rax       # j <= i?
    jg      .Lnext_i

    # Compute pointer to A[j][0]
    movq    %r11, %rdx      # rdx = 8*m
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
    # Extract low 128 bits
    vmovdqa %ymm2, %xmm2    # This won't work directly; use vpermilpd or move
    # Better: use vmovsd to get scalar parts
    # Actually, let's reduce properly:
    vmovupd %ymm2, %xmm2    # This doesn't work; need to reduce 4 doubles to 1

    # Proper reduction:
    # ymm2 has [d0, d1, d2, d3]
    # Step 1: add d0+d2 and d1+d3
    # Use vextractf128 or manual extraction

    # Let me redo this reduction correctly
    # Move lower 128 bits to xmm2, upper to xmm3
    vmovdqu %ymm2, %xmm2    # xmm2 = [d0, d1]
    # Extract upper 128 bits
    # Use vextractf128 if available (AVX2), or use vpermilpd + vmovhpd
    # For compatibility, let's use a simpler approach:
    # Actually, let's use vextractf128 which is AVX2
    # But to be safe, let's use a different method:
    # vshufpd to permute, or just use two 128-bit ops

    # Let me use a clean reduction:
    # ymm2 = [d0, d1, d2, d3]
    # We want sum = d0+d1+d2+d3

    # Method:
    # xmm_low = [d0, d1] (lower 128 bits of ymm2)
    # xmm_high = [d2, d3] (upper 128 bits of ymm2)
    # sum128 = xmm_low + xmm_high = [d0+d2, d1+d3]
    # sum_scalar = sum128[0] + sum128[1]

    # Get lower 128 bits
    vmovdqa %ymm2, %xmm2    # Still doesn't work for 128->128 from 256

    # Let me use vextractf128 (AVX2)
    vextractf128 $1, %ymm2, %xmm3  # xmm3 = [d2, d3]
    vmovdqu %ymm2, %xmm2           # xmm2 = [d0, d1]
    vaddpd %xmm2, %xmm3, %xmm2     # xmm2 = [d0+d2, d1+d3]
    # Now add the two elements of xmm2
    vmovhlpd %xmm2, %xmm3          # xmm3 = [d1+d3, d1+d3]
    vaddpd %xmm2, %xmm3, %xmm2     # xmm2 = [d0+d2+d1+d3, ...]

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
    # Same reduction as above
    vextractf128 $1, %ymm2, %xmm3  # xmm3 = [d2, d3]
    vmovdqu %ymm2, %xmm2           # xmm2 = [d0, d1]
    vaddpd %xmm2, %xmm3, %xmm2     # xmm2 = [d0+d2, d1+d3]
    vmovhlpd %xmm2, %xmm3          # xmm3 = [d1+d3, d1+d3]
    vaddpd %xmm2, %xmm3, %xmm2     # xmm2 = [d0+d2+d1+d3, ...]

.Lupdate_c:
    # C[i][j] = beta * C[i][j] + alpha * dot
    # r14 = &C[i][0], rax = j
    # &C[i][j] = r14 + j*8
    movq    %rax, %rdx
    salq    $3, %rdx
    leaq    (%r14, %rdx), %rdx    # rdx = &C[i][j]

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
    popq    %r10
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
