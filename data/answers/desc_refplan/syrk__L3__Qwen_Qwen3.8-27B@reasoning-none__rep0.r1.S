    .text
    .globl syrk
    .type syrk, @function

syrk:
    # System V: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta
    movsd   %xmm0, -8(%rsp)    # alpha
    movsd   %xmm1, -16(%rsp)   # beta

    # rbx = m & -4
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r14 = pointer to current row of C (starts at C)
    movq    %rdx, %r14

    # r15 = i (row index)
    xorq    %r15, %r15

    # r12 = pointer to row i of A
    movq    %rcx, %r12

    # 8*m and 8*n
    movq    %rsi, %rax
    salq    $3, %rax
    movq    %rax, -24(%rsp)    # 8*m

    movq    %rdi, %rax
    salq    $3, %rax
    movq    %rax, -32(%rsp)    # 8*n

    # i loop
    movq    %r15, %rax
    cmpq    %rdi, %rax
    jge     .Ldone

.Li_loop:
    # r13 = pointer to row j of A (starts at A)
    movq    %rcx, %r13

    # j loop
    xorq    %r14, %r14   # No, r14 is C row pointer. Use a different register.
    # Let me use rax for j temporarily, but we need to save/restore or use another.
    # Actually, let's use r11 for j since it's scratch.
    xorq    %r11, %r11   # j = 0

    movq    %r15, %rax   # i in rax for comparison

.Lj_loop:
    cmpq    %rax, %r11
    jg      .Lnext_i

    # Compute dot product d = sum_k A[i][k] * A[j][k]
    # r12 = A[i], r13 = A[j]

    vpxor   %ymm2, %ymm2, %ymm2

    # Vector part: process 4 doubles at a time
    movq    %rbx, %r14   # r14 = number of vector elements (m & -4)
    jz      .Lscalar_tail

.Lvec_loop:
    vmovupd (%r12), %ymm3
    vmulpd  (%r13), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r14
    jnz     .Lvec_loop

    # Reduce ymm2 to scalar
    # ymm2 = [l0, l1, l2, l3]
    # Extract high 128 bits
    vextractf128 $1, %ymm2, %xmm3
    # Add to low 128
    vaddpd  %xmm3, %xmm2, %xmm2
    # Now xmm2 = [l0+l2, l1+l3, ?, ?]
    # Extract upper 64 bits and add
    movhpd  %xmm2, %xmm3
    # Actually, let's use vextractf128 differently
    # After vaddpd, low 128 bits of ymm2 have the sum of corresponding halves
    # But vaddpd operates on 256 bits. We need to be careful.

    # Let me redo the reduction properly:
    # ymm2 has 4 doubles: d0, d1, d2, d3
    # We want d0+d1+d2+d3

    # Step 1: Add top half to bottom half
    vextractf128 $1, %ymm2, %xmm3
    # Now xmm3 has d2, d3 (as the two 64-bit elements)
    # xmm2 has d0, d1
    vaddpd  %xmm3, %xmm2, %xmm2
    # Now xmm2 has d0+d2, d1+d3

    # Step 2: Add the two elements of xmm2
    # Use haddps? No, we're using doubles.
    # We can do:
    #   movhpd xmm2, xmm3  # xmm3 = [d1+d3, d1+d3, ?, ?]
    #   addsd  xmm2, xmm3  # xmm3 = [(d0+d2)+(d1+d3), ...]
    # But movhpd is a 128-bit instruction.

    # Alternative: use vextractf128 and then shuffle
    # Or simply:
    #   vextractf128 $0, %ymm2, %xmm2  # low 128
    #   vextractf128 $1, %ymm2, %xmm3  # high 128
    #   vaddpd %xmm3, %xmm2, %xmm2
    #   # Now xmm2[0] = d0+d2, xmm2[1] = d1+d3
    #   vshufpd $1, %xmm2, %xmm2, %xmm2  # [xmm2[1], xmm2[0], ...]
    #   vaddpd %xmm2, %xmm2, %xmm2  # [d0+d1+d2+d3, ...]

    # Let me use a cleaner approach:
    # After the vector loop, ymm2 contains the 4 partial sums.
    # Reduce:
    vextractf128 $0, %ymm2, %xmm2   # low 128 bits
    vextractf128 $1, %ymm2, %xmm3   # high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = [d0+d2, d1+d3, ...]
    # Now add the two 64-bit elements in xmm2
    # Use a shuffle: [x1, x0, ...]
    vshufpd $1, %xmm2, %xmm2, %xmm2  # [d1+d3, d0+d2, ...]
    vaddpd  %xmm2, %xmm2, %xmm2      # [(d0+d2)+(d1+d3), ...]
    # Now xmm2[0] = d

.Lscalar_tail:
    # Scalar tail: process remaining m - rbx elements
    movq    %rsi, %rax
    subq    %rbx, %rax
    jz      .Lapply

.Ltail_loop:
    vmovsd  (%r12), %xmm3
    vmulsd  (%r13), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %r12
    addq    $8, %r13
    subq    $1, %rax
    jnz     .Ltail_loop

.Lapply:
    # Apply: C[i][j] = beta * C[i][j] + alpha * d
    # C[i][j] is at r14_base + i*8*n + j*8
    # We need to compute the address.

    # Let me use a different strategy. Since we're in the j loop,
    # we can maintain a pointer to C[i][j] and advance it.

    # Actually, let's restructure. For each (i,j), we need to:
    # 1. Compute dot product
    # 2. Update C[i][j]

    # Let's maintain a pointer to C[i][j] in rax.
    # At the start of the j loop, rax = C + i*8*n + 0*8
    # After processing j, advance rax by 8.

    # But we've been using rax for other things. Let me use a dedicated register.

    # Let's use r15 for C[i][j] pointer. But r15 is i.

    # I'll restructure the loops to use pointers more carefully.

    # For now, let's just compute the address:
    # C[i][j] = C + i * 8*n + j * 8
    # We have i in r15 (original i value), j in r11

    # Compute i * 8*n
    movq    %r15, %rax
    movq    -32(%rsp), %rcx   # 8*n
    imulq   %rcx, %rax

    # Compute j * 8
    movq    %r11, %rcx
    salq    $3, %rcx

    # Address = C + rax + rcx
    leaq    (%rdx, %rax), %rax
    addq    %rcx, %rax

    # C[i][j] = beta * C[i][j] + alpha * d
    movsd   -16(%rsp), %xmm3    # beta
    vmulsd  (%rax), %xmm3, %xmm3  # beta * C[i][j]
    movsd   -8(%rsp), %xmm4      # alpha
    vmulsd  %xmm2, %xmm4, %xmm4   # alpha * d
    vaddsd  %xmm4, %xmm3, %xmm3
    movsd   %xmm3, (%rax)

    # Advance j
    incq    %r11
    jmp     .Lj_loop

.Lnext_i:
    # Advance i
    incq    %r15
    # Advance r12 (A[i]) by 8*m
    movq    -24(%rsp), %rax
    addq    %rax, %r12

    # Check if i < n
    cmpq    %rdi, %r15
    jl      .Li_loop

.Ldone:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
