    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    # rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = m & -4 (number of elements in vector part)

    movq    %rdx, %r9       # r9 = pointer to current row of C
    movq    %rcx, %r8       # r8 = pointer to current row of A (row i)
    xorq    %rdx, %rdx      # rdx = i = 0

    # Precompute strides
    movq    %r12, %r14
    salq    $3, %r14        # r14 = 8*n (stride for C)
    movq    %r13, %r15
    salq    $3, %r15        # r15 = 8*m (stride for A)

.Louter:
    movq    %rcx, %r10      # r10 = pointer to row 0 of A (will become row j)
    xorq    %r11, %r11      # r11 = j = 0

.Linner:
    # d = dot(A[i], A[j])
    # r8 = A[i] (current row i), r10 = A[j] (current row j)
    vxorps  %ymm2, %ymm2, %ymm2    # zero accumulator

    movq    %r8, %r14       # r14 = temp pointer for A[i]
    movq    %r10, %r15      # r15 = temp pointer for A[j]
    movq    %rbx, %rax      # rax = number of elements to process (multiple of 4)

.Lvecdot:
    vmovupd  (%r14), %ymm0
    vmovupd  (%r15), %ymm1
    vmulpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm0, %ymm2, %ymm2
    addq     $32, %r14
    addq     $32, %r15
    subq     $4, %rax
    jne      .Lvecdot

    # Reduce ymm2 (4 doubles) to scalar in xmm2
    # ymm2 = [a0, a1, a2, a3]
    # xmm2 (low 128) = [a0, a1]
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [a2, a3]
    vaddpd       %xmm3, %xmm2, %xmm2 # xmm2 = [a0+a2, a1+a3]
    # Horizontal add: add xmm2[0] and xmm2[1]
    # Use vshufpd $0x8 to get [xmm2[1], xmm2[1], ...]
    vshufpd   $0x8, %xmm2, %xmm2, %xmm3
    vaddpd    %xmm3, %xmm2, %xmm2
    # xmm2[0] = a0+a1+a2+a3 = d

    # Handle scalar tail: if m is not a multiple of 4, process remaining elements
    movq    %rbx, %r14      # r14 = rbx = m & -4 (number of elements in vector part)
    subq    %r14, %r13      # Wait, r13 is m. Let me recalculate.
    # Actually, I need to know how many scalar elements remain.
    # m - (m & -4) = m & 3
    movq    %r13, %r14
    andq    $3, %r14        # r14 = m & 3 (number of scalar elements)
    leaq    (%r8, %rbx, 8), %r14  # Wait, this is wrong. Let me think again.
    # The vector part processed rbx elements (which is m & -4).
    # So the scalar part starts at offset rbx (in elements).
    # The pointer to A[i] for scalar part is r8 + rbx*8
    # The pointer to A[j] for scalar part is r10 + rbx*8
    
    # Let me use a simpler approach: use r14 and r15 as pointers for scalar tail
    movq    %r8, %r14
    leaq    (%r14, %rbx, 8), %r14  # r14 = &A[i][rbx]
    movq    %r10, %r15
    leaq    (%r15, %rbx, 8), %r15  # r15 = &A[j][rbx]
    movq    %r13, %rax
    subq    %rbx, %rax      # rax = m - rbx = m & 3 (number of scalar elements)

.Lsca_dot:
    vmovsd   (%r14), %xmm0
    vmovsd   (%r15), %xmm1
    vmulpd   %xmm1, %xmm0, %xmm0
    vaddpd   %xmm0, %xmm2, %xmm2
    addq     $8, %r14
    addq     $8, %r15
    decq     %rax
    jne      .Lsca_dot

    # C[i][j] = beta * C[i][j] + alpha * d
    # Address of C[i][j] = r9 + j * 8
    movq    %r11, %r14
    salq    $3, %r14
    leaq    (%r9, %r14), %r14       # r14 = &C[i][j]

    vmovsd  (%r14), %xmm3
    vmulpd  %xmm1, %xmm3, %xmm3     # xmm3 = beta * C[i][j]
    vmulpd  %xmm0, %xmm2, %xmm2     # xmm2 = alpha * d
    vaddpd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14)

    # Advance r10 by 8*m (stride for A)
    addq    %r15, %r10      # r15 = 8*m (precomputed)

    # Advance j
    incq    %r11
    cmpq    %rdx, %r11
    jbe     .Linner

    # End inner loop for this i
    # Advance r8 (A row i) by 8*m
    addq    %r15, %r8       # r15 is still 8*m

    # Advance r9 (C row i) by 8*n
    addq    %r14, %r9       # r14 was 8*n? No, r14 was &C[i][j]. Let me recompute.
    # Actually, I overwrote r14. Let me use a different register or recompute.
    # Let me recompute 8*n:
    movq    %r12, %r14
    salq    $3, %r14        # r14 = 8*n
    addq    %r14, %r9

    # Advance i
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Louter

    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
