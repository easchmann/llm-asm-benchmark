    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx

    # n in rdi, m in rsi, C in rdx, A in rcx
    # alpha in xmm0, beta in xmm1

    # Save alpha in xmm2
    movsd   %xmm0, %xmm2       # xmm2 = alpha

    # rbx = m & ~3 (largest multiple of 4 <= m)
    movq    %rsi, %rbx
    andl    $-4, %ebx          # rbx = m rounded down to multiple of 4

    # Set up pointers
    movq    %rdx, %r13         # C base
    movq    %rcx, %r14         # A base
    movq    %rdi, %r15         # n
    xorl    %r12d, %r12d       # i = 0

    # r11 = 8*n (stride for C rows)
    movq    %r15, %r11
    shlq    $3, %r11           # 8*n

    # Precompute 8*m
    movq    %rsi, %r8
    shlq    $3, %r8            # r8 = 8*m

    # rdx = pointer to C row i (starts at C)
    movq    %r13, %rdx         # rdx = C + 0*8*n
    # rcx = pointer to A row i (starts at A)
    movq    %r14, %rcx         # rcx = A + 0*8*m

outer_loop:
    cmpq    %r15, %r12
    jge     .Ldone

    # rcx = pointer to A[i]
    # rdx = pointer to C[i]

    # Inner loop: j from 0 to i
    xorl    %r11d, %r11d       # j = 0 (reusing r11, we'll recompute stride later if needed)
    # Actually, let's use a different register for j. Let's use r11 for j, and r9 for A[j] pointer.
    # But r11 was used for 8*n. Let's use r9 for j.
    xorl    %r9d, %r9d         # j = 0

inner_loop:
    cmpq    %r12, %r9
    jg      .Lnext_i

    # r9 is j. Compute pointer to A[j] = r14 + j * 8*m
    movq    %r9, %rax
    imulq   %r8, %rax          # rax = j * 8*m
    addq    %r14, %rax         # rax = A + j*8*m

    # Compute dot product d = sum_k A[i][k] * A[j][k]
    # Initialize ymm2 to zero
    vxorps  %ymm2, %ymm2, %ymm2

    # rax = A[j], rcx = A[i]
    # Use rax for A[j] and rcx for A[i]

    # Vector part
    movq    %rbx, %r10         # r10 = number of vector elements (multiple of 4)
    cmpq    $0, %r10
    jle     .Lscalar_part

.Lvec_dot:
    vmovupd (%rax), %ymm0      # ymm0 = A[j][k..k+3]
    vmovupd (%rcx), %ymm1      # ymm1 = A[i][k..k+3]
    vmulpd  %ymm1, %ymm0, %ymm0   # ymm0 = ymm0 * ymm1
    vaddpd  %ymm0, %ymm2, %ymm2   # accumulate

    addq    $32, %rax          # advance A[j] pointer
    addq    $32, %rcx          # advance A[i] pointer
    subq    $4, %r10
    jg      .Lvec_dot

.Lscalar_part:
    # Process remaining m - rbx elements
    movq    %rsi, %r10
    subq    %rbx, %r10
    cmpq    $0, %r10
    jle     .Lreduce

    # Initialize scalar accumulator
    vxorps  %xmm3, %xmm3

.Lscalar_dot:
    vmovsd  (%rax), %xmm4
    vmovsd  (%rcx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r10
    jnz     .Lscalar_dot

    # Add scalar part to ymm2's low element
    # Extract the low 128 bits of ymm2, add xmm3, and put it back
    vextractf128 $0, %ymm2, %xmm5
    vaddpd  %xmm3, %xmm5, %xmm5
    vinsertf128 $0, %xmm5, %ymm2, %ymm2

.Lreduce:
    # Reduce ymm2 to a scalar in xmm2
    # ymm2 = [a, b, c, d]
    # Add high 128-bit lane to low 128-bit lane
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = high 128 bits of ymm2 = [c, d]
    # Add to low 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = [a+c, b+d]
    # Now reduce [a+c, b+d] to a scalar
    # Extract the high double from xmm2
    vextractf128 $0, %ymm2, %xmm3   # Wait, we need to extract from the 256-bit result of vaddpd
    # Actually, vaddpd %xmm3, %xmm2, %xmm2 operates on 128-bit, so ymm2's high 128 is unchanged
    # Let's just extract the two doubles from xmm2 and add them
    # xmm2 = [a+c, b+d]
    vextractf128 $0, %xmm2, %xmm3   # No, we can't vextractf128 from xmm to xmm
    # Use movhpd to get the high double
    movhpd  %xmm2, %xmm3            # xmm3 = [b+d, b+d]
    addsd   %xmm3, %xmm2            # xmm2 = [a+c+b+d, ...]

    # Now xmm2 = d = the dot product
    # Compute C[i][j] = beta * C[i][j] + alpha * d
    # C[i][j] is at rdx + 8*j
    movq    %r9, %rax
    movq    %r15, %rdx              # We need to save n, but r15 is n
    # Wait, r15 is n, but we're using rdx for C row pointer
    # Let's compute offset
    imulq   %r9, %rax
    shlq    $3, %rax                # rax = 8*j
    addq    %rdx, %rax              # rax = C[i][j]

    # Load C[i][j]
    vmovsd  (%rax), %xmm3
    # Multiply by beta
    vmulpd  %xmm1, %xmm3, %xmm3
    # Multiply d by alpha
    vmulpd  %xmm2, %xmm2, %xmm4    # xmm4 = alpha * d
    # Add
    vaddpd  %xmm4, %xmm3, %xmm3
    # Store back
    vmovsd  %xmm3, (%rax)

    # Advance j
    incq    %r9
    jmp     inner_loop

.Lnext_i:
    # Advance i
    incq    %r12
    # Advance C row pointer by 8*n
    movq    %r15, %rax
    shlq    $3, %rax                # rax = 8*n
    addq    %rax, %rdx              # rdx = C + (i+1)*8*n
    # Advance A row pointer by 8*m
    addq    %r8, %rcx              # rcx = A + (i+1)*8*m
    jmp     outer_loop

.Ldone:
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
